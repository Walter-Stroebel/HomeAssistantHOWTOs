#!/bin/bash
# Creates rrd-history/*.rrd sized for years of data (not the 24h demo RRDs
# in rrd/), then backfills them from RealWorld's own MySQL log
# (office_environment) — years of real, already-sanitized minute-resolution
# sensor readings, independent of MQTT/HA entirely. See HOWTO-rrdtool.md
# ("Act 4") for why this dataset is worth graphing on its own.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RRD_DIR="$DIR/rrd-history"
mkdir -p "$RRD_DIR"

MYSQL_HOST="${MYSQL_HOST:-127.0.0.1}"
MYSQL_USER="${MYSQL_USER:-env_user}"
MYSQL_PASS="${MYSQL_PASS:?set MYSQL_PASS to RealWorld's env_user password (see ~/Prj/RealWorld/src/main/java/nl/infcomtec/realworld/DBUtil.java)}"
MYSQL_DB="${MYSQL_DB:-myrlenv}"

mysql_query() {
  mysql -h"$MYSQL_HOST" -u"$MYSQL_USER" -p"$MYSQL_PASS" "$MYSQL_DB" -N -e "$1" 2>/dev/null
}

START=$(mysql_query "SELECT MIN(at)-60 FROM office_environment;")
echo "Backfill start: $START ($(date -d @"$START"))"

declare -A RANGES=(
  [temperature]="-40:60"
  [pressure]="800:1100"
  [humidity]="0:100"
  [light]="0:100"
)

for name in temperature pressure humidity light; do
  rm -f "$RRD_DIR/$name.rrd"
  rrdtool create "$RRD_DIR/$name.rrd" \
    --start "$START" --step 60 \
    "DS:$name:GAUGE:600:${RANGES[$name]}" \
    RRA:AVERAGE:0.5:1:129600 \
    RRA:AVERAGE:0.5:60:8760 \
    RRA:AVERAGE:0.5:1440:1100 \
    RRA:MIN:0.5:1440:1100 \
    RRA:MAX:0.5:1440:1100
done
echo "Created RRDs in $RRD_DIR (90d @1min, 1y @1h, ~3y @1d min/avg/max)"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

mysql_query "SELECT at, temp, bmp_pres, humidity, light FROM office_environment ORDER BY at;" \
  > "$TMP/history.tsv"
echo "Fetched $(wc -l < "$TMP/history.tsv") rows from office_environment"

awk '{print $1":"$2}' "$TMP/history.tsv" > "$TMP/temperature.txt"
awk '{print $1":"$3}' "$TMP/history.tsv" > "$TMP/pressure.txt"
awk '{print $1":"$4}' "$TMP/history.tsv" > "$TMP/humidity.txt"
awk '{print $1":"$5}' "$TMP/history.tsv" > "$TMP/light.txt"

for name in temperature pressure humidity light; do
  split -l 5000 -d --additional-suffix=.txt "$TMP/$name.txt" "$TMP/${name}_chunk_"
  for f in "$TMP/${name}_chunk_"*.txt; do
    rrdtool update "$RRD_DIR/$name.rrd" $(cat "$f")
  done
  echo "$name backfilled"
done

echo "Done. Run graph-history.sh to render."
