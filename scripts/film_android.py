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
def named(what):
    """Waits until a new note has been given its own title. The title is the first thing under the top buttons."""
    end=time.time()+16
    while True:
        t=[n for n in nodes() if n[2][1]>H*7//100 and (n[0] or n[1]) and n[2][0]<W*12//100 and n[2][3]<H*24//100]
        t=(t[0][0] or t[0][1]) if t else ''
        if (t and t not in ('New list','New note')) or time.time()>end: break
        time.sleep(.6)
    say(f'NOTE {what} is called "{t}"'); check(t and t not in ('New list','New note') and len(t)<=40 and len(t.split())<=6,what+': a short title of its own'); return t or 'New list'
def demo(s,secs=2.5): sh(f"am start -a android.intent.action.VIEW -d 'xchilp://demo/{s}' com.xchilp.app"); time.sleep(secs)
def clip(n):
    """Puts a recorded voice into the app's own files, as the app itself would have saved it."""
    d='/data/data/com.xchilp.app/files'; adb('push',f'clip-{n}.wav' if n else 'clip.wav','/data/local/tmp/clip.wav')
    sh(f'mkdir -p {d}; cp /data/local/tmp/clip.wav {d}/clip.wav; chown $(stat -c %u:%g /data/data/com.xchilp.app) {d}/clip.wav; restorecon {d}/clip.wav; chmod 600 {d}/clip.wav')
    if not n: say('NOTE the voice:',sh(f'ls -laZ {d}/clip.wav').strip() or 'NOT THERE')
rec=None
def film(name):
    global rec
    if 'device' not in subprocess.run(['adb','get-state'],capture_output=True,text=True).stdout: say('FAILED: the cloud phone itself stopped'); sys.exit(3)
    sh('rm -f /sdcard/f.mp4'); rec=(subprocess.Popen(['adb','shell','screenrecord --bit-rate 10000000 --time-limit 178 /sdcard/f.mp4']),name); time.sleep(1.2); say('FILM',name,round(time.time(),2))
def cut():
    global rec
    sh('pkill -INT screenrecord'); rec[0].wait(timeout=20); time.sleep(1.5); adb('pull','/sdcard/f.mp4',f'{OUT}/{rec[1]}.mp4',t=120); rec=None
def play(): subprocess.Popen(['paplay','-d','voice','clip.wav'])

# "python3 film_android.py 4" films only that part.
if len(sys.argv)>1 and sys.argv[1] and __name__=='__main__':
    parts=re.split(r'(?m)^(?=# \d\. )',open(__file__).read()); head=parts[0].replace("if len(sys.argv)>1 and sys.argv[1] and __name__","if False and __name__")
    tail="\nc=[l for l in adb("+parts[-1].split("\nc=[l for l in adb(")[1]
    exec(compile(head+"\nKIND='clip'\n"+''.join(x.split("\nc=[l for l in adb(")[0]+'\n' for x in parts[1:] if x[2] in sys.argv[1])+tail,__file__,'exec')); sys.exit(0)

time.sleep(20)
print(adb('root')); time.sleep(6); subprocess.run(['adb','wait-for-device'],timeout=60)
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
say('MARK',round(time.time(),2),'Swipe the pages'); 
for _ in range(5):
    sh(f'input swipe {W*85//100} {y} {W*15//100} {y} 420'); time.sleep(1.2)
    h=[n for n in nodes() if n[1].startswith('Sunday, ')]
    if h and h[-1][2][2]<=W: break
h=[n for n in nodes() if n[1].startswith('Sunday, ')]; check(h and h[-1][2][0]>=0 and h[-1][2][2]<=W,'The pages swipe sideways')
tap('Sunday,','Open a page',exact=False,expect='Back'); tap('Back','Back from the page',expect='Settings')
say('MARK',round(time.time(),2),'Swipe back to the start'); sh(f'input swipe {W*15//100} {y} {W*90//100} {y} 420'); time.sleep(1.2)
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
T=named('Two typed items')
tap(T,'A tap on the title',pause=.6)
if check(wait('Hide the keyboard',1,True) or 'mInputShown=true' in sh('dumpsys input_method | grep mInputShown'),'The title can be changed'):
    sh('input keyevent 123'); [sh('input keyevent 67') for _ in T]; sh("input text 'Weekend%sshop'"); time.sleep(.4); sh('input keyevent 66'); T='Weekend shop'; check(wait(T,5,True),'The new title stays'); time.sleep(.8)
tap('Back','Back from the note',expect='Settings'); h=find(T+','); check(h and h[2][0]<W*12//100,'The new note is the first page'); time.sleep(1)
cut()
film('walk2')
sh(f'input swipe {W//2} {H*7//10} {W//2} {H*3//10} 600'); time.sleep(1)
ns=[n for n in nodes() if n[1]=='See all']; say('MARK',round(time.time(),2),'See all folders'); press(*at(ns[-1][2])); check(wait('8 stacks',7) or wait('New stack',3,True),'See all folders'); time.sleep(1)
tap('Edit','Edit on All folders',expect='Done')
tap('Poems,','Select the Poems folder',exact=False,expect='1 stack selected'); tap('Poems,','Let it go again',exact=False,gone='1 stack selected')
tap('Done','Done on All folders',expect='Edit')
tap('Lists,','Open the Lists folder',exact=False,expect='last changed',expect_exact=False,pause=1.4)
tap('Tap for','The view button goes to the other view',exact=False); tap('Tap for','And back again',exact=False)
tap('Back','Back from the folder',gone='Tap for')
tap('New stack','New stack sheet',expect='Create',pause=3)
for ch in 'Garden': sh(f"input text '{ch}'")
time.sleep(.8); tap('Create','Create the folder',gone='Create',pause=1.4); check(find('Garden, 0'),'The Garden folder is there')
tap('Back','Back from All folders',expect='Settings')
sh(f'input swipe {W//2} {H*3//10} {W//2} {H*7//10} 500'); time.sleep(.8)
cut()
film('walk3'); time.sleep(.6)
tap('Dinner for six,','A note grows out of its page',exact=False,expect='Note menu',pause=1.4)
say('MARK',round(time.time(),2),'Pull the note down'); sh(f'input swipe {W//2} {H*30//100} {W*54//100} {H*72//100} 520'); check(wait('Settings',6,True),'Pulling it down closes it'); time.sleep(1.2)
say('MARK',round(time.time(),2),'Swipe right for Settings'); sh(f'input swipe {W*22//100} {H*62//100} {W*92//100} {H*62//100} 420'); 
check(wait('Close settings',16,True),'A swipe to the right brings Settings'); time.sleep(1)
tap('Text size,','Text size opens',exact=False,expect='Back to settings',pause=1)
z=[n for n in nodes() if n[1].startswith('Text size')]; say('NOTE sliders',z); h=max(z,key=lambda n:n[2][1]) if z else None; check(h,'The slider is there')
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

# 2. Talking.
# The cloud phone has no sound card that works, so a recorded voice goes in where the microphone would, in this film-only build.
KIND='clip'; clip('')
sh("am start -a android.intent.action.VIEW -d 'xchilp://demo/home' com.xchilp.app"); time.sleep(3)
say('NOTE speech source:',KIND,'; recogniser: the app\'s own cloud transcription')
voice=play if KIND=='microphone' else (lambda:None)
film('speech'); time.sleep(1)
tap('New note','New note turns into the mic',expect='Say a new note',pause=.6)
tap('Say a new note','The mic listens',expect='Stop',pause=0); voice()
for w in ('Oat milk','coffee beans'): check(wait(w,25),w+' shows on the white while talking')
time.sleep(1); tap('Stop','Tap to stop settles into a note',expect='Back')
check(wait('Oat milk',6,True),'Oat milk is a line in the new note'); check(find('Eggs',exact=True),'Eggs is a line in the new note')
say('NOTE on screen:',' | '.join(n[0] for n in nodes() if n[0]))
T=named('The spoken list')
time.sleep(1); tap('Back','Back from the spoken note',expect='Settings'); h=find(T+','); check(h and h[2][0]<W*12//100,'The spoken note is the first page'); time.sleep(1)
say('MARK',round(time.time(),2),'Hold to talk'); h=find('New note',exact=True); voice(); press(*at(h[2]),11000)
check(wait('Back',12,True),'Letting go settles into a note'); check(wait('Oat milk',6,True),'The held words are in the note'); time.sleep(1.2)
tap('Back','Back again',expect='Settings')
tap('New note','New note, third time',expect='Say a new note'); tap('Say a new note','Listening again',expect='Stop')
say('MARK',round(time.time(),2),'Cancel'); press(W*2//5,H//4); check(wait('New note',5,True),'A tap outside cancels listening'); check(not find('Back',exact=True),'Cancelling makes no note')
tap('Settings','Settings answers after cancelling'); check(wait('Close settings',14,True),'Settings is there'); sh('input keyevent 4'); time.sleep(1)
cut()
# 3. Every format, a table that goes on by voice, a note that is not on screen, and shelves. The words are really read by the cloud.
def talk(n,secs):
    clip(n); 
    if KIND=='microphone': subprocess.Popen(['paplay','-d','voice',f'clip-{n}.wav'])
    time.sleep(secs)
film('formats'); demo('formats'); check(wait('What stayed with me',8),'The formats are on the page'); time.sleep(1.6)
tap('Note menu','The note\'s menu',expect='What you can say'); tap('What you can say','What you can say',expect='Just say it',pause=1.8); sh('input keyevent 4'); time.sleep(1)
demo('formatLists'); check(wait('Two chairs from upstairs',8),'The lists are on the page'); time.sleep(1)
tap('Two chairs from upstairs','Tick a line',expect='Ticked Two chairs',expect_exact=False)
sh(f'input swipe {W//2} {H*7//10} {W//2} {H*4//10} 500'); time.sleep(.8); tap('Old set list','Open what is folded',exact=False,expect='Three',pause=1.2)
demo('table'); check(wait('peekaboo',8),'The table is on the page'); time.sleep(1); clip('table')
tap('Keep talking','Say another row',expect='Stop',pause=0); talk('table',8); tap('Stop','Stop',pause=.2)
check(wait('hey now',14) and wait('1:11',6),'The row is in the table, with its time'); time.sleep(2)
say('NOTE table:',' | '.join(n[0] for n in nodes() if n[0]))
demo('formatLists'); clip('head'); tap('Keep talking','Give it a heading',expect='Stop',pause=0); talk('head',4); tap('Stop','Stop',pause=.2)
check(wait('Food',14,True),'The new heading is there'); time.sleep(1); tap('Undo','Undo takes it back',pause=1.2)
cut()
film('shelves'); demo('table'); tap('Back','Back to Home',expect='Settings'); clip('ttg')
tap('New note','New note',expect='Say a new note'); tap('Say a new note','Say it for another note',expect='Stop',pause=0); talk('ttg',2); check(wait('Goes to',14),'It says which note it goes to'); time.sleep(3)
tap('Stop','Stop',expect='Note menu',pause=1); check(wait('hey now',8),'It went to that note'); time.sleep(1.5); say('NOTE table:',' | '.join(n[0] for n in nodes() if n[0]))
tap('Back','Back to Home again',expect='Settings')
up=lambda: (sh(f'input swipe {W//2} {H*75//100} {W//2} {H*25//100} 600'),time.sleep(1))
up(); up(); tap('New case','New case',expect='Make it',pause=1)
for ch in 'Church': sh(f"input text '{ch}'")
time.sleep(.6); tap('Make it','Make it',expect='Nothing on it yet',pause=1); tap('Choose stacks','Choose stacks',expect='In Church',pause=1)
tap('Journal','Put Journal on it',pause=.6); tap('Poems','Put Poems on it',pause=.8); sh('input keyevent 4'); check(wait('2 stacks',6),'Two stacks are in the case'); time.sleep(1.4)
tap('Back','Back from the case',expect='Settings'); check(wait('Church, 2 stacks',6),'The case is on Home'); time.sleep(1.2)
demo('shelves'); up(); up(); tap('Work, 2 stacks','Open a case',expect='Hungkee',expect_exact=False,pause=1.6); tap('Back','Back from it',expect='Settings')
cut()
# 4. The brain: what is said is understood from what is on screen, by the real cloud, and goes back in one step. The words are given, not heard.
def tell(t):
    d='/data/data/com.xchilp.app/files'; open('said.txt','w').write(t); adb('push','said.txt','/data/local/tmp/said.txt')
    sh(f'cp /data/local/tmp/said.txt {d}/said.txt; chown $(stat -c %u:%g /data/data/com.xchilp.app) {d}/said.txt; restorecon {d}/said.txt; chmod 600 {d}/said.txt'); clip('head')
def here(t,expect,what,gone=False):
    tell(t); tap('Keep talking',f'Say: {t}',expect='Stop',pause=3.6); tap('Stop','Stop',pause=0); check(wait(expect,18,gone=gone),what); time.sleep(1.2)
def there(t,expect,what,exact=False):
    tell(t); tap('New note','New note',expect='Say a new note',pause=.4); tap('Say a new note',f'Say: {t}',expect='Stop',pause=3.6)
    # A plain order is carried out while the mic is still on, and the white goes; then the pill is the way to stop.
    if find('Stop',exact=True): tap('Stop','Stop',pause=0)
    elif find('Stop listening',exact=True): tap('Stop listening','Stop, from the pill',pause=0)
    check(wait(expect,16,exact),what); time.sleep(1.6)
def top(): [(sh(f'input swipe {W//2} {H*30//100} {W//2} {H*85//100} 250'),time.sleep(.5)) for _ in range(4)]; time.sleep(.6)
film('brain'); demo('home'); top(); tap('Grocery list,','Open the list',exact=False,expect='Keep talking')
here('we are out of butter, and get two tins of tomatoes','Tomatoes','Two things are understood from ordinary talk'); check(wait('Butter',3,True),'Butter is on the list too')
say('NOTE list:',' | '.join(n[0] for n in nodes() if n[0]))
tap('Undo','Undo takes back both',pause=.6); check(wait('Butter',5,True,gone=True) and wait('Tomatoes',5,True,gone=True),'Both are gone again')
here('remove the last two','Removed','Counting is done right'); say('NOTE list:',' | '.join(n[0] for n in nodes() if n[0])); tap('Undo','Undo',pause=.8)
tap('Back','Back to Home',expect='Settings')
there('delete the packing list','Deleted Packing list','A note is deleted from Home'); tap('Undo','Undo on Home',pause=1)
there('what did I say about the deposit','Supplier wants','A question finds the note'); say('NOTE found:',' | '.join(n[0] for n in nodes() if n[0])[:200]); cut(); film('brain2'); demo('home'); top()
there('new stack called gym and put a list in it called week one with squats, rows and press ups','Week one','A stack and a list in it, in one go'); say('NOTE stack:',' | '.join(n[1] or n[0] for n in nodes() if n[1] or n[0])[:240]); demo('home')
there('delete the dealer call','?','It asks when it could mean several'); say('NOTE asked:',' | '.join(n[0] for n in nodes() if '?' in n[0])); time.sleep(1)
demo('noteText'); check(wait('Keep talking',10,True),'A written note is open')
here('the instructions said open the box and remove the battery first','remove the battery first','Words that only sound like an order are written down')
here('call this supplier deposit','Renamed to Supplier deposit','The note is given a name'); check(find('Supplier deposit',exact=True),'And carries it')
cut(); sh('rm -f /data/data/com.xchilp.app/files/said.txt')
# 5. Seven months of notes: every main page full, and the example notes taken away and put back from Settings.
def up5(): sh(f'input swipe {W//2} {H*75//100} {W//2} {H*30//100} 700'); time.sleep(1)
film('months'); demo('months',4); check(wait('TTG notes',8,True),'The pinned notes are there'); time.sleep(1.5)
for _ in range(4):
    h=find('Music, 4 stacks'); up5()
    if h and h[2][3]<H*80//100: break
check(find('Music, 4 stacks'),'The cases stand on Home'); time.sleep(1.5)
tap('Music, 4 stacks','Open Music',expect='Listening',expect_exact=False,pause=2); tap('Back','Back from Music',expect='Settings')
ns=[n for n in nodes() if n[1]=='See all']; press(*at(ns[-1][2])); check(wait('6 cases',7,True),'All cases'); time.sleep(1.8); tap('Back','Back from cases',expect='Settings')
[(sh(f'input swipe {W//2} {H*30//100} {W//2} {H*85//100} 250'),time.sleep(.5)) for _ in range(4)]; time.sleep(.6)
tap('Settings','Settings',expect='Example notes',expect_exact=False); tap('Example notes','Example notes',exact=False,expect='Show example notes',expect_exact=False)
tap('Show example notes','Turn them off',exact=False,pause=1.2); tap('Show example notes','Turn them on',exact=False,pause=1.2)
cut()
c=[l for l in adb('logcat','-d',t=60).splitlines() if re.search(r'FATAL EXCEPTION|E AndroidRuntime|ReactNativeJS.*rror|SIGSEGV',l)]
open(f'{OUT}/crashes.txt','w').write('\n'.join(c[-60:])); say('NOTE crash lines',len(c)); print('\n'.join(c[:30]))
check(sh('pidof com.xchilp.app').strip(),'The app is still running')
say('FAILED:',fails)
