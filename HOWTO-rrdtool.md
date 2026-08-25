# Your dashboard is lying to you — a real overnight investigation, warts and all

## The setup

An existing app of mine, [RealWorld](https://github.com/Walter-Stroebel)
(a Java Swing dashboard I've run on a Pi for years, reading a DIY
temperature/pressure/humidity/light sensor and logging it to its own
MySQL database), got wired into Home Assistant over MQTT for [HOWTO
#2](README.md) — a plain Lovelace history-graph dashboard, no custom
cards. Left running overnight to accumulate real shape before writing
it up as a success story.

It did not go as planned, in a good way. What follows is what actually
happened, including the wrong turns — mine and the AI assistant's I was
working with. Nothing here is staged or cleaned up after the fact.

*(Drafted by Claude, proofread and corrected by me — see the
[README](README.md#authorship) for how that division of labor works on
this repo.)*

## Act 1: the dashboard shows impossible values

By morning, the Lovelace dashboard for the RealWorld sensors looked
like this:

![HA Lovelace dashboard showing fabricated zero-dips in Light, Pressure, and Humidity graphs](rrdtool-demo/screenshots/ha-lovelace-overview.png)

Humidity drops to a hard 0% five times overnight. Light shows the same
shape as wide cliffs. Office humidity was never near 0% — nothing in
this house behaves like that.

The AI's first pass at this concluded, from log timestamps, that every
dip corresponded to a Home Assistant Core restart — during a restart,
MQTT entities briefly go `unavailable`/`unknown`, and Lovelace's stock
history-graph card renders that as a hard drop to 0 (it coerces
non-numeric states to 0 on the numeric axis, rather than drawing a
gap). That part turned out to be entirely correct, confirmed against
the Recorder database directly:

```sql
SELECT s.state, s.last_updated_ts FROM states s
JOIN states_meta sm ON s.metadata_id = sm.metadata_id
WHERE sm.entity_id = 'sensor.realworld_pressure' AND (s.state + 0) < 100
ORDER BY s.last_updated_ts;
```

```
state         t
unavailable   2026-08-24 19:04:37
unknown       2026-08-24 19:04:37
...
```

No `0` anywhere in that table — every dashboard "zero" was actually
`unavailable`/`unknown` from a config-reload restart, rendered as if it
were a real reading. This is stock HA behavior, not specific to this
testbed: any wireless sensor that occasionally drops a beat, or any HA
instance that gets restarted (which is to say, all of them, on every
update), will produce this exact artifact.

**But then the AI kept going and tried to explain every dip this way** —
including several that didn't line up with any restart at all. Called
out on it directly ("Highly suspicious conclusion??? That can't be
right"), a proper re-check of every restart timestamp against every dip
timestamp showed only some of them matched. The rest needed a different
explanation.

## Act 2: chasing the one dip that wasn't a restart

One humidity dip, close to 4 AM, had no restart anywhere near it. It
also didn't behave like the interpolation artifacts seen elsewhere (see
Act 3) — a single humidity reading, straight to `0.0`, for exactly one
sample, then straight back to 59.7%. Traced through MariaDB with a
timezone-corrected query:

```
sensor.realworld_humidity   0.0    2026-08-25 04:14:02
sensor.realworld_humidity   59.7   2026-08-25 04:14:28
```

Confirmed at the wire level too — the raw MQTT log (piped straight from
`mosquitto_sub`, no transformation applied) shows the same thing:
`rl/humidity 0.0` really was published. Not a dashboard artifact this
time. A real, bad, in-range sensor reading made it all the way to MQTT.

The obvious next guess — "the sensor glitched, that's just what cheap
DHT-class hardware does" — needed a source, not a shrug. RealWorld's
own code (`RL.java`) already had a "sanetize values" block before
publishing to MQTT:

```java
if (hu < 0 || hu > 100) {
    hu = l_hu;
}
```

`0.0` is inside `[0, 100]`. The guard doesn't catch it. But RealWorld's
own MySQL-logging path (a second, independent, older code path in the
same file) has a stricter check that already knew better:

```java
if (humidity < 5) {
    return;
}
```

Querying RealWorld's own database for the same minute confirms it —
`office_environment` shows an unbroken 59.7% straight through 04:14,
no dip at all, because that path already filters exactly this failure
mode. **The MQTT path and the MySQL-logging path had different
thresholds for the same sensor, in the same file, and nobody had
noticed until this exact glitch surfaced on a brand new HA dashboard.**
That's not a Home Assistant bug, not an RRDtool bug, not even really a
dashboard bug — it's an inconsistency between two sanitizers in
existing, years-old code that had simply never been exercised side by
side before.

**Fixed** — `RL.java`'s MQTT sanitize path now uses the same `< 5`
threshold as the DB-insert path:

```java
if (hu < 5 || hu > 100) {
    // <5 is a known DHT-class failure mode: a bad checksum read
    // often comes back as exactly 0%, which is in-range for a
    // naive 0-100 check. insertSensorData() already dropped these
    // from the MySQL log; this brings MQTT in line with it.
    hu = l_hu;
}
```

## Act 3: what RRDtool does with the same gaps — fumbling with RRD, honestly

In parallel with the Lovelace dashboard, the same MQTT stream was piped
into RRDtool (`rrdtool-demo/` in this repo — `collect.sh` subscribes
`rl/#` and feeds each reading into one RRD per sensor; `graph.sh`
renders a PNG). Where HA drew a hard drop to 0, RRDtool drew a narrower
trough — humidity briefly plotted in the 30s-40s against a real value
that never left the high 50s. Confirmed against `raw-readings.log`
(every MQTT message tee'd to disk before `rrdtool update`) that the raw
stream carried no bad value at any of these timestamps — RRDtool's own
consolidation, linearly interpolating across an update gap, was doing
this to itself.

The first attempted fix was `--step 300` on the graph (matching the
sensors' actual publish cadence instead of the RRD's raw 30s
resolution) — necessary, and it did kill a genuinely wrong sawtooth of
disconnected single-point spikes the raw resolution was drawing through
every gap. But the humidity graph *still* looked oddly gappy next to
temperature/pressure/light afterward, worth chasing rather than
shrugging off.

The actual reason: RealWorld only publishes to MQTT `if (hu != l_hu)` —
on change, not on a fixed interval (`RL.java`, `fetchSensor()`).
Temperature and light change almost every polling cycle in a normal
office; humidity, reported to one decimal place, can legitimately sit
on the same value for 20+ minutes. **Those gaps are correct** — real
"no news" periods, not missing data — confirmed by measuring the actual
inter-publish gaps in `raw-readings.log` (median 52s, 90th percentile
~5 minutes, longest real gap ~22 minutes).

The bug was RRDtool's `heartbeat` (90s, same for every sensor, set
before any of this was known) being far shorter than humidity's normal
"no news" interval — so RRD marked those honest silences `unknown`
rather than holding the last value flat, which is what "no news" should
look like on a graph. First fix attempt: `rrdtool tune humidity.rrd -h
value:3600`, raising only humidity's heartbeat, on the assumption that
temperature/pressure/light — which change almost every polling cycle —
didn't have this problem.

**That assumption was wrong, and it took Walter looking at the "fixed"
dashboard to catch it** — the temperature and pressure graphs had the
exact same spikes-to-axis-floor artifact, just smaller and easier to
miss at a glance, because their real gaps are rarer (a slow network
hiccup, a missed poll) rather than baked into the sensor's own publish
logic the way humidity's is. Measuring actual inter-publish gaps in
`raw-readings.log` for all four topics confirms it — every sensor
except light had a real max gap well past the shared 90s heartbeat:

| sensor | median gap | p90 gap | max gap observed |
|---|---|---|---|
| light | ~15s | 52s | 56s |
| temperature | 28s | 108s | 381s |
| humidity | 52s | ~293s | 1353s |
| pressure | — | 432s | 676s |

Light's cadence is tight enough that the shared 90s heartbeat was
never actually wrong for it. The other three all needed their own,
individually-measured heartbeat — not "tighten it" (the earlier, also
wrong, first guess in this same investigation), not "loosen just the
one sensor that looked broken," but **measure each data source's own
real gap distribution and set heartbeat from that, per sensor.**

`rrdtool tune` alone wasn't enough to actually fix the dashboard,
either — it only changes how *future* updates are consolidated; the
`-nan` slots already baked into the last 24h of history under the old,
too-short heartbeat don't get retroactively repaired. The real fix was
to rebuild each 24h RRD from scratch (correct heartbeat from the start)
and backfill it from RealWorld's own MySQL log for that exact window —
the same clean, gap-free, minute-resolution ground truth used for the
[2-year graphs in Act 4](#act-4-what-two-years-of-clean-data-actually-looks-like) below — then let the live MQTT collector
continue from where the backfill left off.

For anyone creating these RRDs fresh (the four in `rrdtool-demo/rrd/`
were deliberately hand-run once on the command line rather than
scripted, specifically so this step is visible rather than hidden in a
`.sh` file), the corrected version — heartbeat tuned per sensor from
measured data, not copy-pasted — looks like this:

```
rrdtool create rrd/temperature.rrd --step 30 \
  DS:value:GAUGE:600:-40:60 \
  RRA:AVERAGE:0.5:1:2880 RRA:AVERAGE:0.5:10:2016 RRA:AVERAGE:0.5:120:8760
rrdtool create rrd/pressure.rrd --step 30 \
  DS:value:GAUGE:900:800:1100 \
  RRA:AVERAGE:0.5:1:2880 RRA:AVERAGE:0.5:10:2016 RRA:AVERAGE:0.5:120:8760
rrdtool create rrd/humidity.rrd --step 30 \
  DS:value:GAUGE:3600:0:100 \
  RRA:AVERAGE:0.5:1:2880 RRA:AVERAGE:0.5:10:2016 RRA:AVERAGE:0.5:120:8760
rrdtool create rrd/light.rrd --step 30 \
  DS:value:GAUGE:300:0:100 \
  RRA:AVERAGE:0.5:1:2880 RRA:AVERAGE:0.5:10:2016 RRA:AVERAGE:0.5:120:8760
```

The general lesson, arrived at the hard way, twice, in the same
investigation: **heartbeat is not a single value you pick once and
apply project-wide — it's a per-data-source setting that has to match
that specific source's real publish cadence, measured, not guessed.**
Every sensor in this demo shares one MQTT broker, one collector script,
and one RRD schema, and still needed four different answers. If you
only fix the one gap you can see, assume there are others you can't.

## Act 4: what two years of clean data actually looks like

RealWorld's MySQL database (`office_environment`) turned out to hold
continuous minute-resolution readings going back to September 2024 —
over a million rows, sanitized by the stricter of the two thresholds
from Act 2 the whole time, meaning it never had this bug's artifact to
begin with. Rather than let the RRDtool demo remain a single overnight
snapshot, that entire history was backfilled straight into fresh RRDs
(90 days at 1-minute resolution, a year at hourly, several years at
daily min/avg/max) — real ground-truth data, not a demo dataset:

![Two years of real temperature data, two full seasonal cycles, no artifacts](rrdtool-demo/screenshots/rrd-temperature-2y.png)

![Two years of real humidity data tracking the same seasons](rrdtool-demo/screenshots/rrd-humidity-2y.png)

Two full seasonal cycles, visible directly in an office that has no
climate control worth mentioning. No fabricated dips, no interpolation
artifacts worth mentioning at this timescale — because this data was
never routed through either of the two bugs above. This is what a
genuinely long-lived, honestly-instrumented sensor deployment looks
like, and it's the kind of graph neither HA's default Recorder
retention (10 days of raw states by default) nor a from-scratch RRD
setup gets you for free — it took an existing app that had already been
running for two years.

## What this is actually about

A handful of separate, small, boring bugs, none of them dramatic on
their own: a dashboard card that coerces missing data to zero, two
sanitizer thresholds in one file that drifted out of sync, and an RRD
heartbeat tuned once, declared fixed, and found to still be wrong on
three-quarters of the sensors it was supposed to cover. None of them
would have surfaced without actually running the thing overnight and
looking hard at what came back — and, repeatedly, without someone
looking over the AI's shoulder and saying "that conclusion looks
suspicious," or "that's still wrong," or "that graph doesn't look like
the others." The first AI-generated restart explanation was plausible,
partially correct, and still wrong on its own. The next attempt jumped
to "sensor glitch" a beat too early, before actually reading the source
code that had the real answer in it the whole time. Then, fixing the
RRD heartbeat for the one sensor with the visibly obvious problem and
calling it done — when the identical bug was sitting quietly in two
other graphs on the same dashboard, just smaller. Every one of those
corrections came from a human actually looking at the output, not from
the AI catching its own mistake first.

The fix, every single time, was the same: go one level closer to the
actual source of truth — the restart logs, then the raw MQTT log, then
RealWorld's own database, then a plain measurement of every sensor's
real gap distribution instead of trusting the one graph that happened
to look broken — instead of trusting the dashboard, the RRD, or the
first "fixed" screenshot.

If you're building anything — dashboard, alert, report — on top of
time-series sensor data, whatever tool you're using has made a decision
about what to do with a gap or a bad reading, and that decision is
probably not documented anywhere you'll find before it bites you. And
if an AI tells you it's fixed, check the other three graphs anyway.
