"""Walks through the Android app on the cloud phone with real taps, filmed. Every tap must do its job; a miss is written down and the walk goes on."""
import re, subprocess, time, os, sys, html
OUT='film'; os.makedirs(OUT,exist_ok=True)
log=open(f'{OUT}/checks.txt','w')
def say(*a): s=' '.join(map(str,a)); print(s,flush=True); log.write(s+'\n'); log.flush()
def adb(*a,**k): return subprocess.run(['adb',*a],capture_output=True,text=True,timeout=k.get('t',60)).stdout
def sh(c,**k): return adb('shell',c,**k)
def nodes():
    for _ in range(3):
        sh('uiautomator dump /sdcard/ui.xml'); x=sh('cat /sdcard/ui.xml')
        if '<hierarchy' in x: break
        time.sleep(.5)
    r=[]
    for m in re.finditer(r'<node [^>]*>',x):
        g=lambda k:html.unescape((re.search(k+r'="([^"]*)"',m[0]) or [0,''])[1])
        b=list(map(int,re.findall(r'\d+',g('bounds'))))
        if len(b)==4 and b[2]>b[0] and b[3]>b[1]: r.append((g('text'),g('content-desc'),b,g('class')))
    return r
def find(t,ns=None,exact=False):
    hit=None
    for n in (ns or nodes()):
        for s in n[:2]:
            if (s==t) if exact else (t.lower() in s.lower()) and s: hit=n   # the last one is the one on top
    return hit
def wait(t,secs=8,exact=False,gone=False):
    end=time.time()+secs
    while True:
        h=find(t,exact=exact)
        if bool(h)!=gone: return h or True
        if time.time()>end: return None
fails=[]
def check(ok,what): say('CHECK','ok' if ok else 'FAIL',what); (ok or fails.append(what)); return ok
def at(b): return (b[0]+b[2])//2,(b[1]+b[3])//2
def press(x,y,ms=90): sh(f'input swipe {x} {y} {x} {y} {ms}',t=60)
def tap(t,what,expect=None,gone=None,exact=True,expect_exact=True,pause=.9,ms=90):
    say('MARK',round(time.time(),2),what)
    h=wait(t,8,exact)
    if not h: return check(False,what+': not on screen')
    press(*at(h[2]),ms); ok=True
    if expect: ok=bool(wait(expect,7,expect_exact))
    if gone: ok=ok and bool(wait(gone,7,True,gone=True))
    check(ok,what); time.sleep(pause); return ok
rec=None
def film(name):
    global rec
    sh('rm -f /sdcard/f.mp4'); rec=(subprocess.Popen(['adb','shell','screenrecord --bit-rate 10000000 --time-limit 178 /sdcard/f.mp4']),name); time.sleep(1.2); say('FILM',name,round(time.time(),2))
def cut():
    global rec
    sh('pkill -INT screenrecord'); rec[0].wait(timeout=20); time.sleep(1.5); adb('pull','/sdcard/f.mp4',f'{OUT}/{rec[1]}.mp4',t=120); rec=None
def play(): subprocess.Popen(['paplay','-d','voice','clip.wav'])

time.sleep(20)
for _ in range(3):
    if not find('Wait',exact=True): break
    press(*at(find('Wait',exact=True)[2])); time.sleep(4)
for k in ('window_animation_scale','transition_animation_scale','animator_duration_scale'): sh(f'settings put global {k} 1')
sh('settings put secure show_ime_with_hard_keyboard 1')
sh('settings put global sysui_demo_allowed 1')
for c in ('enter','clock -e hhmm 0941','battery -e level 100 -e plugged false','network -e wifi show -e level 4','notifications -e visible false'): sh('am broadcast -a com.android.systemui.demo -e command '+c)
print(adb('install','-r','app.apk',t=300)); sh('pm grant com.xchilp.app android.permission.RECORD_AUDIO')
sh('logcat -c'); sh("am start -a android.intent.action.VIEW -d 'xchilp://demo/home' com.xchilp.app"); time.sleep(22)
check(wait('Settings',40,True),'Home is up')
W,H=map(int,re.findall(r'\d+',sh('wm size'))[-2:])

# 1. The walk
film('walk1'); time.sleep(1)
# Recent notes: swipe the pages sideways, open one, come back
h=find('Dinner for six,'); y=at(h[2])[1]
say('MARK',round(time.time(),2),'Swipe the pages'); sh(f'input swipe {W*85//100} {y} {W*15//100} {y} 420'); time.sleep(1); sh(f'input swipe {W*85//100} {y} {W*15//100} {y} 420'); time.sleep(1)
h=[n for n in nodes() if n[1].startswith('Sunday, ')]; check(h and h[-1][2][0]>=0 and h[-1][2][2]<=W,'The pages swipe sideways')
tap('Sunday,','Open a page',exact=False,expect='Back'); tap('Back','Back from the page',expect='Settings')
say('MARK',round(time.time(),2),'Swipe back to the start'); sh(f'input swipe {W*15//100} {y} {W*90//100} {y} 200'); time.sleep(1.2)
tap('New note','New note turns into the mic, with the pen above',expect='Type a new note',pause=1.2)
check(find('Say a new note',exact=True),'The blue button became the mic')
say('MARK',round(time.time(),2),'Tap outside'); press(W*2//5,H*3//10); check(wait('New note',5,True),'A tap outside puts it back'); time.sleep(.6)
tap('Edit','A top button answers straight after closing',expect='Done'); tap('Done','Done on Home',expect='Edit')
tap('New note','New note again',expect='Type a new note')
tap('Type a new note','Pen opens a new note with a field',expect='Type an item')
check('mInputShown=true' in sh('dumpsys input_method | grep mInputShown') or wait('Hide the keyboard',2,True),'The keyboard is up')
for w in ('Bread','Oranges'):
    say('MARK',round(time.time(),2),'Type '+w)
    for ch in w: sh(f"input text '{ch}'")
    time.sleep(.3); press(W*925//1000,H*907//1000); check(wait(w,6,True),w+' landed in the list'); time.sleep(.4)
tap('Hide the keyboard','Hide the keyboard',expect='Keep talking')
tap('Bread','Tick Bread',expect='1 done',expect_exact=False)
tap('Back','Back from the note',expect='Settings'); h=find('New list,'); check(h and h[2][0]<W*12//100,'The new note is the first page'); time.sleep(1)
cut()
film('walk2')
sh(f'input swipe {W//2} {H*7//10} {W//2} {H*3//10} 600'); time.sleep(1)
ns=[n for n in nodes() if n[1]=='See all']; say('MARK',round(time.time(),2),'See all folders'); press(*at(ns[-1][2])); check(wait('8 stacks',7) or wait('New stack',3,True),'See all folders'); time.sleep(1)
tap('Edit','Edit on All folders',expect='Done')
tap('Poems,','Select the Poems folder',exact=False,expect='1 stack selected'); tap('Poems,','Let it go again',exact=False,gone='1 stack selected')
tap('Done','Done on All folders',expect='Edit')
tap('Lists,','Open the Lists folder',exact=False,expect='last changed',expect_exact=False,pause=1.4)
tap('List view','Switch to list'); tap('Box view','Switch to boxes')
tap('Back','Back from the folder',gone='List view')
tap('New stack','New stack sheet',expect='Create',pause=3)
for ch in 'Garden': sh(f"input text '{ch}'")
time.sleep(.8); tap('Create','Create the folder',gone='Create',pause=1.4); check(find('Garden, 0'),'The Garden folder is there')
tap('Back','Back from All folders',expect='Settings')
sh(f'input swipe {W//2} {H*3//10} {W//2} {H*7//10} 500'); time.sleep(.8)
cut()
film('walk3'); time.sleep(.6)
tap('Dinner for six,','A note grows out of its page',exact=False,expect='Note menu',pause=1.4)
say('MARK',round(time.time(),2),'Pull the note down'); sh(f'input swipe {W//2} {H*30//100} {W*54//100} {H*72//100} 520'); check(wait('Settings',6,True),'Pulling it down closes it'); time.sleep(1.2)
say('MARK',round(time.time(),2),'Swipe right for Settings'); sh(f'input swipe {W*22//100} {H*62//100} {W*92//100} {H*62//100} 420'); check(wait('Close settings',6,True),'A swipe to the right brings Settings'); time.sleep(1)
tap('Text size,','Text size opens',exact=False,expect='Back to settings',pause=1)
h=find('Text size',[n for n in nodes() if n[1]=='Text size']); check(h,'The slider is there')
if h:
    b=h[2]; y=at(b)[1]; a=b[0]+(b[2]-b[0])*30//100
    say('MARK',round(time.time(),2),'Slide it'); sh(f'input swipe {a} {y} {b[2]-60} {y} 900'); check(wait('Largest',4,True),'Sliding makes the note larger'); time.sleep(.8)
    sh(f'input swipe {b[2]-60} {y} {a} {y} 700'); check(wait('Default',4,True),'And back again'); time.sleep(.6)
tap('Back to settings','Back to the list',expect='Close settings')
tap('Haptics,','Haptics opens',exact=False,expect='When you tick an item',pause=1); tap('When you tick an item','A switch',pause=1)
sh('input keyevent 4'); check(wait('Close settings',5,True),'The phone\'s Back goes to the list'); time.sleep(.6)
for r,e in (('Talk button,','Hold only'),('What you can say','Take it back'),('Privacy','Your voice. ')):
    tap(r,r+' opens',exact=False,expect=e,expect_exact=False,pause=1.1); tap('Back to settings','Back from '+r,expect='Close settings',pause=.5)
say('MARK',round(time.time(),2),'Scroll to the end'); sh(f'input swipe {W//2} {H*8//10} {W//2} {H*2//10} 500'); check(wait('2026 Xchilp',4),'The end of Settings'); time.sleep(1)
sh('input keyevent 4'); check(wait('Search anything',5,True),'The phone\'s Back closes Settings'); time.sleep(1)
tap('Search anything','Search listens',expect='Type instead',pause=1.6)
tap('Type instead','Type instead',pause=1.6)
for ch in 'charger': sh(f"input text '{ch}'")
check(wait(' notes',6),'Notes with charger in them'); time.sleep(1); sh('input keyevent 4'); time.sleep(1)
tap('Back','Back from Search',expect='Settings')
cut()

# 2. Talking. First see whether the cloud phone's own microphone hears the clip.
def heard(secs): 
    end=time.time()+secs
    while time.time()<end:
        if find('milk',[n for n in nodes() if 'milk' in (n[0]+n[1]).lower()] or [('','',[0,0,1,1],'')]): return True
    return False
KIND='microphone'
tap('New note','Mic test: open',expect='Say a new note'); tap('Say a new note','Mic test: listen',expect='Stop',pause=0); play()
if not heard(18):
    KIND='clip'; say('NOTE the cloud phone microphone heard nothing; the clip goes in where the mic would, in a film-only build')
    sh('mkdir -p /sdcard/Android/data/com.xchilp.app/files'); print(adb('push','clip.wav','/sdcard/Android/data/com.xchilp.app/files/clip.wav')); print(sh('ls -la /sdcard/Android/data/com.xchilp.app/files'))
h=find('Close New note',exact=True)
if h: press(W*2//5,H//4)
wait('New note',6,True)
sh("am start -a android.intent.action.VIEW -d 'xchilp://demo/home' com.xchilp.app"); time.sleep(3)
say('NOTE speech source:',KIND,'; recogniser: the app\'s own cloud transcription')
voice=play if KIND=='microphone' else (lambda:None)
film('speech'); time.sleep(1)
tap('New note','New note turns into the mic',expect='Say a new note',pause=.6)
tap('Say a new note','The mic listens',expect='Stop',pause=0); voice()
for w in ('milk','eggs','beans'): check(wait(w,20),w+' shows on the white while talking')
time.sleep(1); tap('Stop','Tap to stop settles into a note',expect='Back')
check(wait('Oat milk',6,True),'Oat milk is a line in the new note'); check(find('Eggs',exact=True),'Eggs is a line in the new note')
say('NOTE on screen:',' | '.join(n[0] for n in nodes() if n[0]))
time.sleep(1); tap('Back','Back from the spoken note',expect='Settings'); h=find('New list,'); check(h and h[2][0]<W*12//100,'The spoken note is the first page'); time.sleep(1)
say('MARK',round(time.time(),2),'Hold to talk'); h=find('New note',exact=True); voice(); press(*at(h[2]),7500)
check(wait('Back',12,True),'Letting go settles into a note'); check(wait('Oat milk',6,True),'The held words are in the note'); time.sleep(1.2)
tap('Back','Back again',expect='Settings')
tap('New note','New note, third time',expect='Say a new note'); tap('Say a new note','Listening again',expect='Stop')
say('MARK',round(time.time(),2),'Cancel'); press(W*2//5,H//4); check(wait('New note',5,True),'A tap outside cancels listening'); check(not find('Back',exact=True),'Cancelling makes no note')
tap('Settings','Settings answers after cancelling',expect='Close settings'); sh('input keyevent 4'); time.sleep(1)
cut()
c=[l for l in adb('logcat','-d',t=60).splitlines() if re.search(r'FATAL EXCEPTION|E AndroidRuntime|ReactNativeJS.*rror|SIGSEGV',l)]
open(f'{OUT}/crashes.txt','w').write('\n'.join(c[-60:])); say('NOTE crash lines',len(c)); print('\n'.join(c[:30]))
check(sh('pidof com.xchilp.app').strip(),'The app is still running')
say('FAILED:',fails)
