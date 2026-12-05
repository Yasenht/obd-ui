#!/bin/sh
# Full flash backup of the Freematics ONE+ in small, verified pieces.
#
# Why: the device's USB adapter (CH340) on macOS's built-in driver drops a few
# bytes on long reads, so a single 16 MB `read_flash` fails with
# "Corrupt data". Here every 128 KB piece is read on its own (esptool checks
# each piece with an MD5 computed on the device) and retried on failure.
# Reading never changes anything on the device.
#
# Usage:  sh flash_backup.sh [PORT]
# Optional environment: OUT (output file), TOTAL (bytes, default 16 MB),
#                       BAUD (default 115200), CHUNK (default 128 KB).

PORT="${1:-/dev/cu.usbserial-10}"
TOTAL=$(( ${TOTAL:-0x1000000} ))
CHUNK=$(( ${CHUNK:-0x20000} ))
BAUD="${BAUD:-115200}"
OUT="${OUT:-$HOME/Documents/freematics_backup_$(date +%Y%m%d).bin}"
PY="$HOME/.platformio/penv/bin/python"
ESPTOOL="$HOME/.platformio/packages/tool-esptoolpy/esptool.py"
MAX_TRIES=10

if [ ! -e "$PORT" ]; then
  echo "Device not found at $PORT. Check the USB cable, then run: ls /dev/cu.*"
  exit 1
fi
if [ -e "$OUT" ]; then
  echo "$OUT already exists. Rename or move it first, so it is not overwritten."
  exit 1
fi

PARTS=$(mktemp -d)
trap 'rm -rf "$PARTS"' EXIT
COUNT=$(( TOTAL / CHUNK ))
i=0
off=0
echo "Backing up $TOTAL bytes in $COUNT pieces to $OUT"
while [ $off -lt $TOTAL ]; do
  part=$(printf '%s/part_%04d.bin' "$PARTS" $i)
  tries=0
  while :; do
    rm -f "$part"
    if "$PY" "$ESPTOOL" --chip esp32 --port "$PORT" --baud "$BAUD" \
         read_flash $off $CHUNK "$part" >"$PARTS/log.txt" 2>&1 \
       && [ -f "$part" ] && [ "$(stat -f%z "$part")" -eq $CHUNK ]; then
      break
    fi
    tries=$((tries + 1))
    if [ $tries -ge $MAX_TRIES ]; then
      echo "FAILED: piece $((i + 1))/$COUNT could not be read after $MAX_TRIES tries."
      tail -3 "$PARTS/log.txt"
      exit 1
    fi
    echo "  piece $((i + 1))/$COUNT: read error, retrying ($tries/$MAX_TRIES)"
    sleep 1
  done
  i=$((i + 1))
  off=$((off + CHUNK))
  echo "piece $i/$COUNT OK ($(( i * 100 / COUNT ))%)"
done

cat "$PARTS"/part_*.bin > "$OUT"
size=$(stat -f%z "$OUT")
if [ "$size" -ne $TOTAL ]; then
  echo "FAILED: backup size is $size, expected $TOTAL."
  exit 1
fi
echo
echo "BACKUP OK: $OUT"
echo "Size: $size bytes"
shasum -a 256 "$OUT"
