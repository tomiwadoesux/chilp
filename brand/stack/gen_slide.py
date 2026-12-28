"""New folder sprite: plain stack whose back pages turn as the band slides from 56 to 128 (37 frames, 2pt apart).
Front page is copied from cp-96.png so it never flickers; angles and tones fitted to the five approved cp-*.png."""
import sys, numpy as np
from PIL import Image
s=open('/home/claude/folders/v2/gen5.py').read(); exec(s[:s.index('opts=[')])
K=6.4
orig={n:np.array(Image.open(f'/home/claude/folders/v2/cp-{n}.png'))[...,3]>127 for n in (56,76,96,116,128)}
FX0,FX1,FY0,FY1=32,128,14,142   # front page box, outline included
def back(yb,aL,aR,w,h,cy,o=12,sL=.67,gL=.25,sR=.88,gR=.15,cx=80):
    reset()
    if 1: shadow(int(cx*K),int(144*K),int(105*K),int(12*K))
    for a,sh,g in ((aL,sL,gL),(aR,sR,gR)):
        r=np.radians(a); dy=cy-yb
        # PIL angle is counter-clockwise; centre moves about the band point (cx, yb)
        x=cx+dy*np.sin(r); y=yb+dy*np.cos(r)
        paste(*page(int(w*K),int(h*K),sh,marks=False,grad=g,o=o),x*K,y*K,a)
    return np.array(dith(160))[...,3]>127
mask=np.ones((160,160),bool); mask[FY0:FY1,FX0:FX1]=False
def score(p,ns=(56,96,128)):
    # compare filled silhouettes and lightly blurred ink
    from PIL import ImageFilter
    e=0
    for n in ns:
        b=back(n,*p)
        f=lambda m:np.array(Image.fromarray(((m&mask)*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))).astype(float)
        e+=np.abs(f(b)-f(orig[n])).sum()
    return e/1e4
if __name__=='__main__' and sys.argv[1:]==['fit']:
    p=[5.5,-5.5,92,124,78]; step=[1.0,1.0,2,2,2]; best=score(p)
    print(best)
    for rnd in range(4):
        for i in range(5):
            for sg in (1,-1):
                while True:
                    q=list(p); q[i]+=sg*step[i]; sc=score(q)
                    if sc<best-1e-6: p,best=q,sc
                    else: break
        step=[x/2 for x in step]; print(rnd,best,p,flush=True)
if __name__=='__main__' and sys.argv[1:]==['build']:
    P=[8.375,-6.5,95.75,127.5,78]
    front=orig[96].copy(); front[mask]=False; low=np.zeros_like(mask); low[147:]=True
    fr=[((back(yb,*P)&mask&~low)|front|(orig[96]&low)) for yb in range(56,129,2)]
    n=len(fr); sheet=np.concatenate(fr,1)
    im=Image.fromarray(np.where(sheet,1,0).astype(np.uint8),'P'); im.putpalette([244,241,234,25,56,130]); 
    im.save('new-folder-slide.png',transparency=0,bits=1,optimize=True)
    Image.open('cb-96.png').crop((24,84,136,110)).save('band.png',optimize=True)
    import os; print(n,im.size,os.path.getsize('new-folder-slide.png'),os.path.getsize('band.png'))
    W=Image.new('RGB',(9*320,2*320),PAPER)
    for k,yb in enumerate([56,58,62,66,76,78,86,94,96, 98,104,112,116,118,122,126,128,128]):
        a=Image.fromarray(np.where(fr[(yb-56)//2],0,255).astype(np.uint8)).resize((320,320),0); W.paste(a,((k%9)*320,(k//9)*320))
    W.save('/tmp/fr.png')
