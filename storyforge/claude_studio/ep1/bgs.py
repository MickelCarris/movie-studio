import cairocffi as cairo, math, random, numpy as np, cv2
from art import rgb, ell, glow, PI
SS=1.5; BW,BH=int(1280*SS),int(720*SS)
def lin(c,y0,y1,stops):
    g=cairo.LinearGradient(0,y0,0,y1)
    for p,col in stops: g.add_color_stop_rgb(p,*col)
    c.set_source(g)
def hut(c,x,y,w,h,wall,roof,lamp=False,night=False):
    rgb(c,wall); c.rectangle(x,y-h,w,h); c.fill()
    rgb(c,roof); c.move_to(x-w*0.12,y-h); c.line_to(x+w/2,y-h-h*0.6); c.line_to(x+w*1.12,y-h); c.close_path(); c.fill()
    rgb(c,tuple(v*0.6 for v in wall)); c.rectangle(x+w*0.4,y-h*0.6,w*0.2,h*0.6); c.fill()
    if lamp:
        rgb(c,(1,0.75,0.35)); c.rectangle(x+w*0.12,y-h*0.7,w*0.16,h*0.22); c.fill()
        glow(c,x+w*0.2,y-h*0.6,w*0.5,(1,0.7,0.3),0.45 if night else 0.3)
def palm(c,x,y,h,col):
    rgb(c,col); c.set_line_width(h*0.05); c.move_to(x,y); c.curve_to(x+h*0.05,y-h*0.5,x-h*0.05,y-h*0.8,x+h*0.03,y-h); c.stroke()
    for k in range(7):
        a=PI+0.2+k*0.45; c.set_line_width(h*0.03); c.move_to(x+h*0.03,y-h); c.curve_to(x+math.cos(a)*h*0.3,y-h+math.sin(a)*h*0.25-h*0.08,x+math.cos(a)*h*0.4,y-h+math.sin(a)*h*0.3,x+math.cos(a)*h*0.45,y-h+abs(math.sin(a))*h*0.05+h*0.12); c.stroke()
def make(name):
    s=cairo.ImageSurface(cairo.FORMAT_ARGB32,BW,BH); c=cairo.Context(s); c.scale(SS,SS); R=random.Random(3)
    if name=='forest':
        lin(c,0,720,[(0,(0.35,0.2,0.45)),(0.45,(0.95,0.5,0.3)),(0.62,(1,0.75,0.4)),(1,(1,0.8,0.5))]); c.paint()
        glow(c,880,430,260,(1,0.85,0.5),0.8); rgb(c,(1,0.93,0.7)); ell(c,880,430,55,55); c.fill()
        for k,(col,yb) in enumerate([((0.55,0.3,0.4),470),((0.35,0.2,0.3),510)]):
            rgb(c,col); c.move_to(0,720); 
            for x in range(0,1300,40): c.line_to(x,yb-30*math.sin(x*0.006+k*2)-15*math.sin(x*0.02))
            c.line_to(1280,720); c.close_path(); c.fill()
        for k in range(14):
            x=R.uniform(-40,1320); w=R.uniform(25,60); col=(0.12,0.08,0.1)
            rgb(c,col); c.rectangle(x,0,w,600); c.fill()
            for j in range(4): rgb(c,(0.1,0.18,0.12)); ell(c,x+w/2+R.uniform(-90,90),R.uniform(-40,180),R.uniform(70,140),R.uniform(50,90)); c.fill()
        lin(c,540,720,[(0,(0.35,0.4,0.18)),(1,(0.18,0.22,0.1))]); c.rectangle(0,540,1280,180); c.fill()
        rgb(c,(0.6,0.42,0.28)); c.move_to(250,720); c.curve_to(450,640,520,590,640,560); c.line_to(760,560); c.curve_to(820,600,900,650,1100,720); c.close_path(); c.fill()
        for k in range(60): rgb(c,(0.15,0.25,0.1)); x=R.uniform(0,1280); c.move_to(x,720); c.line_to(x+R.uniform(-8,8),720-R.uniform(20,60)); c.set_line_width(3); c.stroke()
        rgb(c,(1,0.75,0.4),0.25); c.rectangle(0,0,1280,720); c.fill()
    elif name in ('village_night','well_area'):
        lin(c,0,720,[(0,(0.03,0.05,0.14)),(0.6,(0.1,0.14,0.3)),(1,(0.14,0.18,0.3))]); c.paint()
        for k in range(160): rgb(c,(1,1,1),R.uniform(0.3,0.9)); ell(c,R.uniform(0,1280),R.uniform(0,420),R.uniform(0.6,1.8),R.uniform(0.6,1.8)); c.fill()
        glow(c,980,140,160,(0.8,0.85,1),0.35); rgb(c,(0.95,0.95,0.88)); ell(c,980,140,48,48); c.fill(); rgb(c,(0.85,0.85,0.8)); ell(c,965,130,9,9); c.fill(); ell(c,995,155,6,6); c.fill()
        rgb(c,(0.06,0.08,0.15)); c.move_to(0,560)
        for x in range(0,1300,40): c.line_to(x,520-25*math.sin(x*0.005))
        c.line_to(1280,720); c.line_to(0,720); c.fill()
        for x in (60,300,880,1150): palm(c,x,560,R.uniform(200,260),(0.04,0.05,0.1))
        for i,x in enumerate([120,420,700,960]): hut(c,x,600,170,110,(0.16,0.17,0.28),(0.1,0.09,0.16),lamp=(i in (1,3)),night=True)
        rgb(c,(0.08,0.1,0.18)); c.rectangle(0,595,1280,125); c.fill()
        rgb(c,(0.22,0.22,0.32)); ell(c,600,660,70,18); c.fill(); rgb(c,(0.18,0.18,0.28)); c.rectangle(530,628,140,32); c.fill(); rgb(c,(0.28,0.28,0.38)); ell(c,600,628,70,16); c.fill(); rgb(c,(0.02,0.02,0.05)); ell(c,600,628,56,11); c.fill()
        c.set_line_width(5); rgb(c,(0.12,0.1,0.15)); c.move_to(545,628); c.line_to(560,540); c.line_to(640,540); c.line_to(655,628); c.stroke()
    elif name=='lane':
        lin(c,0,720,[(0,(0.18,0.15,0.4)),(0.5,(0.55,0.3,0.45)),(1,(0.85,0.5,0.4))]); c.paint()
        for x in (40,1180): palm(c,x,470,230,(0.12,0.1,0.2))
        for i,x in enumerate([-60,200,470,740,1010]):
            w=240; h=200; y=520; wall=(0.78,0.6,0.45) if i%2 else (0.7,0.5,0.4)
            rgb(c,wall); c.rectangle(x,y-h,w,h); c.fill()
            rgb(c,(0.45,0.2,0.15)); c.move_to(x-12,y-h); c.line_to(x+w+12,y-h); c.line_to(x+w-10,y-h-50); c.line_to(x+10,y-h-50); c.close_path(); c.fill()
            rgb(c,(0.28,0.16,0.1)); c.rectangle(x+w*0.38,y-h*0.6,w*0.24,h*0.6); c.fill()
            lx=x+w*0.16; ly=y-h*0.45
            glow(c,lx,ly,90,(1,0.7,0.3),0.75); rgb(c,(1,0.88,0.45)); ell(c,lx,ly,6,9); c.fill(); rgb(c,(0.6,0.35,0.15)); ell(c,lx,ly+9,10,4); c.fill()
        lin(c,515,720,[(0,(0.36,0.33,0.42)),(1,(0.22,0.2,0.28))]); c.rectangle(0,515,1280,205); c.fill()
        rgb(c,(1,0.6,0.4),0.12); c.rectangle(0,0,1280,720); c.fill()
    elif name=='kitchen':
        lin(c,0,720,[(0,(0.55,0.36,0.22)),(1,(0.42,0.26,0.16))]); c.paint()
        rgb(c,(0.3,0.18,0.1)); c.rectangle(0,560,1280,160); c.fill()
        rgb(c,(0.2,0.25,0.4)); c.rectangle(860,160,200,160); c.fill(); rgb(c,(0.35,0.22,0.12)); c.set_line_width(14); c.rectangle(860,160,200,160); c.stroke(); c.move_to(960,160); c.line_to(960,320); c.stroke()
        rgb(c,(0.33,0.2,0.1)); c.rectangle(80,250,360,16); c.fill()
        for i,x in enumerate([110,190,270,360]):
            g=cairo.LinearGradient(x-30,0,x+30,0); g.add_color_stop_rgb(0,0.6,0.42,0.12); g.add_color_stop_rgb(0.4,0.98,0.8,0.35); g.add_color_stop_rgb(1,0.55,0.36,0.1)
            c.set_source(g); ell(c,x,225,26+i%2*6,26); c.fill(); c.rectangle(x-14,195,28,8); c.fill()
        glow(c,640,330,420,(1,0.7,0.35),0.25)
    elif name=='bedroom':
        lin(c,0,720,[(0,(0.12,0.15,0.3)),(1,(0.08,0.1,0.2))]); c.paint()
        rgb(c,(0.06,0.08,0.18)); c.rectangle(0,580,1280,140); c.fill()
        rgb(c,(0.02,0.04,0.12)); c.rectangle(460,140,360,300); c.fill()
        for k in range(40): rgb(c,(1,1,1),R.uniform(0.3,0.9)); ell(c,R.uniform(470,810),R.uniform(150,430),1.3,1.3); c.fill()
        rgb(c,(0.95,0.95,0.88)); ell(c,720,220,34,34); c.fill()
        rgb(c,(0.3,0.2,0.12)); c.set_line_width(18); c.rectangle(460,140,360,300); c.stroke(); rgb(c,(0.35,0.24,0.15)); c.rectangle(440,440,400,26); c.fill()
        rgb(c,(0.55,0.35,0.3)); c.rectangle(80,560,380,40); c.fill()
    elif name=='square':
        lin(c,0,720,[(0,(0.45,0.55,0.8)),(0.45,(1,0.75,0.6)),(0.7,(1,0.85,0.55)),(1,(0.95,0.8,0.6))]); c.paint()
        glow(c,320,470,300,(1,0.9,0.6),0.7)
        for i,x in enumerate([-40,170,920,1110]): hut(c,x,560,200,130,(0.82,0.62,0.45),(0.6,0.28,0.18))
        palm(c,1240,560,260,(0.2,0.3,0.2)); palm(c,60,560,230,(0.2,0.3,0.2))
        lin(c,520,720,[(0,(0.78,0.62,0.45)),(1,(0.62,0.46,0.32))]); c.rectangle(0,540,1280,180); c.fill()
        rgb(c,(1,0.95,0.85),0.25); c.rectangle(0,380,1280,340); c.fill()
    elif name=='square_eve':
        lin(c,0,720,[(0,(0.08,0.06,0.22)),(0.45,(0.35,0.18,0.42)),(0.68,(0.85,0.42,0.35)),(1,(0.4,0.28,0.3))]); c.paint()
        for k in range(70): rgb(c,(1,1,1),R.uniform(0.3,0.8)); ell(c,R.uniform(0,1280),R.uniform(0,300),1.2,1.2); c.fill()
        for i,x in enumerate([-40,170,920,1110]): hut(c,x,560,200,130,(0.42,0.3,0.32),(0.3,0.15,0.15),lamp=(i in (1,2)),night=True)
        palm(c,1240,560,260,(0.12,0.1,0.18)); palm(c,60,560,230,(0.12,0.1,0.18))
        lin(c,520,720,[(0,(0.42,0.32,0.36)),(1,(0.25,0.18,0.22))]); c.rectangle(0,540,1280,180); c.fill()
    elif name=='kitchen_day':
        lin(c,0,720,[(0,(0.72,0.52,0.34)),(1,(0.58,0.4,0.26))]); c.paint()
        rgb(c,(0.42,0.28,0.17)); c.rectangle(0,560,1280,160); c.fill()
        rgb(c,(0.7,0.85,1)); c.rectangle(860,160,200,160); c.fill(); rgb(c,(0.4,0.26,0.14)); c.set_line_width(14); c.rectangle(860,160,200,160); c.stroke(); c.move_to(960,160); c.line_to(960,320); c.stroke()
        for k in range(5):
            g=cairo.LinearGradient(860,160,700,700); g.add_color_stop_rgba(0,1,0.95,0.8,0.18); g.add_color_stop_rgba(1,1,0.95,0.8,0)
            c.set_source(g); c.move_to(870+k*35,170); c.line_to(900+k*35,170); c.line_to(600+k*60,720); c.line_to(540+k*60,720); c.close_path(); c.fill()
        rgb(c,(0.4,0.26,0.13)); c.rectangle(80,250,360,16); c.fill()
        for i,x in enumerate([110,190,270,360]):
            g=cairo.LinearGradient(x-30,0,x+30,0); g.add_color_stop_rgb(0,0.6,0.42,0.12); g.add_color_stop_rgb(0.4,0.98,0.8,0.35); g.add_color_stop_rgb(1,0.55,0.36,0.1)
            c.set_source(g); ell(c,x,225,26+i%2*6,26); c.fill(); c.rectangle(x-14,195,28,8); c.fill()
    a=np.ndarray((BH,BW,4),np.uint8,s.get_data()).copy()
    return a
_cache={}
def get(name,blur=False):
    k=(name,blur)
    if k not in _cache:
        a=_cache.get((name,False)); 
        if a is None: a=make(name); _cache[(name,False)]=a
        if blur: _cache[k]=cv2.GaussianBlur(a,(0,0),20)
    return _cache[k]
