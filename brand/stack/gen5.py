import numpy as np, math
from PIL import Image, ImageDraw, ImageFont
INK=(25,56,130); PAPER=(244,241,234); S=1024
T=np.ones((S,S),np.float32); A=np.zeros((S,S),bool)
def reset():
    global T,A; T=np.ones((S,S),np.float32); A=np.zeros((S,S),bool)
def paste(tone,alpha,cx,cy,ang=0):
    ti=Image.fromarray((tone*255).astype(np.uint8)).rotate(ang,expand=True,resample=Image.BICUBIC,fillcolor=255)
    ai=Image.fromarray((alpha*255).astype(np.uint8)).rotate(ang,expand=True,resample=Image.BICUBIC)
    x0=int(cx-ti.width/2); y0=int(cy-ti.height/2)
    tt=np.array(ti)/255; aa=np.array(ai)>127
    ys=slice(max(y0,0),min(y0+ti.height,S)); xs=slice(max(x0,0),min(x0+ti.width,S))
    sy=slice(ys.start-y0,ys.stop-y0); sx=slice(xs.start-x0,xs.stop-x0)
    m=aa[sy,sx]; T[ys,xs][m]=tt[sy,sx][m]; A[ys,xs]|=m
def page(w,h,shade=1.0,title=True,lines=2,o=22,grad=0.0,marks=True):
    """Blank page with thick outline; title block and a few bars instead of text."""
    im=Image.new('F',(w,h),0.0); yy=np.mgrid[0:h,0:w][0]/h
    arr=np.clip(shade-grad*yy,0,1).astype(np.float32)
    im=Image.fromarray((arr*255).astype(np.uint8)); d=ImageDraw.Draw(im)
    d.rounded_rectangle((0,0,w-1,h-1),28,outline=0,width=o)
    if marks:
        if title: d.rounded_rectangle((70,70,70+int(w*0.42),130),10,fill=0)
        for k in range(lines): d.rounded_rectangle((70,170+k*62,70+int(w*(0.72-0.18*k)),170+k*62+24),8,fill=0)
    return np.array(im).astype(np.float32)/255, np.ones((h,w),bool)
def band(w,h,solid=False):
    x=np.mgrid[0:h,0:w][1]/w
    t=np.full((h,w),0.0,np.float32) if solid else (0.08+0.5*np.exp(-((x-0.35)/0.18)**2)).astype(np.float32)
    t[:16]=0; t[-16:]=0; t[:,:14]=0; t[:,-14:]=0
    return t, np.ones((h,w),bool)
def shadow(cx,cy,w,h,k=0.78):
    y,x=np.mgrid[0:h,0:w]; r=((x-w/2)/(w/2))**2+((y-h/2)/(h/2))**2
    paste(np.clip(k+0.3*r,0,1),r<1,cx,cy)
def fan():      # A
    reset(); shadow(512,900,700,80)
    paste(*page(440,600,0.72,marks=False,grad=0.25),430,520,18)
    paste(*page(440,600,0.88,marks=False,grad=0.15),600,500,-14)
    paste(*page(440,600,1.0),512,540,2)
def loose():    # B
    reset(); shadow(512,900,720,80)
    paste(*page(440,600,0.72,marks=False,grad=0.25),400,540,9)
    paste(*page(440,600,0.88,marks=False,grad=0.15),640,520,-7)
    paste(*page(440,600,1.0),512,500,1)
    paste(*band(600,120),512,640,-4)
def lift():     # C
    reset(); shadow(560,920,620,80)
    paste(*page(440,600,0.72,marks=False,grad=0.25),560,600,0)
    paste(*page(440,600,0.88,marks=False,grad=0.15),560,540,0)
    paste(*page(440,600,1.0),440,420,-9)
    paste(*band(300,74,solid=True),760,900,-12)
def step():     # D
    reset(); shadow(600,930,620,80)
    paste(*page(440,600,0.72,marks=False,grad=0.25),640,620,0)
    paste(*page(440,600,0.88,lines=0,grad=0.1),540,540,0)
    paste(*page(440,600,1.0),440,460,0)
def corner():   # E
    reset(); shadow(512,900,700,80)
    paste(*page(440,600,0.72,marks=False,grad=0.25),430,520,14)
    paste(*page(440,600,0.88,marks=False,grad=0.15),600,500,-11)
    paste(*page(440,600,1.0),512,540,0)
    paste(*band(520,110),690,760,-45)
def hand():     # F
    reset(); shadow(512,920,760,80)
    paste(*page(440,600,0.70,marks=False,grad=0.3),330,560,26)
    paste(*page(440,600,0.86,marks=False,grad=0.2),700,560,-26)
    paste(*page(440,600,1.0),512,520,0)
AT=[(1,0,1),(2,0,1),(-1,1,1),(0,1,1),(1,1,1),(0,2,1)]
def dith(n):
    t=np.array(Image.fromarray((T*255).astype(np.uint8)).resize((n,n),Image.BOX)).astype(np.float32)/255
    a=np.array(Image.fromarray((A*255).astype(np.uint8)).resize((n,n),Image.BOX))>110
    t=t.copy(); bits=np.zeros((n,n),bool)
    for y in range(n):
        for x in range(n):
            o=t[y,x]; v=1.0 if o>0.5 else 0.0; bits[y,x]=(v==0); e=(o-v)/8
            for dx,dy,w in AT:
                if 0<=x+dx<n and y+dy<n: t[y+dy,x+dx]+=e*w
    im=np.zeros((n,n,4),np.uint8); im[...,:3]=INK; im[...,3]=np.where(bits&a,255,0)
    return Image.fromarray(im)
opts=[("A","Fan",fan),("B","Band still on, loosened",loose),("C","Top page lifted",lift),("D","Stepped",step),("E","Band round the corner",corner),("F","Hand of cards",hand)]
F='/home/claude/chilp/brand/fonts/'
f=ImageFont.truetype(F+'Geist-Medium.ttf',30); sm=ImageFont.truetype(F+'Geist-Regular.ttf',22)
sh=Image.new('RGB',(3*480+40,2*470+40),PAPER); d=ImageDraw.Draw(sh)
for i,(k,name,fn) in enumerate(opts):
    fn(); im=dith(112); im.save(f"open-{k}.png")   # 112 grid: one dither pixel per point at 112pt
    big=im.resize((336,336),Image.NEAREST)
    cx=20+(i%3)*480; cy=20+(i//3)*470
    sh.paste(big,(cx+20,cy+10),big); small=im.resize((104,104),Image.LANCZOS); sh.paste(small,(cx+372,cy+242),small)
    d.text((cx+372,cy+350),"app size",font=sm,fill=(107,103,95)); d.text((cx+30,cy+370),f"{k}  {name}",font=f,fill=INK)
sh.save("open-folder-options.png")
