import cv2, numpy as np, subprocess, json
from PIL import Image, ImageDraw, ImageFont
FB='/home/claude/tamil/fonts/MuktaMalar-Bold.ttf'
SRC='/mnt/user-data/uploads/d6f407e8-episode3_eng.mp4'; W,H=1280,720
def font(sz): return ImageFont.truetype(FB,sz,layout_engine=ImageFont.Layout.RAQM)
def text_rgba(s,sz,rgb):
    f=font(sz); d=ImageDraw.Draw(Image.new('L',(1,1))); bb=d.textbbox((0,0),s,font=f,anchor='ls')
    w=bb[2]-bb[0]+4; h=bb[3]-bb[1]+4
    im=Image.new('RGBA',(w,h),(0,0,0,0)); ImageDraw.Draw(im).text((2-bb[0],2-bb[1]),s,font=f,fill=rgb+(255,),anchor='ls')
    return np.array(im).astype(np.float32)/255, -bb[1]+2   # array, baseline offset from top
def paste(F,L,x,y,alpha=1.0,mask=None,clipx=None):
    h,w=L.shape[:2]; x=int(round(x)); y=int(round(y))
    a=L[...,3:]*alpha
    if clipx is not None:
        cx=int(clipx-x); a=a.copy(); a[:,max(0,cx):]=0
    reg=F[y:y+h,x:x+w].astype(np.float32)
    rgb=L[...,:3][...,::-1]*255
    if mask is not None: a=a*(1-mask[y:y+h,x:x+w,None])
    F[y:y+h,x:x+w]=np.clip(reg*(1-a)+rgb*a,0,255).astype(np.uint8)
# ---------- book ----------
REF=None
BOOK0,BOOK1=2433,2611
LP=(200,90,627,630); RP=(651,90,1085,630)
FINAL=[(692,860,178,205),(690,791,240,267),(691,780,307,329)]
TA_LINES=[('பாலாவுக்கு',FINAL[0]),('தரணும்',FINAL[1]),('₹1000',FINAL[2])]
INK=(29,30,90); MAROON=(118,21,15); DARK=(41,26,36)
prog=[0,0,0]
def book(F):
    paper=np.median(F[560:600,700:1000].reshape(-1,3),0)
    alpha=paper.sum()/np.array([184,227,241]).sum()
    if alpha<0.08: return F
    d=np.abs(F.astype(int)-paper.astype(int)).sum(2)>110*max(alpha,0.25)
    m=d.astype(np.uint8)
    x0,y0,x1,y1=RP; sub=m[y0:y1,x0:x1]
    n,lab,st,_=cv2.connectedComponentsWithStats(sub,8)
    hand=np.zeros((H,W),np.uint8); txt=np.zeros((H,W),np.uint8)
    for i in range(1,n):
        x,y,w,h,a=st[i]
        ys,xs=np.where(lab==i)
        if a>900 or x+w>=x1-x0-2 or y<=1: hand[ys+y0,xs+x0]=1
        else: txt[ys+y0,xs+x0]=1
    Fi=F.astype(int); R_,G_,B_=Fi[...,2],Fi[...,1],Fi[...,0]
    al=max(alpha,0.3)
    pen=(G_>=47*al)&(B_>140*al)&(B_>R_+60*al)&(hand>0)
    hy,hx=np.where(pen); tipx=tipy=None
    if len(hx):
        k=np.argmax(hy*1.0-hx*1.0); tipx=hx[k]; tipy=hy[k]
    near_pen=cv2.dilate(pen.astype(np.uint8),np.ones((5,5),np.uint8))>0
    ink=(R_<85*al)&(G_<46*al)&(B_>55*al)&(B_<140*al)&(B_>R_+25*al)&~near_pen
    progmask=txt.copy()
    for (xa,xb,ya,yb) in FINAL:
        ontip = tipx is not None and (ya-12<=tipy<=yb+12)
        lim = tipx+1 if ontip else 1085
        band=ink[ya-3:yb+4,650:lim]
        band=cv2.dilate(band.astype(np.uint8),np.ones((3,3),np.uint8))>0
        txt[ya-3:yb+4,650:lim]|=band.astype(np.uint8)
        hand[ya-3:yb+4,650:lim][band]=0
        if ontip: progmask[ya-3:yb+4,650:lim]|=band.astype(np.uint8)
    # left page static text
    for (a,b,c,e) in [(123,146,325,506),(200,230,236,458)]:
        txt[a:b,c:e]|=m[a:b,c:e]
    # progress per right line
    for k,(xa,xb,ya,yb) in enumerate(FINAL):
        ys,xs=np.where(progmask[ya-2:yb+3,650:1085]>0)
        if len(xs) and (len(xs)>15):
            p=(xs.max()+650-xa)/(xb-xa); prog[k]=max(prog[k],min(1.0,p))
    # clean: row median fill
    M=cv2.dilate(txt,np.ones((7,7),np.uint8)); Hd=cv2.dilate(hand,np.ones((3,3),np.uint8))
    out=F.copy()
    for (xa,ya,xb,yb) in (LP,RP):
        for r in range(ya,yb):
            sel=M[r,xa:xb]>0
            if not sel.any(): continue
            ok=(~sel)&(Hd[r,xa:xb]==0)
            if ok.sum()<20: continue
            out[r,xa:xb][sel]=np.median(F[r,xa:xb][ok],0)
    # keep hand pixels from original
    out[hand>0]=F[hand>0]
    sc=alpha
    # left page Tamil
    L,bo=text_rgba('கடன் நோட்டு',30,tuple(int(c*sc) for c in MAROON)); paste(out,L,415-L.shape[1]/2,144-bo)
    L,bo=text_rgba('முருகன்  ₹500',28,tuple(int(c*sc) for c in DARK)); paste(out,L,240,226-bo)
    # right page Tamil with reveal
    for k,(s,(xa,xb,ya,yb)) in enumerate(TA_LINES):
        if prog[k]<=0: continue
        L,bo=text_rgba(s,30,tuple(int(c*sc) for c in INK))
        tw=L.shape[1]; ew=xb-xa
        if tw>ew*1.15:
            L=cv2.resize(L,(int(ew*1.15),L.shape[0]),interpolation=cv2.INTER_AREA); tw=L.shape[1]
        paste(out,L,xa-2,yb-bo,mask=Hd.astype(np.float32),clipx=xa+prog[k]*tw+1)
    return out
# ---------- sign ----------
def sign(F):
    reg=F[400:620,840:1180].astype(int)
    cream=np.array([200,228,240])  # BGR approx
    c=F[470,1010].astype(int)
    m=(np.abs(reg-c).sum(2)<40).astype(np.uint8)
    ys,xs=np.where(m)
    if len(xs)<500: return F
    # inner rect = bounding box of the large cream area
    n,lab,st,_=cv2.connectedComponentsWithStats(m,8); i=1+np.argmax(st[1:,4]); x,y,w,h,_=st[i]
    x+=840; y+=400
    out=F.copy(); inner=out[y+3:y+h-3,x+3:x+w-3]
    med=np.median(inner.reshape(-1,3),0)
    inner[:]=med
    lum=med.sum()/np.array([200,228,240]).sum()
    cx=x+w/2; s=h/112.0
    for txt,sz,col,yy in [('ஞாபகம்',int(25*s),(60,40,30),0.33),('திருப்பித் தரப்படும்',int(19*s),(60,40,30),0.60),('வெறும் ₹10',int(23*s),(140,30,30),0.88)]:
        L,bo=text_rgba(txt,max(8,sz),tuple(int(v*min(1,lum)) for v in col))
        if L.shape[1]>w-10: L=cv2.resize(L,(int(w-10),L.shape[0]),interpolation=cv2.INTER_AREA)
        paste(out,L,cx-L.shape[1]/2,y+h*yy-bo)
    return out
# ---------- caption ----------
CAPL=None; SKY=cv2.imread('cp_6443.png')
def caption(F):
    global CAPL
    d=np.abs(F.astype(int)-SKY.astype(int)).sum(2)
    m=np.zeros(d.shape,np.uint8); m[45:115,330:950]=(d[45:115,330:950]>25).astype(np.uint8)
    m=cv2.dilate(m,np.ones((7,7),np.uint8))
    out=cv2.inpaint(F,m,7,cv2.INPAINT_TELEA)
    if CAPL is None: CAPL=text_rgba('பாட்டி மறுபடியும் ஒன்பது வயசு பொண்ணு!',34,(235,227,162))
    L,bo=CAPL; paste(out,L,640-L.shape[1]/2,93-bo)
    return out
P=subprocess.Popen(['ffmpeg','-v','error','-i',SRC,'-f','rawvideo','-pix_fmt','bgr24','-'],stdout=subprocess.PIPE)
Q=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s',f'{W}x{H}','-r','30','-i','-','-c:v','libx264','-preset','veryfast','-crf','10','-pix_fmt','yuv420p','patched_en.mp4'],stdin=subprocess.PIPE)
n=0; save={1180,2470,2520,2560,2605,6460}
while True:
    b=P.stdout.read(W*H*3)
    if len(b)<W*H*3: break
    F=np.frombuffer(b,np.uint8).reshape(H,W,3).copy()
    if BOOK0<=n<=BOOK1: F=book(F)
    elif 1125<=n<=1214: F=sign(F)
    elif 6444<=n<=6478: F=caption(F)
    if n in save: cv2.imwrite(f'pe_{n}.png',F)
    Q.stdin.write(F.tobytes()); n+=1
Q.stdin.close(); Q.wait(); print('frames',n)
