import sys, math, subprocess, numpy as np, cairocffi as cairo, soundfile as sf
sys.path.insert(0,'/home/claude/ep1')
import art, sfx as X, score as M
W,H,FPS,D=1920,1080,30,5.0
def spaced(c,txt,cx,y,size,font,space,slant=cairo.FONT_SLANT_NORMAL,weight=cairo.FONT_WEIGHT_NORMAL):
    c.select_font_face(font,slant,weight); c.set_font_size(size)
    ws=[c.text_extents(ch)[4] for ch in txt]; tot=sum(ws)+space*(len(txt)-1); x=cx-tot/2
    for ch,w in zip(txt,ws): c.move_to(x,y); c.text_path(ch); x+=w+space
def frame(t):
    s=cairo.ImageSurface(cairo.FORMAT_ARGB32,W,H); c=cairo.Context(s)
    g=cairo.RadialGradient(W/2,H*0.45,50,W/2,H*0.45,1200); g.add_color_stop_rgb(0,0.07,0.08,0.12); g.add_color_stop_rgb(1,0.01,0.01,0.03); c.set_source(g); c.paint()
    for i in range(70):
        rr=np.random.default_rng(i); ph=(t*0.08+rr.random())%1; x=rr.uniform(0,W)+math.sin(t+i)*20; y=H-ph*H*1.1
        art.glow(c,x,y,10,(1,0.8,0.35),0.6*math.sin(ph*math.pi))
    a1=min(1,t/0.8)
    art.seed(c,W/2,300,22,t,sym=a1)
    gr=cairo.LinearGradient(0,470,0,600); gr.add_color_stop_rgba(0,1,0.92,0.6,a1); gr.add_color_stop_rgba(0.5,0.95,0.72,0.25,a1); gr.add_color_stop_rgba(1,0.75,0.5,0.12,a1)
    c.set_source_rgba(0.75,0.55,0.15,0.9*a1); spaced(c,'EPISODE 1',W/2,440,40,'Cardo',14); c.fill()
    spaced(c,'THE GOLDEN SEED',W/2,590,128,'Cardo',18,weight=cairo.FONT_WEIGHT_BOLD)
    c.save(); c.set_source_rgba(1,0.75,0.25,0.35*a1); c.set_line_width(10); c.stroke_preserve(); c.restore(); c.set_source(gr); c.fill()
    a2=min(1,max(0,(t-0.9)/0.8)); L=520*a2
    c.set_source_rgba(0.85,0.65,0.25,0.8); c.set_line_width(2); c.move_to(W/2-L,640); c.line_to(W/2+L,640); c.stroke()
    c.set_source_rgba(0.95,0.9,0.8,a2); spaced(c,'Never Plant After Sunset',W/2,720,56,'Cardo',3,slant=cairo.FONT_SLANT_ITALIC); c.fill()
    f=min(1,t/0.5,(D-t)/0.6)
    if f<1: c.set_source_rgba(0,0,0,1-max(0,f)); c.paint()
    return np.ndarray((H,W,4),np.uint8,s.get_data())
p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgra','-s',f'{W}x{H}','-r',str(FPS),'-i','-','-c:v','libx264','-preset','veryfast','-crf','18','-pix_fmt','yuv420p','/tmp/title_v.mp4'],stdin=subprocess.PIPE)
for i in range(int(D*FPS)): p.stdin.write(frame(i/FPS).tobytes())
p.stdin.close(); p.wait()
SR=X.SR; n=int(D*SR); a=np.zeros(n)
def put(t,x,g): i=int(t*SR); m=min(len(x),n-i); a[i:i+m]+=x[:m]*g
put(0,M.fade(M.drone(D),0.8,1.0),0.8); put(0,M.fade(M.glass(D),1.0,1.0),0.6); put(0.05,M.hit(),0.55); put(0.9,X.sparkle(1.5),0.5)
a=a/np.abs(a).max()*0.8; sf.write('/tmp/title_a.wav',np.stack([a,a],1),SR)
frame(2.5); cairo.ImageSurface.create_for_data(memoryview(frame(3.0).copy().reshape(-1)),cairo.FORMAT_ARGB32,W,H).write_to_png('/tmp/title_still.png')
