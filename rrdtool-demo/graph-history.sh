#!/bin/bash
# Renders full-history PNGs from rrd-history/ (see create-history-rrds.sh).
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RRD_DIR="$DIR/rrd-history"
OUT_DIR="${1:-$DIR/graphs-history}"
mkdir -p "$OUT_DIR"

rrdtool graph "$OUT_DIR/temperature-2y.png" \
  --start -730d --end now --width 900 --height 300 \
  --title "Temperature (2 years, real backfilled data)" --vertical-label "°C" \
  DEF:t="$RRD_DIR/temperature.rrd":temperature:AVERAGE \
  LINE1:t#c0392b:"Temperature"

rrdtool graph "$OUT_DIR/pressure-2y.png" \
  --start -730d --end now --width 900 --height 300 \
  --title "Pressure (2 years, real backfilled data)" --vertical-label "hPa" \
  DEF:p="$RRD_DIR/pressure.rrd":pressure:AVERAGE \
  LINE1:p#27ae60:"Pressure"

rrdtool graph "$OUT_DIR/humidity-2y.png" \
  --start -730d --end now --width 900 --height 300 \
  --title "Humidity (2 years, real backfilled data)" --vertical-label "%" \
  DEF:h="$RRD_DIR/humidity.rrd":humidity:AVERAGE \
  LINE1:h#2980b9:"Humidity"

rrdtool graph "$OUT_DIR/light-2y.png" \
  --start -730d --end now --width 900 --height 300 \
  --title "Light (2 years, real backfilled data)" --vertical-label "lx (relative)" \
  DEF:l="$RRD_DIR/light.rrd":light:AVERAGE \
  LINE1:l#e67e22:"Light"

echo "Graphs written to $OUT_DIR"
