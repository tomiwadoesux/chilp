#!/usr/bin/env bash
# Runs inside the Android emulator job: install the APK, drive the app, screenshot each step.
set -x
mkdir -p shots
shot() { adb exec-out screencap -p > "shots/$1.png"; }
tap_text() { # tap the centre of the first node whose text contains $1
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
  python3 - "$1" <<'PY'
import re,sys,subprocess
x=open('/tmp/ui.xml',encoding='utf8',errors='ignore').read()
m=re.search(r'text="[^"]*%s[^"]*"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"'%re.escape(sys.argv[1]),x,re.I)
if not m: print("no node:",sys.argv[1]); sys.exit(1)
a,b,c,d=map(int,m.groups()); x,y=str((a+c)//2),str((b+d)//2); subprocess.run(['adb','shell','input','swipe',x,y,x,y,'150']); print("tapped",sys.argv[1])
PY
}
texts() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml | grep -o 'text="[^"]\+"' | sort -u | tr '\n' ' '; echo; }

dismiss() { for k in 1 2 3; do tap_text "Wait" >/dev/null 2>&1 || break; sleep 5; done; }
# let the cloud phone settle; its own launcher sometimes hangs right after boot
sleep 45; dismiss
adb install -r app.apk || exit 1
adb shell pm grant com.sgops.chilp android.permission.RECORD_AUDIO || true
adb logcat -c
adb shell monkey -p com.sgops.chilp -c android.intent.category.LAUNCHER 1
sleep 25; dismiss; sleep 3; shot 1-launch; texts | tee shots/1-texts.txt

tap_text "Download on" && sleep 5 && shot 2-downloading
# wait for the two model downloads (about 1.1 GB) and the load, up to 14 minutes
for i in $(seq 1 28); do
  sleep 30
  dismiss; t=$(texts); echo "$i: $t"
  echo "$t" | grep -qi "hold to talk" && break
  echo "$t" | grep -qi "failed" && break
done
shot 3-after-setup; texts | tee shots/3-texts.txt

# a confused person: tap everything, rotate, background and return
tap_text "hold to talk"; sleep 2; shot 4-tap-talk
adb shell input keyevent KEYCODE_HOME; sleep 3; adb shell monkey -p com.sgops.chilp -c android.intent.category.LAUNCHER 1; sleep 8; shot 5-back-from-background
adb shell monkey -p com.sgops.chilp --pct-touch 70 --pct-motion 30 --pct-syskeys 0 --throttle 150 -v 300 > shots/monkey.txt 2>&1; sleep 3; shot 6-after-300-random-taps

adb shell dumpsys meminfo com.sgops.chilp | grep -E "TOTAL PSS|TOTAL:" | head -2 | tee shots/memory.txt
adb logcat -d | grep -E "FATAL EXCEPTION| E AndroidRuntime|ReactNativeJS.*(Error|error)|SIGSEGV|SIGABRT|Process com.sgops.chilp .*died" | tail -40 > shots/crashes.txt
echo "crash lines: $(wc -l < shots/crashes.txt)"; head -20 shots/crashes.txt
adb shell pidof com.sgops.chilp && echo alive > shots/alive.txt || echo "NOT RUNNING" > shots/alive.txt
cat shots/alive.txt
exit 0
