import numpy as np, cv2, subprocess, soundfile as sf, librosa
from PIL import Image, ImageDraw, ImageFont
W,H,FPS=1920,1080,30; SR=48000
AL='/home/claude/faces/al/'; CL='/home/claude/faces/clean/'
def rgba(p): return np.array(Image.open(p).convert('RGBA'))
rng=np.random.default_rng(3)
# ---------- paper texture
def paper_tex(h,w,amp=0.05):
    n=np.zeros((h,w),np.float32)
    for s,a in ((2,0.5),(6,0.3),(20,0.2)):
        z=rng.standard_normal((h//s+2,w//s+2)).astype(np.float32); n+=cv2.resize(z,(w,h),interpolation=cv2.INTER_CUBIC)*a
    fib=cv2.GaussianBlur(rng.standard_normal((h,w)).astype(np.float32),(0,0),0.7)
    fib=cv2.filter2D(fib,-1,np.ones((1,9),np.float32)/9)
    return 1+amp*(n/3)+0.025*fib
TEX=paper_tex(H,W,0.035)[...,None]
# ---------- cutout builder: white paper border + grain
def cutout(img,k,border=7,flip=False):
    a=img.copy()
    if flip: a=a[:,::-1]
    ys,xs=np.where(a[...,3]>40); a=a[max(0,ys.min()-20):ys.max()+20, max(0,xs.min()-20):xs.max()+20]
    a=cv2.resize(a,None,fx=k,fy=k,interpolation=cv2.INTER_AREA).astype(np.float32)
    al=a[...,3]/255
    pad=border+12; a=np.pad(a,((pad,pad),(pad,pad),(0,0))); al=np.pad(al,pad)
    m=(al>0.5).astype(np.uint8)
    border_m=cv2.dilate(m,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(2*border+1,2*border+1)))
    border_m=cv2.GaussianBlur(border_m.astype(np.float32),(0,0),0.8)
    paper=np.array([246,242,232],np.float32)
    rgb=a[...,:3]*al[...,None]+paper*(1-al[...,None])
    t=paper_tex(rgb.shape[0],rgb.shape[1],0.05)[...,None]
    rgb=np.clip(rgb*t,0,255)
    # slight cut-edge shading on border
    edge=cv2.GaussianBlur(border_m,(0,0),2.5); rgb*= (0.93+0.07*edge[...,None])
    out=np.dstack([rgb,border_m*255])
    feet_x=out.shape[1]/2; return out.astype(np.float32)
# ---------- characters (all faces share the base body, so blend safely)
MUR={n:rgba(AL+f'murugan_3q_{n}.png') for n in ['neutral_closed','neutral_half_open','neutral_open','neutral_oo','neutral_ee','confused_closed','confused_open','happy_closed','happy_open','eyes_closed','angry_open']}
MUR['neutral_closed']=rgba(CL+'murugan_3q_neutral_closed.png')
VAL={n:rgba(AL+f'valli_3q_{n}.png') for n in ['confused_open','happy_closed','happy_open','eyes_closed','scared_open']}
VAL['confused_closed']=rgba(CL+'valli_3q_confused_closed.png')
VANG=rgba(CL+'valli_08_angry_ladle_raised.png')
def hgt(a): ys,xs=np.where(a[...,3]>40); return ys.max()-ys.min()
kM=760/hgt(MUR['neutral_closed']); kV=700/hgt(VAL['confused_closed'])
vfront=rgba('/home/claude/gs_assets/Valli/valli_01_front_standing.png'); kVA=700/hgt(vfront)
CM={n:cutout(a,kM) for n,a in MUR.items()}
CV={n:cutout(a,kV,flip=True) for n,a in VAL.items()}
CVA=cutout(VANG,kVA,flip=True)
# ---------- background with paper feel + chart text
bg=cv2.cvtColor(cv2.imread('/home/claude/gs_assets/Backgrounds_Props/bg_murugan_house_inside.png'),cv2.COLOR_BGR2RGB).astype(np.float32)
bg=np.clip(bg*paper_tex(H,W,0.06)[...,None],0,255)
F='/home/claude/tamil/fonts/MuktaMalar-Bold.ttf'
def chart(n):
    L=Image.new('RGBA',(W,H),(0,0,0,0)); d=ImageDraw.Draw(L)
    for i,(t,c) in enumerate([('இது உன் பொண்டாட்டி.',(40,40,60)),('இது கரண்டி.',(40,40,60)),('கரண்டி = வலி!',(170,20,20))][:n]):
        f=ImageFont.truetype(F,38 if i<2 else 46,layout_engine=ImageFont.Layout.RAQM); d.text((598,345+i*78),t,font=f,anchor='mm',fill=c+(240,))
    return np.array(L).astype(np.float32)
CH=[chart(n) for n in range(4)]
pot=rgba('/home/claude/gs_assets/Backgrounds_Props/prop_copper_pot.png'); CPOT=cutout(pot,0.55)
# ---------- audio, visemes
def load(f):
    subprocess.run(['ffmpeg','-v','error','-y','-i',f,'-ar',str(SR),'-ac','1','/tmp/x.wav']); a,_=sf.read('/tmp/x.wav'); return a
LINES=[('m',1.0,'murugan_1.wav','confused'),('v',4.15,'valli_1.wav','confused'),('v',7.75,'valli_2.wav','angry'),('m',10.4,'murugan_2.wav','neutral'),('m',13.5,'murugan_3.wav','happy')]
DUR=17.6; NF=int(DUR*FPS)
E={'m':np.zeros(NF+2),'v':np.zeros(NF+2)}; C={'m':np.zeros(NF+2),'v':np.zeros(NF+2)}; MOOD={'m':['neutral']*(NF+2),'v':['confused']*(NF+2)}
voice=np.zeros(int(DUR*SR))
for who,t0,f,mood in LINES:
    a=load(f); a=a/np.abs(a).max()*0.6; s=int(t0*SR); voice[s:s+len(a)]+=a[:len(voice)-s]
    hop=SR//FPS; e=librosa.feature.rms(y=a,frame_length=hop*2,hop_length=hop)[0]; c=librosa.feature.spectral_centroid(y=a,sr=SR,n_fft=2048,hop_length=hop)[0]
    e=e/np.percentile(e[e>0],95)
    for k in range(min(len(e),len(c))):
        fi=int(t0*FPS)+k
        if fi<NF: E[who][fi]=e[k]; C[who][fi]=c[k]
    for k in range(int(len(a)/SR*FPS)+8):
        fi=int(t0*FPS)+k
        if fi<NF: MOOD[who][fi]=mood
def smooth(x,att=0.6,rel=0.35):
    o=np.zeros_like(x); v=0
    for i,s in enumerate(x): v+= (s-v)*(att if s>v else rel); o[i]=v
    return o
for w in E: E[w]=smooth(np.clip(E[w],0,1.3)); C[w]=cv2.GaussianBlur(C[w].reshape(1,-1).astype(np.float32),(1,7),2).ravel()
def faces(who,fi,t):
    e=E[who][fi]; c=C[who][fi]; mood=MOOD[who][fi]
    if who=='m':
        if mood=='neutral':
            wo=np.clip((e-0.08)/0.3,0,1)  # how open
            if e<0.08: return {'neutral_closed':1}
            shape='neutral_oo' if c<1100 else ('neutral_ee' if c>2600 else ('neutral_open' if e>0.5 else 'neutral_half_open'))
            return {'neutral_closed':1-wo, shape:wo}
        cl,op={'confused':('confused_closed','confused_open'),'happy':('happy_closed','happy_open'),'angry':('neutral_closed','angry_open')}[mood]
        wo=np.clip((e-0.08)/0.4,0,1); return {cl:1-wo,op:wo}
    else:
        cl,op=('confused_closed','confused_open') if mood!='happy' else ('happy_closed','happy_open')
        wo=np.clip((e-0.08)/0.4,0,1); return {cl:1-wo,op:wo}
def blink(t,seed):
    ph=((t*0.23+seed)%1.0)/0.23; return float(np.clip(1-abs(ph-0.09)/0.06,0,1))
def compose_char(dic,bank):
    items=[(k,w) for k,w in dic.items() if w>0.002]; tot=sum(w for _,w in items)
    out=sum(bank[k]*(w/tot) for k,w in items); return out
# ---------- shots
SH=[(0,3.9,(960,560,1.0),(960,548,1.03)),(3.9,9.0,(1470,470,1.75),(1470,470,1.75)),(9.0,13.3,(598,425,2.2),(598,425,2.24)),(13.3,15.5,(960,480,1.7),(960,480,1.7)),(15.5,DUR,(960,560,1.04),(960,560,1.04))]
MX,MY=940,1045; VX,VY=1480,1000
def warp_layer(frame,L,A):
    Lw=cv2.warpAffine(L,A,(W,H),flags=cv2.INTER_LINEAR,borderValue=(0,0,0,0)); a=Lw[...,3:]/255
    return frame*(1-a)+Lw[...,:3]*a, Lw[...,3]
def shadow(frame,alpha,dx,dy,blur,op):
    s=cv2.GaussianBlur(alpha,(0,0),blur)/255*op; M=np.float32([[1,0,dx],[0,1,dy]]); s=cv2.warpAffine(s,M,(W,H))
    return frame*(1-s[...,None])
yy,xx=np.mgrid[0:H,0:W]; r=np.sqrt(((xx-W/2)/(W/2))**2+((yy-H/2)/(H/2))**2); VIG=(1-0.30*np.clip(r-0.5,0,1)**1.4)[...,None].astype(np.float32)
p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r',str(FPS),'-i','-','-c:v','libx264','-preset','veryfast','-crf','17','-pix_fmt','yuv420p','pv.mp4'],stdin=subprocess.PIPE)
for fi in range(NF):
    t=fi/FPS; sh=[s for s in SH if s[0]<=t<s[1]][0]; u=(t-sh[0])/(sh[1]-sh[0]); u=u*u*(3-2*u)
    cx,cy,sc=[a+(b-a)*u for a,b in zip(sh[2],sh[3])]
    def cam(par):
        s=1+(sc-1)*par; ox=W/2-(cx*par+W/2*(1-par))*s; oy=H/2-(cy*par+H/2*(1-par))*s
        return np.array([[s,0,ox],[0,s,oy],[0,0,1]],np.float32)
    n=3 if t>=10.45 else 2 if t>=9.85 else 1 if t>=9.25 else 0
    b=bg.copy()
    if n: L=CH[n]; a=L[...,3:]/255; b=b*(1-a)+L[...,:3]*a
    frame=cv2.warpAffine(b,cam(0.9)[:2],(W,H),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_REFLECT)
    # characters
    md=faces('m',fi,t)
    if E['m'][fi]<0.05 and MOOD['m'][fi]=='neutral':
        bl=blink(t,0.3)
        if bl>0: md={'neutral_closed':1-bl,'eyes_closed':bl}
    if t>=15.5: md={'happy_open':1.0} if t<16.2 else {'happy_closed':1.0}
    cm=compose_char(md,CM)
    if t>=7.6: cv_=CVA
    else:
        vd=faces('v',fi,t)
        if E['v'][fi]<0.05:
            bl=blink(t,0.7)
            if bl>0: vd={'confused_closed':1-bl,'eyes_closed':bl}
        cv_=compose_char(vd,CV)
    for L,x,y,who in ((cm,MX,MY,'m'),(cv_,VX,VY,'v')):
        h,w=L.shape[:2]
        # puppet rock while talking (paper puppet feel), still when silent
        rock=1.3*np.sin(2*np.pi*t*2.1)*np.clip(E[who][fi],0,1) if t<15.5 else 2.5*np.sin(2*np.pi*(t-15.5)*3)*np.exp(-(t-15.5)*2)
        R=cv2.getRotationMatrix2D((w/2,h-12),rock,1.0); R=np.vstack([R,[0,0,1]])
        T=np.array([[1,0,x-w/2],[0,1,y-(h-12)],[0,0,1]],np.float32)
        A=(cam(1.0)@T@R)[:2]
        Lw=cv2.warpAffine(L,A,(W,H),flags=cv2.INTER_LINEAR,borderValue=(0,0,0,0))
        s=cam(1.0)[0,0]
        frame=shadow(frame,Lw[...,3],16*s,10*s,9*s,0.38)
        a=Lw[...,3:]/255; frame=frame*(1-a)+Lw[...,:3]*a
    if sh[2][2]<1.2:
        h,w=CPOT.shape[:2]; T=np.array([[1,0,190-w/2],[0,1,1150-h],[0,0,1]],np.float32); A=(cam(1.25)@T)[:2]
        Lw=cv2.warpAffine(CPOT,A,(W,H),borderValue=(0,0,0,0)); frame=shadow(frame,Lw[...,3],18,12,10,0.4); a=Lw[...,3:]/255; frame=frame*(1-a)+Lw[...,:3]*a
    frame=frame*TEX*VIG
    fade=min(1,t/0.5,(DUR-t)/0.6)
    p.stdin.write(np.clip(frame*fade,0,255).astype(np.uint8).tobytes())
p.stdin.close(); p.wait()
amb,_=sf.read('/home/claude/ep3/en2_48.wav'); amb=amb[int(64.4*SR):int(67.1*SR)].mean(1); bed=np.resize(amb,len(voice))*0.25
tt=np.arange(int(0.5*SR))/SR; boing=np.sin(2*np.pi*(220+180*np.exp(-tt*6))*tt*(1+0.2*np.sin(2*np.pi*12*tt)))*np.exp(-tt*5)*0.35
mix=voice+bed; s=int(16.0*SR); mix[s:s+len(boing)]+=boing; mix=np.clip(mix,-0.98,0.98); sf.write('pa.wav',np.stack([mix,mix],1),SR)
subprocess.run(['ffmpeg','-v','error','-y','-i','pv.mp4','-i','pa.wav','-map','0:v','-map','1:a','-c:v','copy','-c:a','aac','-b:a','192k','-shortest','paper_test.mp4']); print('ok')
