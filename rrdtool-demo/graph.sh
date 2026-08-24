#!/bin/bash
# Renders a PNG graph per sensor from the RRDs collect.sh has been feeding.
# Run any time; the RRD files themselves never grow past their fixed size
# no matter how long collect.sh has been running - that's the whole point.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="${1:-$DIR/graphs}"
mkdir -p "$OUT_DIR"

rrdtool graph "$OUT_DIR/temperature.png" \
  --title "Temperature (last 24h)" --vertical-label "°C" -w 800 -h 300 \
  DEF:temp="$DIR/rrd/temperature.rrd":value:AVERAGE \
  LINE2:temp#c0392b:"Temperature"

rrdtool graph "$OUT_DIR/pressure.png" \
  --title "Pressure (last 24h)" --vertical-label "hPa" -w 800 -h 300 \
  DEF:pres="$DIR/rrd/pressure.rrd":value:AVERAGE \
  LINE2:pres#2980b9:"Pressure"

rrdtool graph "$OUT_DIR/humidity.png" \
  --title "Humidity (last 24h)" --vertical-label "%" -w 800 -h 300 \
  DEF:hum="$DIR/rrd/humidity.rrd":value:AVERAGE \
  LINE2:hum#16a085:"Humidity"

rrdtool graph "$OUT_DIR/light.png" \
  --title "Light (last 24h)" --vertical-label "lx" -w 800 -h 300 \
  DEF:lux="$DIR/rrd/light.rrd":value:AVERAGE \
  LINE2:lux#f39c12:"Light"

echo "Graphs written to $OUT_DIR"
