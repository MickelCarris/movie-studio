import cairo, math, numpy as np, cv2, sys
exec(open('sample.py').read().split('# ---- brass oil lamp ----')[0])  # reuse scene up to lamp
lx=300; floor=655
def brass(x0,x1,dark=0):
    g=cairo.LinearGradient(x0,0,x1,0)
    k=1-dark
    for o,(r,gg,b) in ((0,(.36,.22,.05)),(.12,(.62,.42,.12)),(.24,(1,.9,.55)),(.32,(.95,.74,.3)),(.55,(.72,.5,.16)),(.8,(.45,.28,.07)),(.93,(.6,.42,.15)),(1,(.3,.18,.04))):
        g.add_color_stop_rgb(o,r*k,gg*k,b*k)
    return g
def disc(cx,cy,rx,ry,top=True):
    # a turned brass ring: side band + elliptical top
    cc.save(); cc.translate(cx,cy); cc.scale(1,ry/rx); cc.arc(0,0,rx,0,math.pi*2); cc.restore()
    cc.set_source(brass(cx-rx,cx+rx)); cc.fill()
    if top:
        cc.save(); cc.translate(cx,cy-ry*.15); cc.scale(1,ry/rx*.8); cc.arc(0,0,rx*.92,0,math.pi*2); cc.restore()
        g=cairo.LinearGradient(cx-rx,0,cx+rx,0); g.add_color_stop_rgb(0,.7,.5,.18); g.add_color_stop_rgb(.35,1,.92,.62); g.add_color_stop_rgb(1,.5,.32,.08)
        cc.set_source(g); cc.fill()
def band(cx,y0,y1,w0,w1):
    cc.move_to(cx-w0,y0); cc.line_to(cx+w0,y0); cc.line_to(cx+w1,y1); cc.line_to(cx-w1,y1); cc.close_path()
    cc.set_source(brass(cx-max(w0,w1),cx+max(w0,w1))); cc.fill()
# base: three stepped tiers
band(lx,floor-8,floor,62,64); disc(lx,floor-8,62,12)
band(lx,floor-22,floor-10,48,52); disc(lx,floor-22,48,9)
band(lx,floor-34,floor-24,34,40); disc(lx,floor-34,34,7)
# stem with turned knobs
y=floor-34
band(lx,y-150,y,7,11)
for ky,kr in ((y-30,16),(y-75,13),(y-118,15)):
    cc.save(); cc.translate(lx,ky); cc.scale(1,.55); cc.arc(0,0,kr,0,7); cc.restore(); cc.set_source(brass(lx-kr,lx+kr)); cc.fill()
    cc.save(); cc.translate(lx,ky-3); cc.scale(1,.22); cc.arc(0,0,kr*.8,0,7); cc.restore(); cc.set_source_rgba(1,.95,.7,.35); cc.fill()
top=y-150
# oil bowl (agal) with 5 spouts
bw=58
cc.move_to(lx-bw,top-6); cc.curve_to(lx-bw+6,top+26,lx+bw-6,top+26,lx+bw,top-6); cc.close_path(); cc.set_source(brass(lx-bw,lx+bw)); cc.fill()
import math as _m
wick=[(_m.radians(d)) for d in (180,140,90,40,0)]
for th in wick:
    sx=lx+_m.cos(th)*bw*1.02; sy=top-6-_m.sin(th)*bw*.2*-1
    if abs(_m.cos(th))>.9:
        cc.move_to(sx-7*_m.copysign(1,_m.cos(th))*-1,sy+2); cc.line_to(sx+_m.copysign(12,_m.cos(th)),sy-6); cc.line_to(sx,sy-3); cc.close_path(); cc.set_source(brass(sx-8,sx+8,.1)); cc.fill()
cc.save(); cc.translate(lx,top-6); cc.scale(1,.2); cc.arc(0,0,bw,0,7); cc.restore(); cc.set_source(brass(lx-bw,lx+bw)); cc.fill()
cc.save(); cc.translate(lx,top-6); cc.scale(1,.16); cc.arc(0,0,bw*.85,0,7); cc.restore()
g=cairo.LinearGradient(0,top-12,0,top); g.add_color_stop_rgb(0,.35,.22,.05); g.add_color_stop_rgb(1,.55,.40,.10); cc.set_source(g); cc.fill()  # oil
# finial: small stem + bud + peacock-like crest
band(lx,top-50,top-8,4,6)
cc.save(); cc.translate(lx,top-58); cc.scale(.8,1); cc.arc(0,0,11,0,7); cc.restore(); cc.set_source(brass(lx-10,lx+10)); cc.fill()
cc.move_to(lx,top-68); cc.curve_to(lx+18,top-90,lx+8,top-110,lx-4,top-112); cc.curve_to(lx+6,top-96,lx-2,top-82,lx-6,top-68); cc.close_path(); cc.set_source(brass(lx-8,lx+18)); cc.fill()
# flames
flames=[]
for th in wick:
    side=abs(_m.cos(th))>.9
    fx=lx+_m.cos(th)*bw*(1.02 if not side else 1.02)+(_m.copysign(12,_m.cos(th)) if side else 0)
    fy=(top-6-_m.sin(th)*-bw*.2)-(8 if side else 3)
    flames.append((fx,fy-11))
    cc.move_to(fx,fy); cc.curve_to(fx-6,fy-8,fx-3,fy-20,fx+1,fy-30); cc.curve_to(fx+3,fy-20,fx+6,fy-8,fx,fy); cc.close_path()
    g=cairo.LinearGradient(0,fy-30,0,fy); g.add_color_stop_rgb(0,1,.6,.12); g.add_color_stop_rgb(.55,1,.93,.6); g.add_color_stop_rgb(.9,1,1,.92); g.add_color_stop_rgb(1,.45,.55,1); cc.set_source(g); cc.fill()
# lamp shadow on floor + contact (replace earlier small lamp shadow region)
# composite (same as sample)
b=arr(base).astype(np.float32)
b[:,:,:3]*= (1-shadow[:,:,None]*0.62)
ls=np.zeros((H,W),np.float32); cv2.ellipse(ls,(lx+70,floor-2),(110,16),0,0,360,1,-1); ls=cv2.GaussianBlur(ls,(0,0),10)
b[:,:,:3]*=(1-ls[:,:,None]*0.45)
o=arr(ch).astype(np.float32); a=o[:,:,3:4]/255
b[:,:,:3]=b[:,:,:3]*(1-a)+o[:,:,:3]
glow=np.zeros((H,W),np.float32)
for fx,fy in flames: cv2.circle(glow,(int(fx),int(fy)),5,1,-1)
small=cv2.GaussianBlur(glow,(0,0),8)*5; wide=cv2.GaussianBlur(glow,(0,0),90)*160
col=np.array([70,160,255],np.float32)
b[:,:,:3]+=(small[:,:,None]*1.0+wide[:,:,None]*0.5)*col[None,None,:]*0.6
yy,xx=np.mgrid[0:H,0:W]; v=1-0.35*(((xx-W/2)/(W/2))**2+((yy-H/2)/(H/2))**2)
b[:,:,:3]*=v[:,:,None]
cv2.imwrite('/home/claude/style/sample2.png',np.clip(b[:,:,:3],0,255).astype(np.uint8))
