#!/bin/bash
# Subscribes to the RealWorld sensor topics and feeds each reading straight
# into its RRD file. No polling, no batching: one MQTT message in, one
# rrdtool update out. RRDtool's own heartbeat/step handling absorbs the
# irregular publish rate — see HOWTO-rrdtool.md for why this needs no
# extra scheduling logic on our side.
set -euo pipefail

BROKER_HOST="${BROKER_HOST:-localhost}"
BROKER_PORT="${BROKER_PORT:-1883}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RRD_DIR="$SCRIPT_DIR/rrd"
RAW_LOG="$SCRIPT_DIR/raw-readings.log"

declare -A TOPIC_TO_RRD=(
  [rl/temperature]="$RRD_DIR/temperature.rrd"
  [rl/pressure]="$RRD_DIR/pressure.rrd"
  [rl/humidity]="$RRD_DIR/humidity.rrd"
  [rl/light]="$RRD_DIR/light.rrd"
)

mosquitto_sub -h "$BROKER_HOST" -p "$BROKER_PORT" -t 'rl/#' -v |
while read -r topic value; do
  echo "$(date '+%Y-%m-%d %H:%M:%S') $topic $value" >> "$RAW_LOG"
  rrd="${TOPIC_TO_RRD[$topic]:-}"
  if [ -n "$rrd" ]; then
    rrdtool update "$rrd" "N:$value" || echo "update failed for $topic=$value" >&2
  fi
done
