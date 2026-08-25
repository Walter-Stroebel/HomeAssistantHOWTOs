# Home Assistant HOWTOs

Short, verified writeups for Home Assistant problems that get talked about
a lot and solved badly — usually because the "solution" people reach for
is more work than the one that's already built in.

Every HOWTO here was actually run against a live Home Assistant instance
before being written down. No copy-pasted advice, no "should work."

## Authorship

These writeups are drafted by Claude (Anthropic), working alongside me
against a real testbed, and proofread/corrected by me before anything
gets committed. Where it's relevant to the story itself (see
[HOWTO-rrdtool.md](HOWTO-rrdtool.md)), the AI's own wrong turns are
described honestly rather than edited out.

## HOWTOs

Read in order if you're new here — later ones assume the setup from
earlier ones (a running HA instance, an MQTT broker with real data on
it) rather than re-explaining it each time.

1. [**Stop fighting Recorder/SQLite bloat — just point it at MariaDB**](HOWTO-useMariadb.md).
   Home Assistant's database keeps growing, people write custom purge
   integrations and hand-tune retention YAML to fight it, and the actual
   fix is one `db_url` line — Recorder migrates the data for you.

2. [**Your sensor doesn't speak Home Assistant — that's fine, MQTT does**](HOWTO-mqtt-dashboard.md).
   Most homegrown or repurposed sensors don't publish HA's
   auto-discovery format — five lines of YAML per sensor and a plain
   YAML dashboard (no custom cards) gets them onto a real, live,
   graphing view.

3. [**Your dashboard is lying to you — a real overnight investigation, warts and all**](HOWTO-rrdtool.md).
   An "impossible" sensor dip on the dashboard from #2 turned into
   three separate real bugs: HA's history-graph card fabricating zero
   from a restart-induced dropout, a years-old sanitizer inconsistency
   in an existing app, and RRDtool's own interpolation artifact — plus
   two years of real backfilled data to show what honest long-range
   sensor graphs actually look like once those are fixed.

4. [**We did it again, on real hardware — HAOS on a Raspberry Pi 4**](HOWTO-real-hardware.md).
   Same MariaDB/Recorder and RRDtool stories as #1 and #3, this time
   against a fresh Home Assistant OS install instead of Docker on a
   regular Linux box — including the honest bit about what "no Docker"
   actually means once you look at what the App store is really doing.

More to come as they turn up.

## License

MIT — see [LICENSE](LICENSE).
