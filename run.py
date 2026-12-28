import json,time,base64,io,os,subprocess,urllib.request,urllib.error,wave
SERVER='https://chilp-server.vercel.app'; os.makedirs('out',exist_ok=True)
last=0
def post(path,body,gap=2.3):
    """No faster than the app's own limit, and it gives up rather than hammering."""
    global last
    for k in range(4):
        time.sleep(max(0,gap-(time.time()-last))); last=time.time()
        try:
            r=urllib.request.urlopen(urllib.request.Request(SERVER+path,data=json.dumps(body).encode(),headers={'content-type':'application/json'}),timeout=30)
            return json.load(r),round((time.time()-last)*1000)
        except urllib.error.HTTPError as e:
            msg=e.read().decode()[:300]
            if e.code==429: time.sleep(20); continue
            return {'error':e.code,'detail':msg},0
        except Exception as e: err=str(e); time.sleep(3)
    return {'error':'gave up'},0
def save(n,x): json.dump(x,open(f'out/{n}.json','w'),ensure_ascii=False,indent=1)
# 1. Today's Haiku, three times each
h=[]
for a in json.load(open('need.json')):
    for i in range(3):
        o,ms=post('/api/intent',a); h.append({**a,'ops':o.get('ops'),'model':o.get('model'),'server_ms':o.get('ms'),'ms':ms,'usage':o.get('usage'),'error':o.get('error'),'detail':o.get('detail')})
    save('haiku',h)
    if len(h)==3 and all(x['error'] for x in h): print('server refused',h[0]); break
print('haiku',len(h),sum(1 for x in h if x['error']))
# 2. Real recordings, then made voices, through the app's own transcription
def wav16(src,dst): subprocess.run(['ffmpeg','-loglevel','error','-y','-i',src,'-ar','16000','-ac','1','-sample_fmt','s16',dst],check=True)
clips=[]
import pyarrow.parquet as pq
real=set(json.load(open('real.json'))); got={}
for f in ['test-00000-of-00002','test-00001-of-00002','devel-00000-of-00001']:
    subprocess.run(['curl','-sSfL','-o','d.parquet',f'https://huggingface.co/datasets/marcel-gohsen/slurp/resolve/main/data/{f}.parquet'],check=True)
    pf=pq.ParquetFile('d.parquet')
    for b in pf.iter_batches(batch_size=200,columns=['id','transcript','audio']):
        for r in b.to_pylist():
            t=r['transcript']
            if t in real and len(got.get(t,[]))<2:
                got.setdefault(t,[]).append(1); n=f"real-{len(clips)}"; open(n+'.bin','wb').write(r['audio']['bytes']); wav16(n+'.bin',n+'.wav'); clips.append({'say':t,'voice':'real person','file':n+'.wav'})
print('real clips',len(clips),'of',len(real),'sentences',len(got))
for v,sp,label in [('en_US-l2arctic-medium','6','made voice, second-language English'),('en_GB-alan-medium',None,'made voice, British')]:
    subprocess.run(['python3','-m','piper.download_voices',v],check=False)
    for i,t in enumerate(json.load(open('spoken.json'))):
        n=f'{v}-{i}'; subprocess.run(['python3','-m','piper','-m',v,'-f',n+'.r.wav']+(['-s',sp] if sp else [])+['--',t],check=False,stderr=subprocess.DEVNULL)
        if os.path.exists(n+'.r.wav'): wav16(n+'.r.wav',n+'.wav'); clips.append({'say':t,'voice':label,'file':n+'.wav'})
print('all clips',len(clips))
res=[]; seconds=0; fails=0
for c in clips:
    with wave.open(c['file']) as w: d=w.getnframes()/w.getframerate()
    if seconds+d>1200: break   # never more than 20 minutes of sound
    seconds+=d
    o,ms=post('/api/transcribe',{'audio':base64.b64encode(open(c['file'],'rb').read()).decode()})
    res.append({'say':c['say'],'voice':c['voice'],'seconds':round(d,2),'heard':o.get('text'),'model':o.get('model'),'ms':ms,'error':o.get('error'),'detail':o.get('detail')}); save('heard',res)
    fails=fails+1 if o.get('error') else 0
    if fails>=5: print('stopped',res[-1]); break
print('heard',len(res),'seconds',round(seconds),'errors',sum(1 for r in res if r['error']))
