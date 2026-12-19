import sys, math, subprocess, numpy as np, cv2, cairocffi as cairo
from PIL import Image, ImageDraw, ImageFont, ImageFilter
W,H,FPS=1920,1080,30
BG=np.array([14,26,31],np.float32)
GOLD=(232,181,69); CREAM=(240,234,220); GREY=(170,182,178)
AR='/home/claude/tamil/fonts/Arima.ttf'; MB='/home/claude/tamil/fonts/MuktaMalar-Bold.ttf'; MR='/home/claude/tamil/fonts/MuktaMalar-Regular.ttf'
# ---------- emblem (tree) from the Tamil logo, without its circle lines
L=np.array(Image.open('/mnt/user-data/uploads/f1946f68-image.png').convert('RGB')).astype(np.float32)
yy,xx=np.mgrid[0:800,0:800]; inside=np.hypot(xx-400,yy-340)<180
diff=np.clip((L-BG).max(2),0,None); a=np.clip(diff/70,0,1)*inside
rgb=np.where(a[...,None]>0,BG+(L-BG)/np.maximum(a[...,None],1e-3),0); rgb=np.clip(rgb,0,255)
EMB=np.dstack([rgb,a*255]).astype(np.uint8)[140:540,200:600]   # 400x400, circle centre at (200,200), seed at (200,350)
def emblem(scale): return cv2.resize(EMB,None,fx=scale,fy=scale,interpolation=cv2.INTER_AREA)
# ---------- text layers
def tlayer(txt,path,size,col,var=None,glow=True):
    f=ImageFont.truetype(path,size,layout_engine=ImageFont.Layout.RAQM)
    if var:
        try: f.set_variation_by_name(var)
        except Exception: pass
    bb=f.getbbox(txt); w,h=bb[2]-bb[0]+60,bb[3]-bb[1]+60
    m=Image.new('L',(w,h),0); ImageDraw.Draw(m).text((30-bb[0],30-bb[1]),txt,font=f,fill=255)
    out=Image.new('RGBA',(w,h),(0,0,0,0)); out.paste(col+(255,),(0,0),m)
    if glow:
        g=Image.new('RGBA',(w,h),(0,0,0,0)); g.paste(col+(90,),(0,0),m.filter(ImageFilter.GaussianBlur(9))); out=Image.alpha_composite(g,out)
    return np.array(out)
def paste(fr,Lr,cx,cy,alpha=1.0,scale=1.0,blur=0):
    if alpha<=0.01: return
    if scale!=1.0: Lr=cv2.resize(Lr,None,fx=scale,fy=scale,interpolation=cv2.INTER_AREA if scale<1 else cv2.INTER_LINEAR)
    if blur>0.3: Lr=cv2.GaussianBlur(Lr,(0,0),blur)
    h,w=Lr.shape[:2]; x0=int(round(cx-w/2)); y0=int(round(cy-h/2))
    X0,Y0,X1,Y1=max(0,x0),max(0,y0),min(W,x0+w),min(H,y0+h)
    if X1<=X0 or Y1<=Y0: return
    s=Lr[Y0-y0:Y1-y0,X0-x0:X1-x0].astype(np.float32); al=s[...,3:4]/255*alpha
    sub=fr[Y0:Y1,X0:X1].astype(np.float32); fr[Y0:Y1,X0:X1]=(sub*(1-al)+s[...,[2,1,0]]*al).astype(np.uint8)
def ease(x): x=min(1,max(0,x)); return x*x*(3-2*x)
def eout(x): x=min(1,max(0,x)); return 1-(1-x)**3
# ---------- background (static plate + moving fog/particles)
def make_plate():
    s=cairo.ImageSurface(cairo.FORMAT_ARGB32,W,H); c=cairo.Context(s)
    g=cairo.LinearGradient(0,0,0,H); g.add_color_stop_rgb(0,0.045,0.08,0.10); g.add_color_stop_rgb(0.6,0.06,0.10,0.12); g.add_color_stop_rgb(1,0.07,0.11,0.12); c.set_source(g); c.paint()
    R=np.random.default_rng(2)
    for i in range(160):
        c.set_source_rgba(0.8,0.85,0.9,R.uniform(0.15,0.5)); c.arc(R.uniform(0,W),R.uniform(0,H*0.6),R.uniform(0.6,1.4),0,6.3); c.fill()
    for side in (0,1):
        for k in range(16):
            x=(R.uniform(0,460) if side==0 else W-R.uniform(0,460)); hgt=R.uniform(260,520); w=R.uniform(14,34); base=R.uniform(700,860)
            c.set_source_rgba(0.12,0.2,0.22,R.uniform(0.15,0.35)); c.move_to(x,base-hgt); c.line_to(x-w,base); c.line_to(x+w,base); c.close_path(); c.fill()
    a=np.ndarray((H,W,4),np.uint8,s.get_data())[...,:3].copy(); return a
PLATE=make_plate()
def fog_layer(t):
    f=np.zeros((H//4,W//4),np.float32)
    for k in range(7):
        R=np.random.default_rng(k+20); y=R.uniform(150,260); x=(R.uniform(0,W//4)+t*R.uniform(3,7)*(1 if k%2 else -1))%(W//4+300)-150
        cv2.ellipse(f,(int(x),int(y)),(int(R.uniform(90,170)),int(R.uniform(14,26))),0,0,360,float(R.uniform(0.08,0.16)),-1)
    f=cv2.GaussianBlur(f,(0,0),14); return cv2.resize(f,(W,H))
def particles(fr,t,n=40,leaves=False,seed=5):
    R=np.random.default_rng(seed)
    for i in range(n):
        x0=R.uniform(0,W); y0=R.uniform(0,H); sp=R.uniform(10,30); ph=R.uniform(0,6.28)
        if leaves:
            y=(y0+t*sp*2.2)%H; x=x0+math.sin(t*0.8+ph)*30; r=R.uniform(3,5)
            cv2.ellipse(fr,(int(x),int(y)),(int(r*1.8),int(r)),(t*60+ph*50)%360,0,360,(45,130,170),-1,cv2.LINE_AA)
        else:
            y=(y0-t*sp)%H; x=x0+math.sin(t*0.6+ph)*14; b=0.5+0.5*math.sin(t*2+ph)
            cv2.circle(fr,(int(x),int(y)),2,(int(70+40*b),int(150+50*b),int(190+40*b)),-1,cv2.LINE_AA)
def base_frame(t,leaves=False):
    fr=PLATE.astype(np.float32); f=fog_layer(t)[...,None]; fr=fr*(1-f)+np.array([60,80,85],np.float32)*f
    fr=fr.astype(np.uint8); particles(fr,t,leaves=leaves); return fr
def glow_dot(fr,cx,cy,r,col,a):
    s=int(r*2); g=np.zeros((s*2,s*2),np.float32); cv2.circle(g,(s,s),int(r),1.0,-1); g=cv2.GaussianBlur(g,(0,0),r*0.5)*a
    x0,y0=int(cx-s),int(cy-s); X0,Y0,X1,Y1=max(0,x0),max(0,y0),min(W,x0+2*s),min(H,y0+2*s)
    if X1<=X0 or Y1<=Y0: return
    gg=g[Y0-y0:Y1-y0,X0-x0:X1-x0][...,None]; sub=fr[Y0:Y1,X0:X1].astype(np.float32)
    fr[Y0:Y1,X0:X1]=np.clip(sub+gg*np.array(col[::-1],np.float32),0,255).astype(np.uint8)
def circle_draw(fr,cx,cy,r,prog,col=GOLD,th=4,dotted_a=0.0):
    if prog>0:
        cv2.ellipse(fr,(cx,cy),(r,r),90,0,360*prog,col[::-1],th,cv2.LINE_AA)
    if dotted_a>0:
        ov=fr.copy()
        for k in range(120):
            ang=k*2*math.pi/120; cv2.circle(ov,(int(cx+math.cos(ang)*(r-16)),int(cy+math.sin(ang)*(r-16))),1,col[::-1],-1,cv2.LINE_AA)
        fr[:]=cv2.addWeighted(ov,dotted_a,fr,1-dotted_a,0)
def emblem_reveal(fr,cx,cy,scale,prog,alpha=1.0):
    E=emblem(scale).copy(); h=E.shape[0]; seed_y=int(350*scale)
    # reveal from the seed upwards with a soft edge
    edge=seed_y+30*scale-(seed_y+30*scale)*prog
    ys=np.arange(h)[:,None]; m=np.clip((ys-edge)/(25*scale)+0.0,0,1)
    xs=np.arange(E.shape[1])[None,:]; d=np.hypot(xs-200*scale,ys-seed_y)
    m=np.maximum(m,np.clip((30*scale-d)/(10*scale),0,1))  # the seed is always shown
    E[...,3]=(E[...,3]*m).astype(np.uint8)
    paste(fr,E,cx,cy,alpha)
def encode(out,D,draw,audio_src):
    p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s',f'{W}x{H}','-r',str(FPS),'-i','-','-i',audio_src,'-map','0:v','-map','1:a','-c:v','libx264','-preset','veryfast','-crf','17','-pix_fmt','yuv420p','-c:a','aac','-b:a','192k','-shortest',out],stdin=subprocess.PIPE)
    for i in range(int(round(D*FPS))): p.stdin.write(draw(i/FPS).tobytes())
    p.stdin.close(); p.wait()
