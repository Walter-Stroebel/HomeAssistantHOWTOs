# We did it again, on real hardware — HAOS on a Raspberry Pi 4

## The problem people think they have

"Docker is for servers, I just want to run Home Assistant on a spare Pi
without learning container plumbing."

## What we actually did

HOWTO #1 and #3 ran everything against Home Assistant Core in a Docker
container on a regular Linux box. That's a legitimate way to run HA, but
it's not how most people meet it — most people meet it as **HAOS**
(Home Assistant Operating System), a purpose-built appliance image you
flash onto an SD card and never think about as "a Linux box" again.

So we did the MariaDB/Recorder story and the RRDtool story again, this
time for real: a wiped Raspberry Pi 4, a fresh HAOS install, onboarded
from scratch, MariaDB and RRDtool both added afterward — no shortcuts,
no pre-baked config carried over from the Docker testbed.

*(Drafted by Claude, proofread and corrected by me — see the
[README](README.md#authorship).)*

## What you need

- A Raspberry Pi 4 (or 5), a good SD card (or USB SSD — HAOS supports
  both, we used SD for this writeup), and the
  [Home Assistant Green/HAOS installer](https://www.home-assistant.io/installation/)
  or Raspberry Pi Imager with the HAOS image.
- Nothing else. That's the actual point of this HOWTO.

## 1. Flash and onboard

Flash `haos_rpi4-64-<version>.img.xz` to the SD card, boot the Pi, wait
for it to come up at `http://homeassistant.local:8123`, and walk through
the first-run wizard: create a user, set your home location (the wizard
can detect it via a one-time external lookup, or you can enter it
manually), decide on analytics sharing, and you're done. No terminal, no
config file, nothing to type. This part of the "no-Docker" story is
completely true and worth saying plainly: HAOS's onboarding is
genuinely easier than the container route.

## 2. "Add-ons" are now called "Apps" — and here's the honest bit

If you've read older Home Assistant docs or forum posts, they'll tell
you to go to **Settings → Add-ons → Add-on Store**. As of the HAOS
version we tested against (18.2, HA Core 2026.8.3), that's been renamed
to **Settings → Apps → App store**. Same thing, new name — HA's own
in-app text even says so: "You can use this app (formerly known as
add-on)..."

Here's the part worth being upfront about, since the whole reason this
HOWTO exists is "no Docker": **every app in that store is a Docker
container.** HAOS's Supervisor manages them for you, and the UI never
uses the word "Docker" anywhere — but underneath, installing MariaDB
from the App store is Supervisor pulling and running a Docker image,
exactly like `docker compose up -d` did in HOWTO #1.

We're not pointing this out as a gotcha or a knock against HAOS. If
anything it's the opposite: Docker under the hood is a *reasonable*
answer to how genuinely messy the Linux ecosystem has become for
running the same software reliably across wildly different hardware —
SBCs, NUCs, VMs, bare metal, different kernels, different init systems.
Wrapping that complexity behind an install button most people will
never need to think about is a fair trade, not a shortcut. It just
means "no Docker" is true from the user's chair and not true one layer
down, and a HOWTO that's supposed to show how things actually work
should say so.

## 3. Install MariaDB (as an App) — and the "is this stuck?" moment

Settings → Apps → App store → **MariaDB** → Install. It comes
pre-configured with a `homeassistant` database, login, and grant — the
only thing missing is a password, which the app will refuse to start
without (a real, useful validation error, not a silent failure):

Settings → Apps → MariaDB → Configuration → edit the `homeassistant`
login → set a password → Save → Start.

Here's a real thing that happened, worth naming rather than editing
out: partway through installing apps, the UI sat on "Loading"/
"Starting" for what felt like a full minute with zero visible progress,
more than once. Both of us briefly assumed something had hung. It
hadn't — a Pi's SD card is slow, and Linux buffers writes in RAM first
(near-instant, looks done) before flushing to the actual card later
(slow, decoupled from when the work visually appeared to finish). A
plain page reload usually revealed real progress that just hadn't
surfaced yet. If an app install looks stuck on this hardware, reload
before assuming it failed.

**Speaking of MQTT protocol versions**, this is also where an old habit
almost caused a wasted step: an earlier HOWTO in this series had to
force the MQTT integration to protocol 3.1.1 explicitly, because the
broker in use back then was a genuinely ancient 2019-era Mosquitto that
only spoke 3.1/3.1.1. Muscle memory nearly repeated that same
workaround here without checking — but the broker actually in use for
this HOWTO had since been upgraded to Mosquitto 2.0.21, which speaks
MQTT 5 natively. Checking first (`dpkg -l | grep mosquitto` on the
broker host) instead of assuming saved an unnecessary "Other settings"
detour; the default protocol connected on the first try. Don't carry
forward a workaround from an older writeup without re-checking whether
the thing it was working around is still true.

## 4. Point Recorder at it

Same one config line as HOWTO #1, just a different hostname — Supervisor
gives every app a DNS name matching its slug, so MariaDB is reachable at
`core-mariadb` from Home Assistant Core, no IP address needed:

```yaml
# configuration.yaml
recorder:
  db_url: mysql://homeassistant:<your-password>@core-mariadb/homeassistant?charset=utf8mb4
```

You'll need a way to edit `configuration.yaml` on HAOS, since there's no
shell by default — see step 6, or install the **File editor** app first
(Settings → Apps → App store → File editor → Install → Start), which
gives you a browser-based YAML editor with syntax checking, right in the
HA frontend.

Restart Home Assistant (Settings → System → **Restart Home Assistant**
— not "Quick reload," which only reloads YAML-defined entities and
won't reconnect Recorder to a new database).

## 5. Verify it, the same way as before

Same gotcha as HOWTO #1: **the migration is silent on success.** No log
line announces it. Recorder just starts writing to the new database
instead, and the old `home-assistant_v2.db` SQLite file is left on disk,
unused and un-deleted — don't mistake its continued existence for a
sign the switch failed.

The first verification attempt here reached for the **phpMyAdmin** app
(Settings → Apps → App store → phpMyAdmin → Install → Start → Open Web
UI) — a whole extra install just to click through a web UI and eyeball
a table listing. It worked, but it was more than the question needed.
The faster path, once you've already got the Advanced SSH & Web
Terminal app from step 6 below (which bundles a real `mysql` client):

```
$ mysql -h core-mariadb -u homeassistant -p<your-password> homeassistant \
  -e "SELECT COUNT(*) FROM states; SELECT COUNT(*) FROM events;"
```

Non-zero, growing counts mean it worked. Install phpMyAdmin later if
you actually want a browser-based database GUI going forward — just
don't reach for it as the first thing when a one-line query answers the
question directly.

## 6. RRDtool doesn't have an App — here's what does

Unlike MariaDB, there's no RRDtool entry anywhere in the App store
(checked the full list, official and community). This is the one place
HAOS doesn't give you a button. What it does give you is the
**Advanced SSH & Web Terminal** app (Settings → Apps → App store →
Advanced SSH & Web Terminal → Install), which is a real Alpine Linux
shell with `apk`, the Alpine package manager — set a username/password
in its Configuration tab, add `rrdtool` under its `packages` list, save,
and start. RRDtool (and, as a bonus, a real `mysql` client and
`mosquitto_sub`) get installed automatically every time the app starts.

Open its Web UI (a proper terminal, not a form) and confirm:

```
$ rrdtool --version
RRDtool 1.10.2 ...
```

## 7. Wire up MQTT and collect

If you already have an MQTT broker on your network (from HOWTO #2, or
your own setup), add it the normal way: Settings → Devices & services →
Add integration → **MQTT** → "Manually enter the MQTT broker connection
details" → broker hostname/IP, port 1883. HA will default to negotiating
MQTT protocol version 5 and fall back automatically if your broker only
speaks 3.1.1 — older brokers may need that forced explicitly under
"Other settings," but any broker from the last few years handles this
without any extra configuration.

We fed this from a small always-on app that publishes room sensor
readings (temperature, pressure, humidity, light) to plain
`sensor/<name>` MQTT topics — not in Home Assistant's auto-discovery
format, so it needed manual `mqtt: sensor:` entries, same as HOWTO #2:

```yaml
mqtt:
  sensor:
    - name: "Room Temperature"
      unique_id: room_temperature
      state_topic: "sensor/temperature"
      unit_of_measurement: "°C"
      device_class: temperature
      state_class: measurement
    # ...repeat for pressure, humidity, light
```

Restart, then check Developer Tools → States for real, live values.
(One thing that surprised us here: HA silently converts a sensor's
declared unit into whatever unit system your profile is set to — a
value published in hPa can show up as psi, °C as °F. That's normal
frontend behavior, not a bug in your sensor config; check the raw MQTT
payload if a displayed number looks implausible before assuming
something's broken.)

In the SSH app's terminal, create the RRDs and start collecting:

```bash
mkdir -p /homeassistant/rrd && cd /homeassistant/rrd

rrdtool create temperature.rrd --step 30 \
  DS:temperature:GAUGE:600:-40:60 \
  RRA:AVERAGE:0.5:1:2880 RRA:AVERAGE:0.5:10:2016 RRA:AVERAGE:0.5:120:8760
# repeat for pressure/humidity/light with their own DS name and range

cat > collect.sh << 'EOF'
#!/bin/zsh
mosquitto_sub -h <broker-host> -p 1883 -t 'sensor/#' -v |
while read -r topic value; do
  case "$topic" in
    sensor/temperature) rrdtool update /homeassistant/rrd/temperature.rrd "N:$value" ;;
    sensor/pressure)    rrdtool update /homeassistant/rrd/pressure.rrd    "N:$value" ;;
    sensor/humidity)    rrdtool update /homeassistant/rrd/humidity.rrd    "N:$value" ;;
    sensor/light)       rrdtool update /homeassistant/rrd/light.rrd       "N:$value" ;;
  esac
done
EOF
chmod +x collect.sh
nohup ./collect.sh > collector.log 2>&1 & disown
```

RRDtool's own step/heartbeat absorbs the irregular publish cadence real
sensors have — no polling loop needed on our side (see HOWTO #3 for why
per-sensor heartbeats matter and what happens when you get one wrong).
Confirmed with `rrdtool lastupdate temperature.rrd` within seconds of
starting the collector.

## What this actually costs you

Nothing beyond what HOWTO #1 already costs — the App store route uses
the same Docker images under the hood, so the RAM/disk math is
identical (+100–150MB for MariaDB, roughly). What's genuinely different
on HAOS is convenience: no `docker compose`, no manual container
networking, an install button and a DNS name (`core-mariadb`) instead
of a hostname/port you have to remember. The one real gap is RRDtool —
if you want it, you're getting a real shell via the SSH app rather than
a dedicated button, which is a fair trade for a tool niche enough that
nobody's packaged an App for it yet.
