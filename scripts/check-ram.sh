#!/usr/bin/env bash
set -euo pipefail

PID="$(pgrep -x quickshell | head -n1 || true)"
if [[ -z "$PID" ]]; then
  echo "quickshell is not running" >&2
  exit 1
fi

echo "quickshell PID: $PID"
awk '
  /^(Rss|Pss|Private_Clean|Private_Dirty):/ {
    kb = $2 + 0
    printf "  %-15s %8d kB  (%6.1f MiB)\n", $1, kb, kb / 1024.0
  }
' "/proc/$PID/smaps_rollup"
