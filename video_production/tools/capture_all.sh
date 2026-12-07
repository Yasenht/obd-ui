#!/bin/bash
# يلتقط كل فصول رحلة المستخدم من التطبيق الحقيقي (flutter test) — من جذر المستودع.
cd "$(dirname "$0")/../.."
for ch in ${@:-ch01 ch02 ch03 ch04 ch05 ch06 ch07 ch08 ch09}; do
  echo "=== $ch ==="
  flutter test video_production/capture/journey_test.dart --plain-name "$ch" --timeout 900s 2>&1 \
    | grep -E "STEP FAILED|fakeAwait|tapOn|All tests|Some tests|unstyled" | head -20
done
