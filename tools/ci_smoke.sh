#!/usr/bin/env bash
# Installs a TeoriX APK on the running emulator, launches it and fails if the
# app process dies or logs a FATAL EXCEPTION within the first 30 seconds.
set -u
APK="$1"
PKG=com.senshilabs.teorix
adb wait-for-device
adb install -r "$APK" > smoke.log 2>&1 || { cat smoke.log; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >> smoke.log 2>&1
sleep 12
adb exec-out screencap -p > smoke_12s.png || true
sleep 18
adb exec-out screencap -p > smoke_30s.png || true
PID=$(adb shell pidof "$PKG" | tr -d '\r')
adb logcat -d -v time > logcat_full.txt
{
  echo "pid=$PID"
  echo "----- crashes -----"
  grep -A40 "FATAL EXCEPTION" logcat_full.txt || echo "(none)"
  echo "----- flutter -----"
  grep -E " flutter|E/flutter" logcat_full.txt | tail -60 || true
} >> smoke.log
cat smoke.log
if [ -z "$PID" ] || grep -q "FATAL EXCEPTION" logcat_full.txt; then
  echo "SMOKE FAILED: app not running or crashed"
  exit 1
fi
echo "SMOKE OK: app alive after 30s"
python3 tools/ci_walk.py >> smoke.log 2>&1
WALK=$?
adb logcat -d -v time > logcat_full.txt
{ echo "----- after walk -----"; grep -A40 "FATAL EXCEPTION" logcat_full.txt || echo "(no crash)"; grep -E " flutter|E/flutter|MissingPlugin|gson" logcat_full.txt | tail -40; } >> smoke.log
tail -90 smoke.log
exit $WALK
