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
m=re.search(r'(?:text|content-desc)="[^"]*%s[^"]*"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"'%re.escape(sys.argv[1]),x,re.I)
if not m: print("no node:",sys.argv[1]); sys.exit(1)
a,b,c,d=map(int,m.groups()); x,y=str((a+c)//2),str((b+d)//2); subprocess.run(['adb','shell','input','swipe',x,y,x,y,'150']); print("tapped",sys.argv[1])
PY
}
texts() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml | grep -o 'text="[^"]\+"' | sort -u | tr '\n' ' '; echo; }

dismiss() { for k in 1 2 3; do tap_text "Wait" >/dev/null 2>&1 || break; sleep 5; done; }
# let the cloud phone settle; its own launcher sometimes hangs right after boot
sleep 45; dismiss
adb install -r app.apk || exit 1
adb shell pm grant com.xchilp.app android.permission.RECORD_AUDIO || true
adb logcat -c
adb shell monkey -p com.xchilp.app -c android.intent.category.LAUNCHER 1
sleep 25; dismiss; sleep 3; shot 1-launch; texts | tee shots/1-texts.txt

# first run: two welcome pages, the cloud choice, then the microphone page
tap_text "Continue"; sleep 3; shot 2-welcome-2
tap_text "Continue"; sleep 3; shot 3-choose; texts | tee shots/3-texts.txt
tap_text "Start with the cloud"; sleep 3; shot 4-microphone
tap_text "Allow microphone"; sleep 5; dismiss
shot 5-home; texts | tee shots/5-texts.txt

# around the app: new folder sheet, settings sheet, search, then a note
tap_text "Search anything"; sleep 3; shot 6-search; adb shell input keyevent KEYCODE_BACK; sleep 1; adb shell input keyevent KEYCODE_BACK; sleep 2
tap_text "Inbox"; sleep 3; shot 7-folder; texts | tee shots/7-texts.txt
# add a list in this folder so the folder shows a note card, then come back out
tap_text "New list in this folder"; sleep 3; shot 7b-folder-with-note; texts | tee shots/7b-texts.txt
adb shell input keyevent KEYCODE_BACK; sleep 2; shot 8-home-again

# every designed screen, with the sample notes, one screenshot each
open() { adb shell am start -W -a android.intent.action.VIEW -d "xchilp://demo/$1" com.xchilp.app >/dev/null 2>&1; sleep 5; dismiss; shot "$2"; }
open home d1-home; texts | tee shots/d1-texts.txt
open folders d2-all-folders; texts | tee shots/d2-texts.txt
adb shell input swipe 540 1700 540 700 400; sleep 2; shot d2b-all-folders-scrolled
open folder d3-folder-boxes; texts | tee shots/d3-texts.txt
open folderList d4-folder-list
open recent d5-recent-boxes
open recentList d6-recent-list
open edit d7-home-edit
open newFolder d8-new-folder; texts | tee shots/d8-texts.txt
adb shell input keyevent KEYCODE_BACK; sleep 2
open foldersEdit d10-all-folders-edit; texts | tee shots/d10-texts.txt
tap_text "Delete"; sleep 2; shot d10b-delete-asks; tap_text "Cancel"; sleep 1
open noteText d11-note-text; texts | tee shots/d11-texts.txt
open notePoem d12-note-poem
open home d9-home-after
# a folder made during the run keeps the band position it was given: make it, quit, look again
open makeFolder e1-made-folder; texts | tee shots/e1-texts.txt
adb shell am force-stop com.xchilp.app; sleep 2
open folders e2-made-folder-after-relaunch

# a confused person: background and return, then 300 random taps
adb shell input keyevent KEYCODE_HOME; sleep 3; adb shell monkey -p com.xchilp.app -c android.intent.category.LAUNCHER 1; sleep 8; shot 9-back-from-background
adb shell monkey -p com.xchilp.app --pct-touch 70 --pct-motion 30 --pct-syskeys 0 --throttle 150 -v 300 > shots/monkey.txt 2>&1; sleep 3; shot 10-after-300-random-taps

adb shell dumpsys meminfo com.xchilp.app | grep -E "TOTAL PSS|TOTAL:" | head -2 | tee shots/memory.txt
adb logcat -d | grep -E "FATAL EXCEPTION| E AndroidRuntime|ReactNativeJS.*(Error|error)|SIGSEGV|SIGABRT|Process com.xchilp.app .*died" | tail -40 > shots/crashes.txt
echo "crash lines: $(wc -l < shots/crashes.txt)"; head -20 shots/crashes.txt
adb shell pidof com.xchilp.app && echo alive > shots/alive.txt || echo "NOT RUNNING" > shots/alive.txt
cat shots/alive.txt
exit 0
