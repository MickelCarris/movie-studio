import cairo, math, numpy as np, cv2, random
W,H=1280,720
random.seed(3)
def surf(): 
    s=cairo.ImageSurface(cairo.FORMAT_ARGB32,W,H); return s,cairo.Context(s)
def arr(s):
    a=np.ndarray((H,W,4),np.uint8,s.get_data()).copy(); return a
base,c=surf()
# wall
g=cairo.LinearGradient(0,0,0,470); g.add_color_stop_rgb(0,.72,.55,.40); g.add_color_stop_rgb(1,.86,.70,.52)
c.rectangle(0,0,W,470); c.set_source(g); c.fill()
# window light patch on wall
g=cairo.RadialGradient(260,200,20,260,200,520); g.add_color_stop_rgba(0,1,.93,.75,.55); g.add_color_stop_rgba(1,1,.9,.7,0)
c.rectangle(0,0,W,470); c.set_source(g); c.fill()
# plaster texture
for i in range(2500):
    x,y=random.uniform(0,W),random.uniform(0,470); r=random.uniform(1,4)
    c.arc(x,y,r,0,7); c.set_source_rgba(.3,.18,.1,random.uniform(.02,.06)); c.fill()
# skirting shadow line
g=cairo.LinearGradient(0,440,0,475); g.add_color_stop_rgba(0,0,0,0,0); g.add_color_stop_rgba(1,.15,.07,.03,.45)
c.rectangle(0,440,W,35); c.set_source(g); c.fill()
# floor (red oxide floor)
g=cairo.LinearGradient(0,470,0,H); g.add_color_stop_rgb(0,.55,.24,.17); g.add_color_stop_rgb(1,.36,.14,.10)
c.rectangle(0,470,W,H-470); c.set_source(g); c.fill()
g=cairo.RadialGradient(420,560,10,420,560,600); g.add_color_stop_rgba(0,1,.85,.65,.30); g.add_color_stop_rgba(1,1,.8,.6,0)
c.rectangle(0,470,W,H-470); c.set_source(g); c.fill()
# floor sheen streaks
for i in range(14):
    y=480+i*18+random.uniform(-4,4)
    c.move_to(0,y); c.line_to(W,y+random.uniform(-6,6)); c.set_line_width(1); c.set_source_rgba(1,.9,.8,.05); c.stroke()

# ---- soft cast shadows (drawn on own layer, blurred) ----
sh,sc=surf()
sc.set_source_rgba(0,0,0,1)
# chair shadow thrown to the right (light from upper left)
def quad(ctx,pts):
    ctx.move_to(*pts[0]); [ctx.line_to(*p) for p in pts[1:]]; ctx.close_path(); ctx.fill()
quad(sc,[(612,650),(805,650),(960,575),(770,575)])          # seat shadow
for (x0,y0) in [(612,650),(790,650),(560,600),(731,600)]:
    quad(sc,[(x0,y0),(x0+12,y0),(x0+150,y0-60),(x0+138,y0-60)])
quad(sc,[(560,600),(745,600),(990,470),(820,470)])          # back shadow
# pot shadow
sc.save(); sc.translate(1040,640); sc.scale(1.6,.35); sc.arc(40,0,70,0,7); sc.restore(); sc.fill()
# lamp shadow
pass
sa=arr(sh)[:,:,3]
sa=cv2.GaussianBlur(sa,(0,0),9)
contact=np.zeros_like(sa)
cv2.ellipse(contact,(1040,640),(75,14),0,0,360,255,-1); cv2.ellipse(contact,(300,655),(64,10),0,0,360,255,-1)
for x,y in ((619,650),(797,650),(567,600),(738,600)): cv2.ellipse(contact,(x,y),(12,5),0,0,360,255,-1)
contact=cv2.GaussianBlur(contact,(0,0),3)
shadow=np.maximum(sa*0.42,contact*0.7).astype(np.float32)/255

# ---- chair (teak), 3/4 view ----
ch,cc=surf()
def wood(ctx,x0,y0,x1,y1,light,dark):
    g=cairo.LinearGradient(x0,y0,x1,y1); g.add_color_stop_rgb(0,*light); g.add_color_stop_rgb(1,*dark); return g
L=(.62,.36,.18); M=(.45,.24,.11); D=(.26,.13,.06); DD=(.16,.08,.04)
def grain(ctx,pts,n=10,a=.10):
    ctx.save(); ctx.move_to(*pts[0]); [ctx.line_to(*p) for p in pts[1:]]; ctx.close_path(); ctx.clip()
    xs=[p[0] for p in pts]; ys=[p[1] for p in pts]
    for i in range(n*3):
        y=random.uniform(min(ys),max(ys)); x=min(xs)
        ctx.move_to(x,y)
        ctx.curve_to(x+(max(xs)-x)*.3,y+random.uniform(-5,5),x+(max(xs)-x)*.7,y+random.uniform(-5,5),max(xs),y+random.uniform(-3,3))
        ctx.set_line_width(random.uniform(.6,1.6)); ctx.set_source_rgba(.12,.05,.02,a); ctx.stroke()
    ctx.restore()
def leg(ctx,x,ytop,ybot,w=14):
    # round leg: lit left edge, dark right, specular stripe
    g=cairo.LinearGradient(x,0,x+w,0)
    g.add_color_stop_rgb(0,*M); g.add_color_stop_rgb(.22,.78,.5,.28); g.add_color_stop_rgb(.4,*L); g.add_color_stop_rgb(1,*DD)
    ctx.rectangle(x,ytop,w,ybot-ytop); ctx.set_source(g); ctx.fill()
# back legs (behind seat)
leg(cc,560,330,600); leg(cc,731,330,600)
# back rails + slats
for y,hh in ((340,26),(420,14)):
    pts=[(560,y),(745,y),(745,y+hh),(560,y+hh)]
    cc.move_to(*pts[0]); [cc.line_to(*p) for p in pts[1:]]; cc.close_path()
    cc.set_source(wood(cc,0,y,0,y+hh,(.7,.42,.22),D)); cc.fill(); grain(cc,pts,3)
for i in range(4):
    x=592+i*38
    cc.rectangle(x,366,10,54); cc.set_source(wood(cc,x,0,x+10,0,(.66,.4,.2),D)); cc.fill()
# seat top (lit), seat front edge, seat side edge (shaded)
top=[(560,505),(745,505),(805,560),(620,560)]
cc.move_to(*top[0]); [cc.line_to(*p) for p in top[1:]]; cc.close_path()
g=cairo.LinearGradient(560,505,805,560); g.add_color_stop_rgb(0,.80,.52,.30); g.add_color_stop_rgb(1,.52,.28,.13); cc.set_source(g); cc.fill()
grain(cc,top,8,.13)
# cane weave hint on seat
cc.save(); cc.move_to(*top[0]); [cc.line_to(*p) for p in top[1:]]; cc.close_path(); cc.clip()
for k in range(-20,40):
    cc.move_to(560+k*12,505); cc.line_to(620+k*12,560); cc.set_source_rgba(1,.9,.7,.06); cc.set_line_width(2); cc.stroke()
cc.restore()
front=[(560,505),(620,560),(620,578),(560,522)]
cc.move_to(*front[0]); [cc.line_to(*p) for p in front[1:]]; cc.close_path(); cc.set_source(wood(cc,0,505,0,578,M,D)); cc.fill()
side=[(620,560),(805,560),(805,578),(620,578)]
cc.move_to(*side[0]); [cc.line_to(*p) for p in side[1:]]; cc.close_path(); cc.set_source(wood(cc,0,560,0,578,(.5,.27,.12),DD)); cc.fill()
# lit edge highlight
cc.move_to(560,505); cc.line_to(745,505); cc.set_source_rgba(1,.9,.7,.55); cc.set_line_width(1.5); cc.stroke()
cc.move_to(560,505); cc.line_to(620,560); cc.set_source_rgba(1,.85,.6,.35); cc.stroke()
# front legs
leg(cc,612,570,650,15); leg(cc,790,570,650,15)
# stretcher
cc.rectangle(625,618,168,8); cc.set_source(wood(cc,0,610,0,618,(.6,.35,.18),DD)); cc.fill()
# ambient occlusion under seat
g=cairo.LinearGradient(0,578,0,610); g.add_color_stop_rgba(0,0,0,0,.35); g.add_color_stop_rgba(1,0,0,0,0)
cc.rectangle(620,578,185,30); cc.set_source(g); cc.fill()

# ---- clay pot ----
pc=cc
px,py=1040,520
def potpath(ctx):
    ctx.move_to(px-38,py-92)
    ctx.curve_to(px-40,py-70,px-95,py-55,px-92,py)
    ctx.curve_to(px-90,py+70,px-50,py+118,px,py+120)
    ctx.curve_to(px+50,py+118,px+90,py+70,px+92,py)
    ctx.curve_to(px+95,py-55,px+40,py-70,px+38,py-92); ctx.close_path()
potpath(pc)
g=cairo.RadialGradient(px-40,py-20,8,px+10,py+10,140)
g.add_color_stop_rgb(0,.93,.55,.33); g.add_color_stop_rgb(.45,.72,.34,.18); g.add_color_stop_rgb(.85,.40,.16,.08); g.add_color_stop_rgb(1,.30,.12,.06)
pc.set_source(g); pc.fill_preserve()
# reflected floor light on bottom right
pc.save(); pc.clip()
g=cairo.RadialGradient(px+60,py+110,5,px+60,py+110,70); g.add_color_stop_rgba(0,.8,.35,.25,.35); g.add_color_stop_rgba(1,.8,.35,.25,0)
pc.paint() if False else None
pc.rectangle(px-100,py-100,200,230); pc.set_source(g); pc.fill()
# painted bands
for yy,col in ((py-30,(.95,.92,.85)),(py-18,(.15,.07,.04))):
    pc.move_to(px-100,yy); pc.curve_to(px-40,yy+14,px+40,yy+14,px+100,yy); pc.set_line_width(4); pc.set_source_rgba(*col,.75); pc.stroke()
# specular highlight
g=cairo.RadialGradient(px-45,py-15,2,px-45,py-15,30); g.add_color_stop_rgba(0,1,.95,.85,.65); g.add_color_stop_rgba(1,1,.95,.85,0)
pc.save(); pc.translate(0,0); pc.rectangle(px-90,py-60,90,90); pc.set_source(g); pc.fill(); pc.restore()
pc.restore()
# rim
pc.save(); pc.translate(px,py-92); pc.scale(1,.28); pc.arc(0,0,44,0,7); pc.restore()
pc.set_source(wood(pc,px-44,0,px+44,0,(.9,.55,.34),(.4,.17,.08))); pc.fill()
pc.save(); pc.translate(px,py-92); pc.scale(1,.25); pc.arc(0,0,33,0,7); pc.restore(); pc.set_source_rgb(.12,.05,.03); pc.fill()

# ---- brass oil lamp ----
lx,ly=300,600
def brass(x0,x1): 
    g=cairo.LinearGradient(x0,0,x1,0); g.add_color_stop_rgb(0,.45,.30,.08); g.add_color_stop_rgb(.25,1,.86,.45); g.add_color_stop_rgb(.4,.85,.62,.2); g.add_color_stop_rgb(1,.3,.18,.04); return g
cc.save(); cc.translate(lx,ly+50); cc.scale(1,.3); cc.arc(0,0,40,0,7); cc.restore(); cc.set_source(brass(lx-40,lx+40)); cc.fill()
cc.move_to(lx-8,ly+48); cc.curve_to(lx-14,ly+20,lx-6,ly-10,lx-6,ly-40); cc.line_to(lx+6,ly-40); cc.curve_to(lx+6,ly-10,lx+14,ly+20,lx+8,ly+48); cc.close_path(); cc.set_source(brass(lx-14,lx+14)); cc.fill()
cc.save(); cc.translate(lx,ly-48); cc.scale(1,.35); cc.arc(0,0,36,0,math.pi); cc.restore(); cc.set_source(brass(lx-36,lx+36)); cc.fill()
cc.save(); cc.translate(lx,ly-48); cc.scale(1,.3); cc.arc(0,0,36,0,7); cc.restore(); cc.set_source(brass(lx-36,lx+36)); cc.fill()
# flame
cc.move_to(lx+26,ly-52); cc.curve_to(lx+18,ly-70,lx+30,ly-95,lx+30,ly-108); cc.curve_to(lx+38,ly-90,lx+44,ly-68,lx+34,ly-52); cc.close_path()
g=cairo.LinearGradient(0,ly-108,0,ly-52); g.add_color_stop_rgb(0,1,.75,.2); g.add_color_stop_rgb(.6,1,.95,.7); g.add_color_stop_rgb(1,.4,.5,1); cc.set_source(g); cc.fill()

# ---- composite: base * (1-shadow*.6), then objects, then glow ----
b=arr(base).astype(np.float32)
b[:,:,:3]*= (1-shadow[:,:,None]*0.62)
o=arr(ch).astype(np.float32); a=o[:,:,3:4]/255
b[:,:,:3]=b[:,:,:3]*(1-a)+o[:,:,:3]  # premultiplied
glow=np.zeros((H,W),np.float32); cv2.circle(glow,(lx+31,ly-78),6,1,-1)
glow=cv2.GaussianBlur(glow,(0,0),40)*60
col=np.array([60,150,255],np.float32)  # BGR warm
b[:,:,:3]+=glow[:,:,None]*col[None,None,:]*0.25
# vignette
yy,xx=np.mgrid[0:H,0:W]; v=1-0.35*(((xx-W/2)/(W/2))**2+((yy-H/2)/(H/2))**2)
b[:,:,:3]*=v[:,:,None]
out=np.clip(b[:,:,:3],0,255).astype(np.uint8)
cv2.imwrite('/home/claude/style/sample.png',out)
