# Your sensor doesn't speak Home Assistant — that's fine, MQTT does

## The problem people think they have

"I've got a sensor (DIY, an old smart-home gadget, some existing app I
already run) that publishes readings to MQTT, but it doesn't show up in
Home Assistant, and every guide I find assumes I'm buying a
Zigbee/Z-Wave device that just works out of the box."

## The problem they actually have

Home Assistant's MQTT integration has two very different modes, and
almost every "add a device" tutorial only covers one of them:

- **Discovery mode** — a device publishes a special JSON payload to a
  `homeassistant/...` topic describing itself, and HA creates the
  entity automatically. This is what commercial smart-home gear (and
  ESPHome, Zigbee2MQTT, etc.) does, and it's genuinely plug-and-play.
- **Plain topics** — a device (or your own script, or an existing app
  you already run) just publishes a bare value to a topic like
  `sensor/temperature`, with no metadata at all. HA has no way to guess
  this should become a sensor, what unit it's in, or what to call it.

If what you've got falls into the second bucket — which is most
homegrown or repurposed sensor setups — you write five lines of YAML
per sensor, once, and you're done. This isn't a workaround; it's the
documented, supported way to do exactly this.

*(Drafted by Claude, proofread and corrected by me — see the
[README](README.md#authorship).)*

## What you need

- An MQTT broker already running somewhere on your network, with
  something already publishing real values to it. (If you don't have a
  broker yet: [Mosquitto](https://mosquitto.org/) is the standard
  choice, and HAOS users can install it as an App — Settings → Apps →
  App store → **Mosquitto broker**. This HOWTO assumes you're past that
  part.)
- A way to check what's actually on your broker before touching HA at
  all: `mosquitto_sub -h <broker> -t '#' -v` from any machine with the
  Mosquitto command-line tools installed, subscribed to every topic,
  will print everything flowing through it. If you see your sensor's
  values scroll past here, HA can use them. If you see nothing, fix
  that first — this HOWTO can't help with a publisher that isn't
  actually publishing.

## 1. Add the MQTT integration (if you haven't already)

Settings → Devices & services → Add integration → **MQTT** → "Manually
enter the MQTT broker connection details" → your broker's
hostname/IP and port (1883 is the standard default). Leave username/
password blank if your broker allows anonymous connections, or fill
them in if it doesn't.

## 2. Confirm your topic names and value format

Before writing any YAML, look at exactly what `mosquitto_sub` showed
you. You need, for each sensor:

- the exact topic name (case-sensitive, and note that a leading or
  trailing typo in a topic string will not error — it will just never
  match anything, silently)
- whether the payload is a bare number (`23.5`) or something wrapped in
  JSON (`{"temp": 23.5}`) — the setup below assumes bare numbers; JSON
  payloads need a `value_template` line, which is one more line per
  sensor but otherwise the same idea

## 3. Add the sensors manually

In `configuration.yaml`:

```yaml
mqtt:
  sensor:
    - name: "Room Temperature"
      unique_id: room_temperature
      state_topic: "sensor/temperature"
      unit_of_measurement: "°C"
      device_class: temperature
      state_class: measurement
    - name: "Room Pressure"
      unique_id: room_pressure
      state_topic: "sensor/pressure"
      unit_of_measurement: "hPa"
      device_class: pressure
      state_class: measurement
    - name: "Room Humidity"
      unique_id: room_humidity
      state_topic: "sensor/humidity"
      unit_of_measurement: "%"
      device_class: humidity
      state_class: measurement
    - name: "Room Light"
      unique_id: room_light
      state_topic: "sensor/light"
      unit_of_measurement: "lx"
      device_class: illuminance
      state_class: measurement
```

`unique_id` matters more than it looks — without it, the entity still
works, but it won't get a stable history/statistics record across
restarts, and you can't customize it from the UI later. `device_class`
and `state_class: measurement` aren't cosmetic either: they're what
tell Recorder this is a numeric time-series worth graphing and
long-term-statistics-tracking, not just a text state.

Restart Home Assistant (not "Quick reload" — new `mqtt:` sensor entries
are picked up by a full restart more reliably than the YAML-only
reload). Check Developer Tools → States for `sensor.room_temperature`
etc. with real, updating values. If a sensor shows `unknown` and never
changes, re-check the topic name character-for-character against what
`mosquitto_sub` actually showed you — that's the single most common
mistake here, and it fails silently rather than with an error.

## 4. Put it on a dashboard

Auto-generated dashboards will pick these up automatically, but a
purpose-built view is one YAML file. Home Assistant's default dashboard
mode is a database-backed UI editor, not a file — to use a plain YAML
dashboard like this one, you register a *new*, separate dashboard file
alongside it (your default UI dashboard is untouched):

```yaml
# configuration.yaml
lovelace:
  dashboards:
    room-sensors:
      mode: yaml
      title: Room Sensors
      icon: mdi:chart-line
      filename: dashboard-room-sensors.yaml
```

```yaml
# dashboard-room-sensors.yaml (same folder as configuration.yaml)
title: Room Sensors
views:
  - title: Sensors
    path: sensors
    icon: mdi:chart-line
    type: panel
    cards:
      - type: vertical-stack
        cards:
          - type: entities
            title: Current readings
            entities:
              - entity: sensor.room_temperature
              - entity: sensor.room_pressure
              - entity: sensor.room_humidity
              - entity: sensor.room_light
          - type: history-graph
            title: Temperature
            hours_to_show: 24
            entities:
              - entity: sensor.room_temperature
          - type: history-graph
            title: Pressure
            hours_to_show: 24
            entities:
              - entity: sensor.room_pressure
          - type: history-graph
            title: Humidity
            hours_to_show: 24
            entities:
              - entity: sensor.room_humidity
          - type: history-graph
            title: Light
            hours_to_show: 24
            entities:
              - entity: sensor.room_light
```

Restart again. A new "Room Sensors" entry appears in the sidebar, with
one panel showing live values plus four rolling 24-hour graphs — no
custom cards, no frontend plugins, just Home Assistant's built-in
`entities` and `history-graph` card types.

## What this actually costs you

Nothing beyond the five minutes it takes to type the YAML. This is the
"boring, no plugins, no custom integration" way to get sensor data in —
which is exactly why it's worth knowing before reaching for something
heavier. The tradeoff, and it's a real one worth knowing up front: the
stock `history-graph` card has its own honest limitations (it renders a
missing/`unavailable` reading as a hard drop to zero rather than a gap
— see the [next HOWTO](HOWTO-rrdtool.md) for exactly how that bit us,
and why it's worth checking any "impossible-looking" dip against the
Recorder database directly before assuming your sensor is broken).
