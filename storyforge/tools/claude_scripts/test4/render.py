import numpy as np, cv2, json, subprocess, soundfile as sf
from PIL import Image, ImageDraw, ImageFont
W,H,FPS=1920,1080,30
A2='/home/claude/assets2/Golden Seed Assets/x/Murugan'
def rgba(p): return np.array(Image.open(p).convert('RGBA'))
def clean(a):
    al=a[...,3]; n,lab,st,_=cv2.connectedComponentsWithStats((al>20).astype(np.uint8),8)
    big=st[1:,4].max(); h,w=al.shape
    for i in range(1,n):
        x,y,ww,hh,ar=st[i]
        if ar<big*0.003: a[lab==i,3]=0
    return a
class Char:
    def __init__(s,imgs,height,anchor_img):
        s.raw={k:clean(rgba(v)) for k,v in imgs.items()}
        ys,xs=np.where(s.raw[anchor_img][...,3]>40); s.k=height/(ys.max()-ys.min())
        s.cache={}
    def img(s,name):
        if name not in s.cache:
            a=s.raw[name]; ys,xs=np.where(a[...,3]>40); y0,y1,x0,x1=ys.min(),ys.max(),xs.min(),xs.max()
            c=a[max(0,y0-4):y1+2, max(0,x0-4):x1+5]
            c=cv2.resize(c,None,fx=s.k,fy=s.k,interpolation=cv2.INTER_AREA).astype(np.float32)
            # warm grade to match room
            c[...,0]*=1.03; c[...,2]*=0.95; c[...,:3]=np.clip(c[...,:3],0,255)
            # feet = bottom row, centre of feet columns
            fx=( (x0+x1)/2 - max(0,x0-4))*s.k
            s.cache[name]=(c,fx,c.shape[0])
        return s.cache[name]
# --- characters
mur=Char({'front':f'{A2}/murugan/murugan/murugan_01_front_standing.png','happy':f'{A2}/murugan/murugan/murugan_05_happy.png'},760,'front')
MO=f'{A2}/MURUGAN_ANIMATION_ASSETS/MURUGAN_ANIMATION_ASSETS/07_MOUTH_AND_EYES/MURUGAN_'
base=rgba(f'{A2}/murugan/murugan/murugan_01_front_standing.png')
def over(b,o):
    b=b.astype(np.float32); o=o.astype(np.float32); a=o[...,3:]/255; out=b.copy(); out[...,:3]=b[...,:3]*(1-a)+o[...,:3]*a; return out.astype(np.uint8)
for k,f in [('front_slight','MOUTH_SLIGHT_OPEN'),('front_wide','MOUTH_WIDE_OPEN'),('front_blink','EYES_CLOSED')]:
    mur.raw[k]=clean(over(base,rgba(MO+f+'.png')))
G='/home/claude/gs_assets/Valli/valli_'
val=Char({'front':G+'01_front_standing.png','front_slight':'/home/claude/rig/out/valli_mouth_slight_open.png','front_wide':'/home/claude/rig/out/valli_mouth_wide_open.png','front_blink':'/home/claude/rig/out/valli_eyes_closed.png','angry':G+'08_angry_ladle_raised.png'},700,'front')
bg=cv2.cvtColor(cv2.imread('/home/claude/gs_assets/Backgrounds_Props/bg_murugan_house_inside.png'),cv2.COLOR_BGR2RGB)
# chart text
F='/home/claude/tamil/fonts/MuktaMalar-Bold.ttf'
pil=Image.fromarray(bg); 
chart_lines=[('இது உன் பொண்டாட்டி.',(40,40,60)),('இது கரண்டி.',(40,40,60)),('கரண்டி = வலி!',(170,20,20))]
def chart_layer(nshow,popk):
    L=Image.new('RGBA',(W,H),(0,0,0,0)); d=ImageDraw.Draw(L)
    for i,(t,c) in enumerate(chart_lines[:nshow]):
        f=ImageFont.truetype(F,38 if i<2 else 46,layout_engine=ImageFont.Layout.RAQM)
        d.text((598,345+i*78),t,font=f,anchor='mm',fill=c+(235,))
    return np.array(L)
CH=[chart_layer(n,0) for n in range(4)]
# pot foreground (blurred, parallax)
pot=clean(rgba('/home/claude/gs_assets/Backgrounds_Props/prop_copper_pot.png')); ys,xs=np.where(pot[...,3]>40); pot=pot[ys.min():ys.max(),xs.min():xs.max()]
pot=cv2.resize(pot,None,fx=0.7,fy=0.7); pot=cv2.GaussianBlur(pot,(0,0),9)
# --- audio + lipsync envelopes
SR=48000
def load(f):
    subprocess.run(['ffmpeg','-v','error','-y','-i',f,'-ar',str(SR),'-ac','1','/tmp/x.wav']); a,_=sf.read('/tmp/x.wav'); return a
LINES=[('m',1.0,'murugan_1.wav'),('v',4.15,'valli_1.wav'),('v',7.75,'valli_2.wav'),('m',10.4,'murugan_2.wav'),('m',13.5,'murugan_3.wav')]
DUR=17.6
env={'m':np.zeros(int(DUR*FPS)+2),'v':np.zeros(int(DUR*FPS)+2)}
voice=np.zeros(int(DUR*SR))
for who,t0,f in LINES:
    a=load(f); a=a/np.abs(a).max()*0.6; s=int(t0*SR); voice[s:s+len(a)]+=a[:len(voice)-s]
    hop=SR//FPS
    for k in range(len(a)//hop):
        e=np.sqrt(np.mean(a[k*hop:(k+1)*hop]**2)); fi=int(t0*FPS)+k
        if fi<len(env[who]): env[who][fi]=e
for w in env:
    e=env[w]; mx=np.percentile(e[e>0],95) if (e>0).any() else 1; e=np.clip(e/mx,0,1.2)
    o=np.zeros_like(e); v=0
    for i,x in enumerate(e):
        v = v+(x-v)*(0.55 if x>v else 0.30); o[i]=v
    env[w]=o
def mweights(who,fi):
    e=env[who][fi]
    ws=np.clip((e-0.08)/0.35,0,1); ww=np.clip((e-0.45)/0.35,0,1)
    return {'':1-ws,'_slight':ws-ww,'_wide':ww}
# --- shots: (t0,t1, cam start (cx,cy,scale), cam end, dof)
SH=[(0,3.9,(960,550,1.0),(960,545,1.025),1.2),
    (3.9,9.0,(1500,470,1.78),(1500,470,1.78),4),
    (9.0,13.3,(598,425,2.2),(598,425,2.26),2.5),
    (13.3,15.5,(990,470,1.74),(990,470,1.74),4),
    (15.5,DUR,(960,550,1.04),(960,550,1.04),1.2)]
MX,MY=980,1050; VX,VY=1520,1000
def blinkt(fi,seed): 
    t=fi/FPS; ph=(t*0.27+seed)%1.0; return ph<0.035
def blink_w(fi,seed):
    t=fi/FPS; ph=((t*0.24+seed)%1.0)*1/0.24
    return float(np.clip(1-abs(ph-0.09)/0.07,0,1))
def state(fi):
    t=fi/FPS
    if t>=15.45: m={'happy':1.0}
    else:
        mw=mweights('m',fi); m={'front'+k:v for k,v in mw.items() if v>0.001}
        if mw['']>0.9: 
            b=blink_w(fi,0.3)
            if b>0: m={'front':1-b,'front_blink':b}
    if t>=7.5: v={'angry':1.0}
    else:
        vw=mweights('v',fi); v={'front'+k:x for k,x in vw.items() if x>0.001}
        if vw['']>0.9:
            b=blink_w(fi,0.71)
            if b>0: v={'front':1-b,'front_blink':b}
    return m,v
def place(canvas,char,name,x,y,t,phase,mx=1.0):
    items=list(name.items()); c,fx,h=char.img(items[0][0]); c=c*items[0][1]
    for k,wt in items[1:]:
        c2,_,_=char.img(k)
        if c2.shape==c.shape: c=c+c2*wt
    tot=sum(w for _,w in items); c=c/tot if tot>0 else c
    br=1+0.003*np.sin(2*np.pi*(t*0.22+phase))  # gentle breathing only
    sw=0.0
    M=cv2.getRotationMatrix2D((fx,h),sw,1.0); M[1,:]*=1; 
    # scale y for breathing about feet
    S=np.array([[1,0,0],[0,br,h*(1-br)]],np.float32)
    M3=np.vstack([M,[0,0,1]]); S3=np.vstack([S,[0,0,1]]); T=np.array([[1,0,x-fx],[0,1,y-h],[0,0,1]],np.float32)
    A=(T@M3@S3)[:2]
    return A,c
def render():
    p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r',str(FPS),'-i','-','-c:v','libx264','-preset','veryfast','-crf','17','-pix_fmt','yuv420p','v.mp4'],stdin=p_in) if False else subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r',str(FPS),'-i','-','-c:v','libx264','-preset','veryfast','-crf','17','-pix_fmt','yuv420p','v.mp4'],stdin=subprocess.PIPE)
    N=int(DUR*FPS); bgf=bg.astype(np.float32)
    blurred={}
    for fi in range(N):
        t=fi/FPS
        sh=[s for s in SH if s[0]<=t<s[1]][0]; u=(t-sh[0])/(sh[1]-sh[0]); u=u*u*(3-2*u)
        cx,cy,sc=[a+(b-a)*u for a,b in zip(sh[2],sh[3])]
        def cam(par):  # parallax: layer moves 'par' times camera offset
            s=1+(sc-1)*par
            ox=W/2-(cx*par+W/2*(1-par))*s; oy=H/2-(cy*par+H/2*(1-par))*s
            return np.array([[s,0,ox],[0,s,oy]],np.float32)
        dof=sh[4]
        key=(dof,)
        if key not in blurred: blurred[key]=cv2.GaussianBlur(bgf,(0,0),dof)
        # chart text added to bg (before blur in chart shot: draw sharp)
        nshow=0
        if t>=9.25: nshow=1
        if t>=9.85: nshow=2
        if t>=10.45: nshow=3
        b=blurred[key].copy()
        if nshow:
            L=CH[nshow].astype(np.float32); a=L[...,3:]/255
            if dof>2: L=cv2.GaussianBlur(L,(0,0),dof*0.3); a=L[...,3:]/255
            b=b*(1-a)+L[...,:3]*a
        frame=cv2.warpAffine(b,cam(0.88),(W,H),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_REFLECT)
        m,v=state(fi)
        Cm=cam(1.0); C3=np.vstack([Cm,[0,0,1]])
        for char,name,x,y,ph in [(mur,m,MX,MY,0.0),(val,v,VX,VY,0.5)]:
            A,c=place(None,char,name,x,y,t,ph)
            Af=(C3@np.vstack([A,[0,0,1]]))[:2]
            # contact shadow
            sx,sy=(Cm@np.array([x,y,1])); s=Cm[0,0]
            sh_img=np.zeros((H,W),np.float32); cv2.ellipse(sh_img,(int(sx),int(sy)),(int(120*s),int(22*s)),0,0,360,1.0,-1)
            sh_img=cv2.GaussianBlur(sh_img,(0,0),14*s)*0.45
            frame*= (1-sh_img[...,None])
            L=cv2.warpAffine(c,Af,(W,H),flags=cv2.INTER_LINEAR,borderValue=(0,0,0,0))
            a=L[...,3:]/255
            # light wrap: soften edges with background colour
            frame=frame*(1-a)+L[...,:3]*a
        # foreground pot in wide shots
        if sh[4]<2:
            Cf=cam(1.35); px,py=(Cf@np.array([170,1230,1])); s=Cf[0,0]
            pc=cv2.resize(pot,None,fx=s,fy=s).astype(np.float32); h,w=pc.shape[:2]; x0=int(px-w/2); y0=int(py-h)
            xa,ya=max(0,x0),max(0,y0); xb,yb=min(W,x0+w),min(H,y0+h)
            if xb>xa and yb>ya:
                pp=pc[ya-y0:yb-y0,xa-x0:xb-x0]; a=pp[...,3:]/255; frame[ya:yb,xa:xb]=frame[ya:yb,xa:xb]*(1-a)+pp[...,:3]*a
        # sun shaft glow + vignette
        frame=frame*VIG
        fade=min(1,t/0.5,(DUR-t)/0.6)
        frame=np.clip(frame*fade,0,255).astype(np.uint8)
        p.stdin.write(frame.tobytes())
    p.stdin.close(); p.wait()
yy,xx=np.mgrid[0:H,0:W]; r=np.sqrt(((xx-W/2)/(W/2))**2+((yy-H/2)/(H/2))**2); VIG=(1-0.28*np.clip(r-0.55,0,1)**1.5)[...,None].astype(np.float32)
render()
# audio
amb,_=sf.read('/home/claude/ep3/en2_48.wav'); amb=amb[int(64.4*SR):int(67.1*SR)].mean(1)
bed=np.resize(amb,len(voice))*0.25
t=np.arange(int(0.5*SR))/SR; boing=np.sin(2*np.pi*(220+180*np.exp(-t*6))*t*(1+0.2*np.sin(2*np.pi*12*t)))*np.exp(-t*5)*0.35
mix=voice+bed; s=int(16.0*SR); mix[s:s+len(boing)]+=boing
mix=np.clip(mix,-0.98,0.98); sf.write('a.wav',np.stack([mix,mix],1),SR)
subprocess.run(['ffmpeg','-v','error','-y','-i','v.mp4','-i','a.wav','-map','0:v','-map','1:a','-c:v','copy','-c:a','aac','-b:a','192k','-shortest','test.mp4'])
print('done')
