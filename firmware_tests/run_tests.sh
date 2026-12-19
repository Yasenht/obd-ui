#!/bin/sh
# Builds and runs the host tests for the 5.2.0 protocol detection code.
# Requires a C++17 compiler (clang++ or g++). No hardware needed.
#  1. obd_tests:    FreematicsPlus helpers + COBD::init/detectProtocol
#  2. engine_tests: the telelogger detection engine and BLE commands,
#                   extracted unchanged from telelogger.ino (blocks marked
#                   "host-test-extract")
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
LIB="$HERE/../Freematics-master/libraries/FreematicsPlus"
INO="$HERE/../Freematics-master/firmware_v5/telelogger/telelogger.ino"
OUT="${TMPDIR:-/tmp}/obd_host_tests"
GEN="$OUT.gen"
CXX="${CXX:-c++}"
FLAGS="-std=c++17 -Wall -Wextra -Wno-unused-parameter -Wno-unused-function -Wno-deprecated-declarations -Wno-sign-compare"
mkdir -p "$GEN"

awk '/host-test-extract: engine begin/{f=1;next} /host-test-extract: engine end/{f=0} f' "$INO" > "$GEN/det_engine.inc"
awk '/host-test-extract: commands begin/{f=1;next} /host-test-extract: commands end/{f=0} f' "$INO" > "$GEN/det_commands.inc"
awk '/host-test-extract: monitor begin/{f=1;next} /host-test-extract: monitor end/{f=0} f' "$INO" > "$GEN/monitor.inc"
awk '/host-test-extract: activity begin/{f=1;next} /host-test-extract: activity end/{f=0} f' "$INO" > "$GEN/activity.inc"
[ -s "$GEN/det_engine.inc" ] && [ -s "$GEN/det_commands.inc" ] && [ -s "$GEN/monitor.inc" ] && [ -s "$GEN/activity.inc" ] || { echo "extraction from telelogger.ino failed"; exit 1; }

"$CXX" $FLAGS -I "$HERE/stubs" -I "$LIB" -I "$HERE" \
  "$HERE/obd_tests.cpp" "$LIB/FreematicsOBD.cpp" -o "$OUT"
"$CXX" $FLAGS -Wno-format -Wno-missing-field-initializers -I "$HERE/stubs" -I "$LIB" -I "$HERE" -I "$GEN" \
  "$HERE/engine_tests.cpp" "$LIB/FreematicsOBD.cpp" -o "$OUT.engine"

status=0
echo "== FreematicsPlus OBD library =="
"$OUT" || status=1
echo
echo "== telelogger detection engine =="
"$OUT.engine" || status=1
exit $status
