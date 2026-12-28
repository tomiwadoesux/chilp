"""Closed stack redrawn on a 132 grid for three per row on Home: one dither pixel per point at 132pt."""
import numpy as np
from PIL import Image
s=open('/home/claude/folders/v2/gen_slide.py').read().split('if __name__')[0]; exec(s)
N=132; A8=[8.375,-6.5,95.75,127.5,78]
def bits(im): return np.array(im)[...,3]>127
def save(b,name):
    im=Image.fromarray(np.where(b,1,0).astype(np.uint8),'P'); im.putpalette([244,241,234,25,56,130]); im.save(name,transparency=0,bits=1,optimize=True)
def pages(yb):
    aL,aR,w,h,cy=A8; cx=80; o=14
    reset(); shadow(int(cx*K),int(146*K),int(105*K),int(12*K))
    for a,sh,g in ((aL,.67,.25),(aR,.88,.15)):
        r=np.radians(a); dy=cy-yb
        paste(*page(int(w*K),int(h*K),sh,marks=False,grad=g,o=o),(cx+dy*np.sin(r))*K,(yb+dy*np.cos(r))*K,a)
    b=bits(dith(N))
    x0,x1,y0,y1=26,106,12,117     # front page in points
    b[y0:y1,x0:x1]=False
    b[y0,x0+2:x1-2]=b[y1-1,x0+2:x1-2]=True; b[y0+2:y1-2,x0]=b[y0+2:y1-2,x1-1]=True
    b[y0+1,x0+1]=b[y0+1,x1-2]=b[y1-2,x0+1]=b[y1-2,x1-2]=True
    b[y0+1,x0+2:x1-2]|=(np.arange(x1-x0-4)%2==0); b[y0+2:y1-2,x0+1]|=(np.arange(y1-y0-4)%2==0); b[y0+2:y1-2,x1-2]|=(np.arange(y1-y0-4)%2==0)
    b[y1-2,x0+2:x1-2]=True
    return b
if __name__=='__main__':
    reset(); paste(*band(int(92*7.76),int(20*7.76)),512,512); b=bits(dith(N)); ys,xs=np.where(b); 
    bb=b[ys.min():ys.max()+1,xs.min():xs.max()+1]; print('band',bb.shape); save(bb,'s-band.png')
    W=Image.new('RGB',(5*396,396),PAPER)
    for i,n in enumerate((56,76,96,116,128)):
        p=pages(n); save(p,f's-{n}.png'); c=p.copy(); y=round(n*N/160)-bb.shape[0]//2; x=(N-bb.shape[1])//2
        c[y:y+bb.shape[0],x:x+bb.shape[1]]=bb; print(n,'band top',y,'left',x)
        m=Image.fromarray((c*255).astype(np.uint8)).resize((396,396),0); W.paste(INK,(i*396,0),m)
    W.save('/tmp/sm.png')
