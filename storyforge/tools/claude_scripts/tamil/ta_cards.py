import sys, math, subprocess, numpy as np, cairocffi as cairo, soundfile as sf
sys.path.insert(0,'/home/claude/ep1'); sys.path.insert(0,'/home/claude/tamil')
import art, sfx as X, score as M, script_ta
from PIL import Image, ImageDraw, ImageFont, ImageFilter
W,H,FPS=1920,1080,30
def font(path,size): return ImageFont.truetype(path,size,layout_engine=ImageFont.Layout.RAQM)
AR='/home/claude/tamil/fonts/Arima.ttf'; MK='/home/claude/tamil/fonts/MuktaMalar-Bold.ttf'
def text_layer(txt,path,size,gold=True,var=b'Bold',col=(245,235,215)):
    f=font(path,size)
    try: f.set_variation_by_name(var)
    except Exception: pass
    bb=f.getbbox(txt); w,h=bb[2]-bb[0]+80,bb[3]-bb[1]+80
    m=Image.new('L',(w,h),0); ImageDraw.Draw(m).text((40-bb[0],40-bb[1]),txt,font=f,fill=255)
    if gold:
        g=Image.new('RGBA',(w,h)); gd=ImageDraw.Draw(g)
        for y in range(h): t=y/h; gd.line([(0,y),(w,y)],fill=(255,int(238-80*t),int(160-120*t),255))
    else: g=Image.new('RGBA',(w,h),col+(255,))
    out=Image.new('RGBA',(w,h),(0,0,0,0)); out.paste(g,(0,0),m)
    sh=Image.new('RGBA',(w,h),(0,0,0,0)); sh.paste((20,10,0,230),(0,0),m.filter(ImageFilter.MaxFilter(5)))
    gl=Image.new('RGBA',(w,h),(0,0,0,0)); gl.paste((255,180,60,130),(0,0),m.filter(ImageFilter.GaussianBlur(12)))
    L=Image.alpha_composite(Image.alpha_composite(gl,sh),out)
    return np.array(L)  # RGBA
def paste(a,L,cx,cy,alpha):
    if alpha<=0: return
    h,w=L.shape[:2]; x0=int(cx-w/2); y0=int(cy-h/2)
    sub=a[y0:y0+h,x0:x0+w]; al=(L[...,3:4].astype(np.float32)/255)*alpha
    rgb=L[...,[2,1,0]].astype(np.float32)  # to BGR
    sub[...,:3]=(sub[...,:3]*(1-al)+rgb*al).astype(np.uint8)
def bg(c,t):
    g=cairo.RadialGradient(W/2,H*0.45,50,W/2,H*0.45,1200); g.add_color_stop_rgb(0,0.07,0.08,0.12); g.add_color_stop_rgb(1,0.01,0.01,0.03); c.set_source(g); c.paint()
    for i in range(70):
        rr=np.random.default_rng(i); ph=(t*0.08+rr.random())%1; x=rr.uniform(0,W)+math.sin(t+i)*20; y=H-ph*H*1.1
        art.glow(c,x,y,10,(1,0.8,0.35),0.6*math.sin(ph*math.pi))
def encode(name,D,draw,audio):
    p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgra','-s',f'{W}x{H}','-r',str(FPS),'-i','-','-c:v','libx264','-preset','veryfast','-crf','18','-pix_fmt','yuv420p',f'/tmp/{name}_v.mp4'],stdin=subprocess.PIPE)
    for i in range(int(D*FPS)):
        t=i/FPS; s=cairo.ImageSurface(cairo.FORMAT_ARGB32,W,H); c=cairo.Context(s); a=np.ndarray((H,W,4),np.uint8,s.get_data())
        draw(c,a,t,s); f=min(1,t/0.5,(D-t)/0.6)
        if f<1: a[...,:3]=(a[...,:3]*max(0,f)).astype(np.uint8)
        p.stdin.write(a.tobytes())
    p.stdin.close(); p.wait()
    sf.write(f'/tmp/{name}_a.wav',np.stack([audio,audio],1),X.SR)
    subprocess.run(['ffmpeg','-v','error','-y','-i',f'/tmp/{name}_v.mp4','-i',f'/tmp/{name}_a.wav','-c:v','copy','-c:a','aac','-b:a','192k','-shortest',f'/tmp/{name}.mp4'],check=True)
def mk_audio(D,parts):
    n=int(D*X.SR); a=np.zeros(n)
    for t,x,g in parts: i=int(t*X.SR); m=min(len(x),n-i); a[i:i+m]+=x[:m]*g
    return a/np.abs(a).max()*0.8
if __name__=='__main__':
    # ---- title card
    ep,ti,sub=script_ta.TITLE
    L1=text_layer(ep,MK,44,gold=True); L2=text_layer(ti,AR,150); L3=text_layer(sub,MK,52,gold=False)
    def d_title(c,a,t,s):
        bg(c,t); a1=min(1,t/0.8); art.seed(c,W/2,300,22,t,sym=a1)
        a2=min(1,max(0,(t-0.9)/0.8)); Lw=520*a2; c.set_source_rgba(0.85,0.65,0.25,0.8); c.set_line_width(2); c.move_to(W/2-Lw,660); c.line_to(W/2+Lw,660); c.stroke()
        s.flush(); paste(a,L1,W/2,430,a1); paste(a,L2,W/2,560,a1); paste(a,L3,W/2,735,a2); s.mark_dirty()
    encode('ta_title',5.0,d_title,mk_audio(5.0,[(0,M.fade(M.drone(5.0),0.8,1.0),0.8),(0,M.fade(M.glass(5.0),1,1),0.6),(0.05,M.hit(),0.55),(0.9,X.sparkle(1.5),0.5)]))
    # ---- intro with logo
    logo=np.array(Image.open('/mnt/user-data/outputs/Golden Seed Stories Tamil - channel logo.png').convert('RGBA'))
    import cv2; hh,ww=logo.shape[:2]; mask=np.zeros((hh,ww),np.uint8); cv2.circle(mask,(ww//2,hh//2),int(ww*0.49),255,-1); logo[...,3]=cv2.GaussianBlur(mask,(0,0),8)
    def d_intro(c,a,t,s):
        bg(c,t); q=min(1,t/1.6); e=q*q*(3-2*q); sc=(0.55+0.15*e)*1024/logo.shape[1]
        art.glow(c,W/2,H/2,int(300+250*e),(1,0.75,0.3),0.45*e)
        s.flush(); L=cv2.resize(logo,None,fx=sc,fy=sc,interpolation=cv2.INTER_AREA); paste(a,L,W/2,H/2-20,e); s.mark_dirty()
    encode('ta_intro',6.0,d_intro,mk_audio(6.0,[(0,M.fade(M.drone(6.0),1.0,1.2),0.8),(0.2,X.whoosh(1.4),0.5),(1.5,M.hit(),0.7),(1.6,X.sparkle(2.0),0.6),(0,M.fade(M.glass(6.0),1.5,1.2),0.5)]))
    # ---- outro
    O1=text_layer('பார்த்ததுக்கு நன்றி!',AR,96); O2=text_layer('அடுத்த எபிசோட்',MK,40,gold=False,col=(240,210,140)); O3=text_layer('இன்னும் கதைகள்',MK,40,gold=False,col=(240,210,140)); O4=text_layer('சப்ஸ்கிரைப் பண்ணுங்க',MK,40)
    O5=text_layer('ஒவ்வொரு வாரமும் ஒரு புது மர்மக் கதை',MK,32,gold=False,col=(200,190,175))
    small=cv2.resize(logo,None,fx=0.2*1024/logo.shape[1],fy=0.2*1024/logo.shape[1],interpolation=cv2.INTER_AREA)
    def d_outro(c,a,t,s):
        bg(c,t); e=min(1,t/1.0)
        c.set_source_rgba(0.85,0.65,0.25,0.9*e); c.set_line_width(4)
        for x0 in (150,1290):
            c.rectangle(x0,420,480,270); c.stroke()
        c.arc(W/2,560,150,0,2*math.pi); c.stroke()
        s.flush(); paste(a,small,W/2,140,e); paste(a,O1,W/2,300,e); paste(a,O2,390,380,e); paste(a,O3,1530,380,e); paste(a,O4,W/2,770,e); paste(a,O5,W/2,840,e); s.mark_dirty()
    encode('ta_outro',20.0,d_outro,mk_audio(20.0,[(0,M.fade(M.drone(20.0),1.5,2.0),0.7),(0,M.fade(M.glass(20.0),2.0,2.0),0.5),(0,M.fade(M.musicbox(20.0),1.0,2.0),0.6)]))
    for n,tt in (('ta_title',3.0),('ta_intro',3.0),('ta_outro',5.0)):
        subprocess.run(['ffmpeg','-v','error','-y','-ss',str(tt),'-i',f'/tmp/{n}.mp4','-frames:v','1','-vf','scale=640:-1',f'/tmp/{n}.png'])
    print('ok')
    