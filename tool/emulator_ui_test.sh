#!/usr/bin/env bash
# Прогон интерфейсного теста форка на уже поднятом эмуляторе (workflow emulator-test.yml).
# Пока идёт тест, каждые 2 секунды снимает экран в shots/ — по ним видны состояния интерфейса.
set -u
cd "$(dirname "$0")/.."
mkdir -p shots

# Сначала ставим APK и выдаём право на уведомления, чтобы системный диалог не закрывал экран.
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell pm grant com.pjpv.zremote android.permission.POST_NOTIFICATIONS || true
adb logcat -c
# Не показывать системные диалоги «isn't responding» поверх приложения.
adb shell settings put global hide_error_dialogs 1 || true

BUILD=$(git rev-parse --short HEAD)
flutter drive --no-pub \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/ui_smoke_test.dart \
  --dart-define=ZR_BUILD="$BUILD" \
  -d emulator-5554 > drive.log 2>&1 &
DRIVE=$!
DRIVE_RC=0
i=0
while kill -0 "$DRIVE" 2>/dev/null && [ "$i" -lt 240 ]; do
  i=$((i + 1))
  if adb shell pidof com.pjpv.zremote > /dev/null 2>&1; then
    adb exec-out screencap -p > "shots/shot_$(printf '%03d' "$i").png" 2>/dev/null || true
  fi
  sleep 2
done

if kill -0 "$DRIVE" 2>/dev/null; then
  kill "$DRIVE" 2>/dev/null
  DRIVE_RC=124
else
  wait "$DRIVE" && DRIVE_RC=0 || DRIVE_RC=$?
fi

adb logcat -d > logcat.txt 2>/dev/null || true
echo '--- drive.log ---'
cat drive.log 2>/dev/null || true
echo "drive rc=$DRIVE_RC"
exit "$DRIVE_RC"
