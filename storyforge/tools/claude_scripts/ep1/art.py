import cairocffi as cairo, math, random
PI=math.pi
SKIN=(0.66,0.45,0.32); SKIN_D=(0.52,0.33,0.23); HAIR=(0.08,0.06,0.06)
def rgb(c,col,a=1): c.set_source_rgba(col[0],col[1],col[2],a)
def ell(c,x,y,rx,ry):
    c.save(); c.translate(x,y); c.scale(max(rx,0.01),max(ry,0.01)); c.arc(0,0,1,0,2*PI); c.restore()
def fill_stroke(c,col,line=(0.12,0.07,0.05),lw=None,a=1):
    rgb(c,col,a); 
    if lw: c.fill_preserve(); rgb(c,line,a); c.set_line_width(lw); c.stroke()
    else: c.fill()
def glow(c,x,y,r,col,a=0.8):
    g=cairo.RadialGradient(x,y,0,x,y,r); g.add_color_stop_rgba(0,col[0],col[1],col[2],a); g.add_color_stop_rgba(1,col[0],col[1],col[2],0)
    c.set_source(g); c.arc(x,y,r,0,2*PI); c.fill()
def shade_grad(c,x0,y0,x1,y1,col,dark=0.75):
    g=cairo.LinearGradient(x0,y0,x1,y1); g.add_color_stop_rgb(0,*col); g.add_color_stop_rgb(1,*(v*dark for v in col)); return g
GOLD=(1.0,0.80,0.25)
def seed(c,x,y,r,t,sym=1.0):
    glow(c,x,y,r*4.5,(1,0.75,0.2),0.55+0.15*math.sin(t*5))
    g=cairo.RadialGradient(x-r*0.3,y-r*0.4,r*0.1,x,y,r*1.2); g.add_color_stop_rgb(0,1,0.97,0.7); g.add_color_stop_rgb(0.6,1,0.75,0.2); g.add_color_stop_rgb(1,0.7,0.42,0.05)
    c.set_source(g); ell(c,x,y,r*0.78,r); c.fill()
    if sym>0:
        c.set_line_width(max(1,r*0.07)); c.set_source_rgba(1,1,0.85,min(1,sym)*(0.6+0.4*math.sin(t*7)))
        for i in range(5):
            a=t*0.6+i*1.25; px=x+math.cos(a)*r*0.4; py=y+math.sin(a*1.3)*r*0.55
            c.arc(px,py,r*0.13,0,PI*1.3); c.stroke()
            c.move_to(px-r*0.1,py+r*0.2); c.line_to(px+r*0.12,py+r*0.2); c.stroke()

# ---------------- people ----------------
def _eye(c,x,y,r,blink,look=(0,0),wide=1.0):
    if blink>0.6:
        c.set_line_width(r*0.35); rgb(c,(0.1,0.06,0.05)); c.move_to(x-r,y); c.curve_to(x-r*0.4,y+r*0.5,x+r*0.4,y+r*0.5,x+r,y); c.stroke(); return
    ry=r*1.15*wide*(1-blink)
    rgb(c,(1,1,1)); ell(c,x,y,r,ry); c.fill()
    rgb(c,(0.25,0.14,0.07)); ell(c,x+look[0]*r*0.3,y+look[1]*r*0.3,r*0.62,min(ry,r*0.7)); c.fill()
    rgb(c,(0.03,0.02,0.02)); ell(c,x+look[0]*r*0.3,y+look[1]*r*0.3,r*0.32,min(ry,r*0.36)); c.fill()
    rgb(c,(1,1,1)); ell(c,x+look[0]*r*0.3-r*0.2,y-r*0.25,r*0.16,r*0.16); c.fill()
    c.set_line_width(r*0.18); rgb(c,(0.1,0.06,0.05)); ell(c,x,y,r,ry); c.stroke()
def face(c,hx,hy,r,mouth,blink,expr,t,look=(0,0),skin=SKIN):
    er=r*0.2; ey=hy+r*0.02; sep=r*0.42
    wide={'surprised':1.25,'dazed':0.8,'angry':0.9}.get(expr,1.0)
    _eye(c,hx-sep,ey,er,blink,look,wide); _eye(c,hx+sep,ey,er,blink,look,wide)
    if expr=='dazed':
        c.set_line_width(er*0.2); rgb(c,(0.2,0.1,0.05))
        for s in (-1,1):
            cx=hx+s*sep; c.save(); 
            for k in range(3): c.arc(cx,ey,er*0.25*(k+1),t*4+k,t*4+k+3.5); c.stroke()
            c.restore()
    # brows
    c.set_line_width(r*0.07); rgb(c,(0.08,0.05,0.04)); c.set_line_cap(cairo.LINE_CAP_ROUND)
    for s in (-1,1):
        bx=hx+s*sep; by=ey-er*1.75
        tilt={'angry':0.35,'worried':-0.35,'surprised':-0.1}.get(expr,0)*s
        lift=er*0.4 if expr=='surprised' else 0
        c.move_to(bx-er*0.9,by-lift+tilt*er*1.2); c.curve_to(bx-er*0.3,by-er*0.4-lift,bx+er*0.3,by-er*0.4-lift,bx+er*0.9,by-lift-tilt*er*1.2); c.stroke()
    # nose
    c.set_line_width(r*0.05); rgb(c,SKIN_D); c.move_to(hx-r*0.07,hy+r*0.28); c.curve_to(hx,hy+r*0.34,hx+r*0.05,hy+r*0.34,hx+r*0.09,hy+r*0.29); c.stroke()
    # cheeks
    rgb(c,(0.85,0.45,0.4),0.25); ell(c,hx-r*0.55,hy+r*0.32,r*0.15,r*0.09); c.fill(); ell(c,hx+r*0.55,hy+r*0.32,r*0.15,r*0.09); c.fill()
    my=hy+r*0.52; mw=r*0.26
    if mouth>0.05:
        oh=r*0.05+mouth*r*0.22
        rgb(c,(0.32,0.07,0.08)); c.move_to(hx-mw,my); c.curve_to(hx-mw*0.6,my+oh*1.4,hx+mw*0.6,my+oh*1.4,hx+mw,my); c.curve_to(hx+mw*0.5,my-oh*0.3,hx-mw*0.5,my-oh*0.3,hx-mw,my); c.fill()
        rgb(c,(0.85,0.4,0.42)); ell(c,hx,my+oh*0.75,mw*0.45,oh*0.3); c.fill()
        rgb(c,(1,1,1)); c.rectangle(hx-mw*0.55,my-oh*0.12,mw*1.1,oh*0.22); c.fill()
    else:
        c.set_line_width(r*0.05); rgb(c,(0.3,0.1,0.08))
        if expr in ('worried','angry','dazed'):
            c.move_to(hx-mw*0.8,my+r*0.03); c.curve_to(hx-mw*0.3,my-r*0.04,hx+mw*0.3,my-r*0.04,hx+mw*0.8,my+r*0.03)
        else:
            c.move_to(hx-mw,my-r*0.02); c.curve_to(hx-mw*0.4,my+r*0.1,hx+mw*0.4,my+r*0.1,hx+mw,my-r*0.02)
        c.stroke()

def limb(c,x0,y0,x1,y1,w,col,line=(0.12,0.07,0.05)):
    c.set_line_cap(cairo.LINE_CAP_ROUND); c.set_line_width(w+w*0.18); rgb(c,line); c.move_to(x0,y0); c.line_to(x1,y1); c.stroke()
    c.set_line_width(w); rgb(c,col); c.move_to(x0,y0); c.line_to(x1,y1); c.stroke()

def person(c,who,x,y,h,t=0,mouth=0,blink=0,expr='smile',pose='stand',walk=0.0,look=(0,0),arm=None,seedr=0,flip=1,stick=True,back=False):
    u=h/100.0; lw=u*0.7
    c.save(); c.translate(x,y); c.scale(flip,1); c.translate(-x,-y)
    chub=1.3 if who=='bala' else 1.0
    hx,hy=x,y-77*u; r=14*u*(1.06 if who=='bala' else 1.0)
    breathe=math.sin(t*2.2)*0.6*u
    kneel=pose=='kneel'
    if kneel: hy+=30*u
    hy+=breathe
    # ---- back hair
    if who=='malli':
        for s in (-1,1):
            bx=hx+s*r*0.85
            c.set_line_width(r*0.36); rgb(c,HAIR); c.set_line_cap(cairo.LINE_CAP_ROUND)
            sw=math.sin(t*3+s)*u*1.5
            c.move_to(bx,hy); c.curve_to(bx+s*r*0.35,hy+r*1.2,bx+s*r*0.15+sw,hy+r*2.2,bx+s*r*0.2+sw,hy+r*2.9); c.stroke()
            rgb(c,(1,0.85,0.1)); ell(c,bx+s*r*0.2+sw,hy+r*2.95,r*0.2,r*0.13); c.fill()
    if who=='grandma':
        rgb(c,(0.92,0.92,0.9)); ell(c,hx,hy-r*0.95,r*0.42,r*0.33); c.fill(); rgb(c,(0.6,0.6,0.6)); c.set_line_width(lw); ell(c,hx,hy-r*0.95,r*0.42,r*0.33); c.stroke()
    # ---- legs
    hipy=y-35*u; ph=walk*2*PI
    legw=6.5*u*chub
    if kneel:
        rgb(c,SKIN_D); ell(c,x-9*u,y-2*u,6*u,3*u); c.fill(); ell(c,x+9*u,y-2*u,6*u,3*u); c.fill()
    else:
        for s,phase in ((-1,0),(1,PI)):
            sw=math.sin(ph+phase)*(12*u if walk else 0)
            if who in ('murugan',):
                pass
            taper(c,x+s*4.5*u*chub,hipy,x+s*4.6*u+sw*0.5,hipy+17*u,legw*1.1,legw*0.85,SKIN,out=1.3*u)
            taper(c,x+s*4.6*u+sw*0.5,hipy+17*u,x+s*4.5*u+sw,y-3*u,legw*0.85,legw*0.65,SKIN,out=1.3*u)
            rgb(c,SKIN); c.save(); c.translate(x+s*4.5*u+sw+s*1.5*u,y-1.5*u); c.move_to(-4*u,0); c.curve_to(-4*u,-3*u,4*u,-3*u,4.5*u,0.5*u); c.curve_to(2*u,2*u,-2*u,2*u,-4*u,0); c.close_path(); c.fill_preserve(); rgb(c,(0.12,0.07,0.05)); c.set_line_width(0.6*u); c.stroke(); c.restore()
            if who=='malli' and s==-1:
                rgb(c,(0.95,0.75,0.25)); c.set_line_width(1.3*u); ell(c,x+s*4.5*u+sw,y-5*u,3.6*u,1.2*u); c.stroke()
    # ---- body
    shy=y-62*u+(30*u if kneel else 0)+breathe
    if who=='malli':
        hem=shy+31*u+(0 if not kneel else -6*u); fl=math.sin(t*2.5)*0.8*u
        c.move_to(hx-10*u,shy+12*u); c.line_to(hx+10*u,shy+12*u); c.curve_to(hx+13*u,shy+20*u,hx+17*u+fl,hem-4*u,hx+18*u+fl,hem); c.curve_to(hx+8*u,hem+3*u,hx-8*u,hem+3*u,hx-18*u+fl,hem); c.curve_to(hx-17*u+fl,hem-4*u,hx-13*u,shy+20*u,hx-10*u,shy+12*u); c.close_path(); fill_stroke(c,(0.93,0.68,0.12),lw=lw)
        c.set_source(shade_grad(c,hx,shy,hx,shy+14*u,(0.98,0.75,0.2))); c.move_to(hx-9*u,shy); c.curve_to(hx-3*u,shy-1.5*u,hx+3*u,shy-1.5*u,hx+9*u,shy); c.curve_to(hx+11.5*u,shy+5*u,hx+11.5*u,shy+10*u,hx+11*u,shy+14*u); c.line_to(hx-11*u,shy+14*u); c.curve_to(hx-11.5*u,shy+10*u,hx-11.5*u,shy+5*u,hx-9*u,shy); c.close_path(); c.fill_preserve(); rgb(c,(0.12,0.07,0.05)); c.set_line_width(lw); c.stroke()
        c.set_line_width(2.2*u); rgb(c,(0.75,0.2,0.15)); c.move_to(hx-17.5*u+fl,hem-1.5*u); c.curve_to(hx-8*u,hem+1.5*u,hx+8*u,hem+1.5*u,hx+17.5*u+fl,hem-1.5*u); c.stroke()
        armcol=SKIN; tw=10*u
    elif who=='bala':
        g=shade_grad(c,hx-16*u,shy,hx+16*u,shy,(0.25,0.62,0.3),0.8); c.set_source(g)
        c.move_to(hx-12*u,shy); c.curve_to(hx-18*u,shy+10*u,hx-18*u,shy+22*u,hx-14*u,shy+27*u); c.line_to(hx+14*u,shy+27*u); c.curve_to(hx+18*u,shy+22*u,hx+18*u,shy+10*u,hx+12*u,shy); c.close_path(); c.fill_preserve(); rgb(c,(0.12,0.07,0.05)); c.set_line_width(lw); c.stroke()
        c.save(); c.move_to(hx-12*u,shy); c.curve_to(hx-18*u,shy+10*u,hx-18*u,shy+22*u,hx-14*u,shy+27*u); c.line_to(hx+14*u,shy+27*u); c.curve_to(hx+18*u,shy+22*u,hx+18*u,shy+10*u,hx+12*u,shy); c.close_path(); c.clip()
        rgb(c,(0.85,0.95,0.8)); 
        for k in range(5): c.rectangle(hx-20*u,shy+4*u+k*5*u,40*u,1.8*u); c.fill()
        c.restore()
        rgb(c,(0.45,0.3,0.18)); c.rectangle(hx-14*u,shy+26*u,28*u,9*u); fill_stroke(c,(0.45,0.3,0.18),lw=lw)
        tw=12*u
    elif who=='grandma':
        c.set_source(shade_grad(c,hx-14*u,shy,hx+14*u,shy,(0.55,0.08,0.14),0.75))
        c.move_to(hx-10*u,shy); c.curve_to(hx-3*u,shy-1.5*u,hx+3*u,shy-1.5*u,hx+10*u,shy); c.curve_to(hx+14*u,shy+12*u,hx+13*u,y-20*u,hx+15*u,y-2*u); c.curve_to(hx+5*u,y,hx-5*u,y,hx-15*u,y-2*u); c.curve_to(hx-13*u,y-20*u,hx-14*u,shy+12*u,hx-10*u,shy); c.close_path(); c.fill_preserve(); rgb(c,(0.12,0.07,0.05)); c.set_line_width(lw); c.stroke()
        rgb(c,(0.85,0.65,0.2)); c.rectangle(hx-15*u,y-6*u,30*u,2.5*u); c.fill()
        c.set_line_width(7*u); rgb(c,(0.62,0.1,0.18)); c.move_to(hx-11*u,shy+2*u); c.line_to(hx+9*u,shy+22*u); c.stroke()
        c.set_line_width(1.4*u); rgb(c,(0.85,0.65,0.2)); c.move_to(hx-13*u,shy+5*u); c.line_to(hx+7*u,shy+25*u); c.stroke()
        tw=10*u
    elif who=='murugan':
        rgb(c,(0.97,0.97,0.95)); c.move_to(hx-13*u,shy+27*u); c.line_to(hx+13*u,shy+27*u); c.line_to(hx+12*u,y-2*u); c.line_to(hx-12*u,y-2*u); c.close_path(); fill_stroke(c,(0.95,0.95,0.92),lw=lw)
        c.set_source(shade_grad(c,hx-14*u,shy,hx+14*u,shy,(0.99,0.99,0.97),0.85)); c.move_to(hx-12*u,shy); c.curve_to(hx-4*u,shy-1.5*u,hx+4*u,shy-1.5*u,hx+12*u,shy); c.curve_to(hx+15*u,shy+8*u,hx+15*u,shy+20*u,hx+14*u,shy+28*u); c.curve_to(hx+5*u,shy+29.5*u,hx-5*u,shy+29.5*u,hx-14*u,shy+28*u); c.curve_to(hx-15*u,shy+20*u,hx-15*u,shy+8*u,hx-12*u,shy); c.close_path(); c.fill_preserve(); rgb(c,(0.12,0.07,0.05)); c.set_line_width(lw); c.stroke()
        rgb(c,(0.6,0.6,0.6)); 
        for k in range(4): ell(c,hx,shy+5*u+k*6*u,0.9*u,0.9*u); c.fill()
        c.set_line_width(5*u); rgb(c,(0.95,0.5,0.1)); c.move_to(hx+8*u,shy-1*u); c.curve_to(hx+14*u,shy+6*u,hx+15*u,shy+16*u,hx+14*u,shy+24*u); c.stroke()
        tw=11*u
    # ---- arms
    a=arm or {}
    for s in (-1,1):
        sx=hx+s*tw*0.95; sy=shy+3*u
        ang=a.get(s, 0.15 if not walk else 0.15+math.sin(ph+(PI if s==1 else 0))*0.5)
        ex=sx+s*math.sin(ang)*20*u; ey=sy+math.cos(ang)*20*u
        sleeve=(0.93,0.68,0.12) if who=='malli' else (0.25,0.62,0.3) if who=='bala' else (0.62,0.1,0.18) if who=='grandma' else (0.97,0.97,0.95)
        mx=sx+(ex-sx)*0.5+s*1.2*u; my=sy+(ey-sy)*0.5
        taper(c,sx,sy,mx,my,6.2*u*chub,5*u,SKIN); taper(c,mx,my,ex,ey,5*u,4*u,SKIN)
        taper(c,sx,sy,sx+(ex-sx)*0.4,sy+(ey-sy)*0.4,8*u*chub,6.5*u*chub,sleeve,lw=u*0.6)
        hand(c,ex,ey+1*u,3*u,-s*ang*0.5)
        if who=='grandma' and s==1 and stick: 
            c.set_line_width(2.4*u); rgb(c,(0.45,0.28,0.12)); c.move_to(ex,ey-6*u); c.line_to(ex+2*u,y); c.stroke()
    if seedr: seed(c,hx+3*u,shy+11*u,seedr*u,t)
    # ---- head
    c.set_source(shade_grad(c,hx-r,hy-r,hx+r,hy+r,SKIN,0.82)); ell(c,hx,hy,r,r*1.05); c.fill_preserve(); rgb(c,(0.12,0.07,0.05)); c.set_line_width(lw); c.stroke()
    rgb(c,SKIN); ell(c,hx-r*0.98,hy+r*0.1,r*0.17,r*0.24); c.fill(); ell(c,hx+r*0.98,hy+r*0.1,r*0.17,r*0.24); c.fill()
    if not back: face(c,hx,hy,r,mouth,blink,expr,t,look)
    # ---- front hair / accessories
    if back and who=='malli':
        rgb(c,HAIR); ell(c,hx,hy-r*0.05,r*1.04,r*1.08); c.fill()
        c.set_line_width(r*0.04); rgb(c,(0.25,0.2,0.2)); c.move_to(hx,hy-r*1.0); c.line_to(hx,hy+r*0.6); c.stroke()
        for s_ in (-1,1):
            c.set_line_width(r*0.34); rgb(c,HAIR); c.set_line_cap(cairo.LINE_CAP_ROUND); sw=math.sin(t*3+s_)*u
            c.move_to(hx+s_*r*0.3,hy+r*0.6); c.curve_to(hx+s_*r*0.35,hy+r*1.4,hx+s_*r*0.3+sw,hy+r*2.2,hx+s_*r*0.32+sw,hy+r*2.8); c.stroke()
            rgb(c,(1,0.85,0.1)); ell(c,hx+s_*r*0.32+sw,hy+r*2.85,r*0.2,r*0.13); c.fill()
    elif who=='malli':
        rgb(c,HAIR); c.move_to(hx-r*1.02,hy+r*0.05); c.curve_to(hx-r*1.1,hy-r*1.25,hx+r*1.1,hy-r*1.25,hx+r*1.02,hy+r*0.05); c.curve_to(hx+r*0.8,hy-r*0.6,hx+r*0.15,hy-r*0.75,hx,hy-r*0.72); c.curve_to(hx-r*0.15,hy-r*0.75,hx-r*0.8,hy-r*0.6,hx-r*1.02,hy+r*0.05); c.fill()
        rgb(c,(0.8,0.1,0.15)); ell(c,hx,hy-r*0.38,r*0.06,r*0.06); c.fill()
    elif who=='bala':
        rgb(c,HAIR); c.move_to(hx-r*1.0,hy-r*0.1)
        for k in range(9):
            ang=PI+k*PI/8; c.line_to(hx+math.cos(ang)*r*1.18,hy-r*0.15+math.sin(ang)*r*1.12); c.line_to(hx+math.cos(ang+PI/16)*r*0.9,hy-r*0.2+math.sin(ang+PI/16)*r*0.85)
        c.line_to(hx+r*1.0,hy-r*0.1); c.curve_to(hx+r*0.5,hy-r*0.55,hx-r*0.5,hy-r*0.55,hx-r*1.0,hy-r*0.1); c.fill()
        c.set_line_width(r*0.07); rgb(c,(0.15,0.12,0.1))
        for s in (-1,1): ell(c,hx+s*r*0.42,hy+r*0.02,r*0.3,r*0.3); c.stroke()
        c.move_to(hx-r*0.12,hy); c.line_to(hx+r*0.12,hy); c.stroke()
    elif who=='grandma':
        rgb(c,(0.92,0.92,0.9)); c.move_to(hx-r*1.02,hy); c.curve_to(hx-r*1.05,hy-r*1.2,hx+r*1.05,hy-r*1.2,hx+r*1.02,hy); c.curve_to(hx+r*0.7,hy-r*0.65,hx-r*0.7,hy-r*0.65,hx-r*1.02,hy); c.fill()
        c.set_line_width(r*0.06); rgb(c,(0.75,0.75,0.78))
        for s in (-1,1): ell(c,hx+s*r*0.42,hy+r*0.02,r*0.3,r*0.28); c.stroke()
        c.move_to(hx-r*0.12,hy); c.line_to(hx+r*0.12,hy); c.stroke()
        c.set_line_width(r*0.03); rgb(c,SKIN_D); c.move_to(hx-r*0.75,hy+r*0.3); c.line_to(hx-r*0.62,hy+r*0.42); c.stroke(); c.move_to(hx+r*0.75,hy+r*0.3); c.line_to(hx+r*0.62,hy+r*0.42); c.stroke()
        rgb(c,(0.8,0.1,0.15)); ell(c,hx,hy-r*0.38,r*0.06,r*0.06); c.fill()
    elif who=='murugan':
        rgb(c,(0.15,0.13,0.12))
        for s in (-1,1): ell(c,hx+s*r*0.9,hy-r*0.25,r*0.25,r*0.42); c.fill()
        rgb(c,(1,1,1),0.25); ell(c,hx-r*0.3,hy-r*0.65,r*0.3,r*0.15); c.fill()
        # moustache
        rgb(c,(0.06,0.05,0.05)); my=hy+r*0.42
        for s in (-1,1):
            c.move_to(hx,my); c.curve_to(hx+s*r*0.3,my-r*0.12,hx+s*r*0.6,my-r*0.05,hx+s*r*0.62,my+r*0.02); c.curve_to(hx+s*r*0.72,my-r*0.18,hx+s*r*0.8,my-r*0.1,hx+s*r*0.72,my+r*0.06); c.curve_to(hx+s*r*0.5,my+r*0.12,hx+s*r*0.2,my+r*0.08,hx,my+r*0.05); c.close_path(); c.fill()
    c.restore()

# ---------------- crow ----------------
def crow(c,x,y,s,t,mouth=0,flap=0,blink=0,look=1):
    u=s/100; c.save(); c.translate(x,y); c.scale(look,1)
    # tail
    rgb(c,(0.05,0.05,0.08)); c.move_to(-25*u,-20*u); c.line_to(-62*u,-2*u); c.line_to(-58*u,-14*u); c.close_path(); c.fill()
    # legs
    c.set_line_width(2.5*u); rgb(c,(0.25,0.2,0.15)); c.move_to(-4*u,-8*u); c.line_to(-6*u,8*u); c.stroke(); c.move_to(8*u,-8*u); c.line_to(8*u,8*u); c.stroke()
    # body
    g=cairo.RadialGradient(-5*u,-38*u,4*u,0,-25*u,40*u); g.add_color_stop_rgb(0,0.22,0.24,0.35); g.add_color_stop_rgb(1,0.03,0.03,0.05)
    c.set_source(g); ell(c,0,-25*u,33*u,22*u); c.fill()
    # wing
    c.save(); c.translate(-3*u,-32*u); c.rotate(-flap*1.2+0.1); rgb(c,(0.04,0.04,0.07)); ell(c,-12*u,4*u,26*u,12*u*(1-0.4*abs(flap))); c.fill()
    rgb(c,(0.2,0.22,0.3),0.6); c.set_line_width(1.2*u)
    for k in range(3): c.move_to(-30*u+k*6*u,8*u); c.line_to(-14*u+k*6*u,2*u); c.stroke()
    c.restore()
    # head
    hx,hy=26*u,-48*u
    c.set_source(g); ell(c,hx,hy,17*u,16*u); c.fill()
    rgb(c,(0.05,0.05,0.08)); 
    for k in range(4): c.move_to(hx-8*u+k*4*u,hy-14*u); c.line_to(hx-6*u+k*4*u,hy-23*u+(k%2)*3*u); c.line_to(hx-3*u+k*4*u,hy-14*u); c.fill()
    # beak
    bo=mouth*7*u
    rgb(c,(0.2,0.18,0.15)); c.move_to(hx+13*u,hy-2*u); c.line_to(hx+36*u,hy+2*u-bo*0.3); c.line_to(hx+13*u,hy+5*u); c.close_path(); c.fill()
    rgb(c,(0.15,0.13,0.11)); c.move_to(hx+13*u,hy+5*u); c.line_to(hx+31*u,hy+6*u+bo); c.line_to(hx+13*u,hy+10*u); c.close_path(); c.fill()
    # silver eye
    glow(c,hx+5*u,hy-3*u,9*u,(0.8,0.9,1),0.6)
    if blink>0.6:
        c.set_line_width(1.5*u); rgb(c,(0.7,0.75,0.8)); c.move_to(hx,hy-3*u); c.line_to(hx+10*u,hy-3*u); c.stroke()
    else:
        rgb(c,(0.85,0.9,0.95)); ell(c,hx+5*u,hy-3*u,4.5*u,4.5*u*(1-blink)); c.fill(); rgb(c,(0.1,0.1,0.15)); ell(c,hx+6*u,hy-3*u,1.8*u,1.8*u); c.fill(); rgb(c,(1,1,1)); ell(c,hx+4.5*u,hy-4.5*u,1*u,1*u); c.fill()
        # smirk brow
        c.set_line_width(1.8*u); rgb(c,(0.2,0.22,0.3)); c.move_to(hx-1*u,hy-10*u); c.line_to(hx+10*u,hy-8*u); c.stroke()
    c.restore()

# ---------------- tree ----------------
def tree(c,x,y,s,t,sway=0,glowa=1.0,eye=0):
    u=s/100; rnd=random.Random(5)
    glow(c,x,y-60*u,95*u,(1,0.8,0.3),0.35*glowa)
    # trunk
    g=cairo.LinearGradient(x-14*u,0,x+14*u,0); g.add_color_stop_rgb(0,0.32,0.2,0.1); g.add_color_stop_rgb(0.5,0.5,0.33,0.16); g.add_color_stop_rgb(1,0.25,0.15,0.08)
    c.set_source(g); c.move_to(x-16*u,y); c.curve_to(x-8*u,y-25*u,x-12*u,y-45*u,x-6*u+sway*5*u,y-60*u); c.line_to(x+6*u+sway*5*u,y-60*u); c.curve_to(x+12*u,y-45*u,x+8*u,y-25*u,x+16*u,y); c.close_path(); c.fill()
    # roots + gold veins
    c.set_line_width(1.2*u)
    for k in range(7):
        a=0.6+math.sin(t*2+k)*0.3; c.set_source_rgba(1,0.85,0.35,a*glowa)
        sx=x-10*u+k*3.3*u; c.move_to(sx,y); c.curve_to(sx+rnd.uniform(-4,4)*u,y-15*u,sx+rnd.uniform(-4,4)*u,y-30*u,x+rnd.uniform(-5,5)*u+sway*4*u,y-55*u); c.stroke()
    for s_ in (-1,1):
        c.set_line_width(5*u); rgb(c,(0.35,0.22,0.1)); c.move_to(x+s_*10*u,y-2*u); c.curve_to(x+s_*20*u,y,x+s_*26*u,y+1*u,x+s_*32*u,y+2*u); c.stroke()
    # branches
    c.set_line_width(4*u); rgb(c,(0.38,0.24,0.12))
    for s_ in (-1,1):
        c.move_to(x+sway*5*u,y-55*u); c.curve_to(x+s_*15*u+sway*7*u,y-65*u,x+s_*25*u+sway*8*u,y-72*u,x+s_*38*u+sway*9*u,y-78*u); c.stroke()
    # canopy
    for k in range(140):
        ang=rnd.uniform(0,2*PI); rr=rnd.uniform(0,1)**0.6
        lx=x+math.cos(ang)*rr*62*u+sway*(10+rr*6)*u; ly=y-92*u+math.sin(ang)*rr*34*u
        tw=0.9+0.1*math.sin(t*4+k*1.7)
        col=(1.0*tw,(0.72+rnd.uniform(-0.1,0.12))*tw,0.18*tw)
        rgb(c,col); ell(c,lx,ly,rnd.uniform(6,10)*u,rnd.uniform(4,6)*u); c.fill()
        if k%9==0: glow(c,lx,ly,7*u,(1,0.95,0.6),0.5*tw*glowa)
    if eye>0:
        ex,ey=x,y-38*u; e=min(1,eye)
        glow(c,ex,ey,22*u*e,(1,0.9,0.4),0.9)
        rgb(c,(0.15,0.08,0.03)); ell(c,ex,ey,11*u,6*u*e); c.fill()
        rgb(c,(1,0.85,0.3)); ell(c,ex,ey,8*u,4.6*u*e); c.fill()
        rgb(c,(0.1,0.05,0.0)); ell(c,ex,ey,2.2*u,4*u*e); c.fill()

# ---------- organic helpers ----------
def taper(c,x0,y0,x1,y1,w0,w1,col,line=(0.12,0.07,0.05),lw=None,out=0):
    if out: taper(c,x0,y0,x1,y1,w0+out,w1+out,line)
    dx,dy=x1-x0,y1-y0; L=math.hypot(dx,dy)+1e-6; nx,ny=-dy/L,dx/L
    rgb(c,col)
    c.new_path(); c.move_to(x0+nx*w0/2,y0+ny*w0/2); c.line_to(x1+nx*w1/2,y1+ny*w1/2); c.line_to(x1-nx*w1/2,y1-ny*w1/2); c.line_to(x0-nx*w0/2,y0-ny*w0/2); c.close_path(); c.fill()
    c.arc(x0,y0,w0/2,0,2*PI); c.fill(); c.arc(x1,y1,w1/2,0,2*PI); c.fill()
def hand(c,x,y,r,ang,col=None):
    col=col or SKIN; c.save(); c.translate(x,y); c.rotate(ang)
    rgb(c,col); c.move_to(-r*0.7,-r*0.2); c.curve_to(-r*0.8,r*1.1,r*0.8,r*1.1,r*0.7,-r*0.2); c.curve_to(r*0.5,-r*0.7,-r*0.5,-r*0.7,-r*0.7,-r*0.2); c.fill_preserve()
    rgb(c,(0.12,0.07,0.05)); c.set_line_width(r*0.15); c.stroke(); c.restore()
CLOTH={'malli':((0.95,0.7,0.14),(0.93,0.68,0.12)),'bala':((0.25,0.62,0.3),(0.45,0.3,0.18)),'grandma':((0.62,0.1,0.18),(0.55,0.08,0.14)),'murugan':((0.97,0.97,0.95),(0.95,0.95,0.92))}

def person_side(c,who,x,y,h,t=0,phase=0.0,run=False,mouth=0,blink=0,expr='smile',seedr=0,dirn=1):
    """Side view, facing dirn (+1 right). phase in cycles."""
    u=h/100; lw=u*0.7; ph=phase*2*PI
    c.save(); c.translate(x,0); c.scale(dirn,1); c.translate(-x,0)
    A=0.75 if run else 0.45; K=1.1 if run else 0.7
    bob=abs(math.sin(ph))*(3 if run else 1.5)*u
    lean=0.12 if run else 0.03
    hip=(x,y-36*u-bob+ (2*u if run else 0))
    chub=1.25 if who=='bala' else 1.0
    top,bot=CLOTH[who]
    def leg(phi,near):
        th=A*math.sin(phi); kn=K*max(0,math.cos(phi))+0.08
        kx=hip[0]+math.sin(th)*18*u; ky=hip[1]+math.cos(th)*18*u
        sa=th-kn; ax=kx+math.sin(sa)*17*u; ay=ky+math.cos(sa)*17*u
        col=SKIN; o=1.4*u
        L_=(0.12,0.07,0.05)
        taper(c,hip[0],hip[1],kx,ky,7.5*u*chub+o,6*u+o,L_); taper(c,kx,ky,ax,ay,6*u+o,4.6*u+o,L_)
        taper(c,hip[0],hip[1],kx,ky,7.5*u*chub,6*u,col); taper(c,kx,ky,ax,ay,6*u,4.6*u,col)
        c.save(); c.translate(ax,ay); c.rotate(-sa*0.3)
        c.move_to(-2.5*u,-1.5*u); c.curve_to(-2.5*u,2.5*u,6*u,2.8*u,7*u,1.2*u); c.curve_to(7*u,-1*u,2*u,-2.2*u,-2.5*u,-1.5*u); c.close_path(); rgb(c,col); c.fill_preserve(); rgb(c,(0.12,0.07,0.05)); c.set_line_width(0.7*u); c.stroke(); c.restore()
        if who=='malli' and near:
            c.set_line_width(1.2*u); rgb(c,(0.95,0.75,0.25)); ell(c,ax,ay-2.5*u,3*u,1*u); c.stroke()
    def arm(phi,near):
        sx,sy=hip[0]+2*u+lean*20*u,hip[1]-24*u
        a=-(0.55 if not run else 0.9)*math.sin(phi); ex=sx+math.sin(a)*12*u; ey=sy+math.cos(a)*12*u
        fa=a+ (0.35 if not run else 1.3); hx_=ex+math.sin(fa)*11*u; hy_=ey+math.cos(fa)*11*u
        col=SKIN
        o=1.3*u; L_=(0.12,0.07,0.05)
        taper(c,sx,sy,ex,ey,5.5*u*chub+o,4.6*u+o,L_); taper(c,ex,ey,hx_,hy_,4.6*u+o,3.8*u+o,L_)
        taper(c,sx,sy,ex,ey,5.5*u*chub,4.6*u,col); taper(c,ex,ey,hx_,hy_,4.6*u,3.8*u,col)
        hand(c,hx_,hy_,2.6*u,-fa,col)
        if near: taper(c,sx,sy,sx+(ex-sx)*0.45,sy+(ey-sy)*0.45,7*u*chub,6*u,top)
    arm(ph+PI,False)
    if who=='malli':  # braid behind
        hx,hy=hip[0]+lean*30*u+3*u,hip[1]-41*u
        c.set_line_width(4.5*u); rgb(c,HAIR); c.set_line_cap(cairo.LINE_CAP_ROUND)
        sw=math.sin(ph)*2*u
        c.move_to(hx-8*u,hy-4*u); c.curve_to(hx-14*u,hy+8*u,hx-15*u-sw,hy+20*u,hx-16*u-sw,hy+30*u); c.stroke()
        rgb(c,(1,0.85,0.1)); ell(c,hx-16*u-sw,hy+31*u,2.6*u,1.7*u); c.fill()
    leg(ph+PI,False)
    leg(ph,True)
    # torso (side)
    tx=hip[0]+lean*14*u; ty=hip[1]
    if who=='malli':
        c.move_to(tx-6*u,ty-26*u); c.curve_to(tx+2*u,ty-28*u,tx+8*u,ty-24*u,tx+8*u,ty-12*u); c.line_to(tx+7*u,ty-6*u); c.line_to(tx-6*u,ty-6*u); c.curve_to(tx-8*u,ty-14*u,tx-8*u,ty-22*u,tx-6*u,ty-26*u); c.close_path(); fill_stroke(c,top,lw=lw)
        sw=math.sin(ph)*2*u
        c.move_to(tx-7*u,ty-8*u); c.line_to(tx+7*u,ty-8*u); c.curve_to(tx+11*u,ty,tx+14*u+sw,ty+6*u,tx+15*u+sw,ty+9*u); c.curve_to(tx+5*u,ty+11*u,tx-8*u,ty+11*u,tx-13*u+sw,ty+9*u); c.curve_to(tx-12*u,ty+2*u,tx-9*u,ty-4*u,tx-7*u,ty-8*u); c.close_path(); fill_stroke(c,bot,lw=lw)
        rgb(c,(0.75,0.2,0.15)); c.move_to(tx-13*u+sw,ty+8*u); c.curve_to(tx-8*u,ty+10*u,tx+5*u,ty+10*u,tx+15*u+sw,ty+8*u); c.set_line_width(1.6*u); c.stroke()
    else:
        w=9*u*chub
        c.move_to(tx-w*0.8,ty-26*u); c.curve_to(tx+w*0.4,ty-28*u,tx+w*1.1,ty-22*u,tx+w*1.05,ty-8*u); c.curve_to(tx+w,ty-2*u,tx+w*0.8,ty+1*u,tx+w*0.6,ty+2*u); c.line_to(tx-w*0.8,ty+2*u); c.curve_to(tx-w*1.05,ty-8*u,tx-w*1.05,ty-20*u,tx-w*0.8,ty-26*u); c.close_path(); fill_stroke(c,top,lw=lw)
        if who=='bala':
            rgb(c,(0.85,0.95,0.8))
            for k in range(4): c.rectangle(tx-w,ty-22*u+k*5.5*u,w*2,1.6*u); c.fill()
            c.move_to(tx-w*0.8,ty); c.line_to(tx+w*0.7,ty); c.line_to(tx+w*0.75,ty+8*u); c.line_to(tx-w*0.85,ty+8*u); c.close_path(); fill_stroke(c,bot,lw=lw)
    if seedr: seed(c,tx+11*u,ty-18*u,seedr*u,t)
    arm(ph,True)
    # head (profile)
    hx,hy=tx+3*u+lean*10*u,ty-40*u; r=13.5*u*(1.05 if who=='bala' else 1)
    taper(c,tx+1*u,ty-27*u,hx,hy+r*0.6,6*u,5.5*u,SKIN)
    c.set_source(shade_grad(c,hx-r,hy,hx+r,hy,SKIN,0.85))
    c.move_to(hx-r*0.95,hy); c.curve_to(hx-r*1.0,hy-r*1.2,hx+r*0.9,hy-r*1.25,hx+r*0.95,hy-r*0.25)
    c.curve_to(hx+r*1.18,hy+r*0.05,hx+r*1.12,hy+r*0.2,hx+r*0.98,hy+r*0.28)   # nose
    c.curve_to(hx+r*1.0,hy+r*0.5,hx+r*0.95,hy+r*0.62,hx+r*0.82,hy+r*0.78)
    c.curve_to(hx+r*0.6,hy+r*1.05,hx-r*0.3,hy+r*1.1,hx-r*0.7,hy+r*0.7)
    c.curve_to(hx-r*0.95,hy+r*0.4,hx-r*0.95,hy+r*0.2,hx-r*0.95,hy); c.close_path(); c.fill_preserve(); rgb(c,(0.12,0.07,0.05)); c.set_line_width(lw); c.stroke()
    rgb(c,SKIN_D); ell(c,hx-r*0.12,hy+r*0.12,r*0.16,r*0.24); c.fill()
    ex,ey=hx+r*0.52,hy-r*0.02
    if blink>0.6:
        c.set_line_width(r*0.07); rgb(c,(0.1,0.06,0.05)); c.move_to(ex-r*0.14,ey); c.line_to(ex+r*0.12,ey+r*0.03); c.stroke()
    else:
        rgb(c,(1,1,1)); ell(c,ex,ey,r*0.13,r*0.2); c.fill(); rgb(c,(0.05,0.03,0.02)); ell(c,ex+r*0.05,ey,r*0.08,r*0.13); c.fill(); rgb(c,(1,1,1)); ell(c,ex+r*0.07,ey-r*0.06,r*0.03,r*0.03); c.fill()
    c.set_line_width(r*0.07); rgb(c,(0.08,0.05,0.04)); c.move_to(ex-r*0.15,ey-r*0.3); c.curve_to(ex,ey-r*0.38,ex+r*0.12,ey-r*0.36,ex+r*0.2,ey-r*0.3); c.stroke()
    rgb(c,(0.85,0.45,0.4),0.3); ell(c,hx+r*0.45,hy+r*0.35,r*0.15,r*0.09); c.fill()
    c.set_line_width(r*0.06); rgb(c,(0.3,0.1,0.08)); c.move_to(hx+r*0.72,hy+r*0.55); c.curve_to(hx+r*0.8,hy+r*0.62,hx+r*0.88,hy+r*0.6,hx+r*0.92,hy+r*0.55); c.stroke()
    if who=='malli':
        rgb(c,HAIR); c.move_to(hx-r*0.98,hy+r*0.35); c.curve_to(hx-r*1.1,hy-r*1.3,hx+r*0.95,hy-r*1.35,hx+r*0.9,hy-r*0.45); c.curve_to(hx+r*0.5,hy-r*0.72,hx,hy-r*0.6,hx-r*0.35,hy-r*0.15); c.curve_to(hx-r*0.5,hy+r*0.15,hx-r*0.7,hy+r*0.35,hx-r*0.98,hy+r*0.35); c.fill()
        rgb(c,(1,0.85,0.1)); ell(c,hx-r*0.85,hy+r*0.25,r*0.14,r*0.1); c.fill()
    elif who=='bala':
        rgb(c,HAIR); c.move_to(hx-r,hy+r*0.1)
        for k in range(7): ang=PI*0.95+k*PI/7; c.line_to(hx+math.cos(ang)*r*1.2,hy-r*0.1+math.sin(ang)*r*1.15); c.line_to(hx+math.cos(ang+PI/14)*r*0.92,hy-r*0.15+math.sin(ang+PI/14)*r*0.88)
        c.line_to(hx+r*0.8,hy-r*0.5); c.curve_to(hx+r*0.2,hy-r*0.5,hx-r*0.3,hy-r*0.2,hx-r,hy+r*0.1); c.fill()
        c.set_line_width(r*0.07); rgb(c,(0.15,0.12,0.1)); ell(c,ex+r*0.02,ey,r*0.24,r*0.24); c.stroke(); c.move_to(ex-r*0.22,ey); c.line_to(hx-r*0.05,hy); c.stroke()
    c.restore()

def person_sit(c,who,x,y,h,t=0,mouth=0,blink=0,expr='smile',look=(0,0),arm=None,stir=None):
    """Cross-legged on the floor; (x,y) = floor under the body."""
    u=h/100; top,bot=CLOTH[who]
    rgb(c,(0,0,0),0.25); ell(c,x,y,24*u,4*u); c.fill()
    c.move_to(x-23*u,y-2*u); c.curve_to(x-24*u,y-14*u,x-8*u,y-17*u,x,y-15*u); c.curve_to(x+8*u,y-17*u,x+24*u,y-14*u,x+23*u,y-2*u); c.curve_to(x+10*u,y+2*u,x-10*u,y+2*u,x-23*u,y-2*u); c.close_path(); fill_stroke(c,bot,lw=u*0.7)
    rgb(c,(0.85,0.65,0.2)); c.set_line_width(1.6*u); c.move_to(x-22*u,y-3*u); c.curve_to(x-10*u,y,x+10*u,y,x+22*u,y-3*u); c.stroke()
    rgb(c,SKIN_D); ell(c,x-14*u,y-3*u,4*u,2*u); c.fill(); ell(c,x+14*u,y-3*u,4*u,2*u); c.fill()
    # upper body drawn with standard person, legs hidden by lap
    c.save(); c.rectangle(x-200*u,y-200*u,400*u,186*u); c.clip()
    person(c,who,x,y+27*u,h,t=t,mouth=mouth,blink=blink,expr=expr,look=look,arm=arm,stick=False)
    c.restore()

# ---------- real leaves + better tree ----------
def leaf(c,x,y,L,ang,shade=1.0,a=1.0):
    c.save(); c.translate(x,y); c.rotate(ang)
    g=cairo.LinearGradient(0,-L*0.3,0,L*0.3); g.add_color_stop_rgba(0,1.0*shade,0.88*shade,0.35*shade,a); g.add_color_stop_rgba(1,0.85*shade,0.58*shade,0.08*shade,a)
    c.set_source(g); c.move_to(0,0); c.curve_to(L*0.3,-L*0.36,L*0.72,-L*0.3,L,0); c.curve_to(L*0.72,L*0.3,L*0.3,L*0.36,0,0); c.close_path(); c.fill()
    c.set_line_width(max(0.6,L*0.04)); c.set_source_rgba(0.6*shade,0.38*shade,0.05,a*0.8); c.move_to(0,0); c.line_to(L*0.9,0); c.stroke()
    c.restore()
def tree2(c,x,y,s,t,sway=0,glowa=1.0,eye=0):
    u=s/100; rnd=random.Random(11)
    glow(c,x,y-70*u,110*u,(1,0.8,0.3),0.32*glowa)
    tips=[]
    def branch(x0,y0,ang,L,w,depth,h0):
        sw=sway*0.10*(h0+1)
        x1=x0+math.sin(ang+sw)*L; y1=y0-math.cos(ang+sw)*L
        g=cairo.LinearGradient(x0-w,0,x0+w,0); g.add_color_stop_rgb(0,0.28,0.17,0.08); g.add_color_stop_rgb(0.5,0.48,0.31,0.15); g.add_color_stop_rgb(1,0.24,0.14,0.07)
        dx,dy=x1-x0,y1-y0; Ln=math.hypot(dx,dy)+1e-6; nx,ny=-dy/Ln,dx/Ln; w1=w*0.62
        c.set_source(g); c.move_to(x0+nx*w/2,y0+ny*w/2); c.curve_to(x0+dx*0.5+nx*w*0.45,y0+dy*0.5+ny*w*0.45,x1+nx*w1/2,y1+ny*w1/2,x1+nx*w1/2,y1+ny*w1/2)
        c.line_to(x1-nx*w1/2,y1-ny*w1/2); c.curve_to(x1-nx*w1/2,y1-ny*w1/2,x0+dx*0.5-nx*w*0.45,y0+dy*0.5-ny*w*0.45,x0-nx*w/2,y0-ny*w/2); c.close_path(); c.fill()
        c.arc(x1,y1,w1/2,0,2*PI); c.fill()
        if depth==0: tips.append((x1,y1,ang+sw)); return
        n=2 if depth>1 else 3
        for k in range(n):
            na=ang+(-0.55+1.1*k/(n-1))+rnd.uniform(-0.15,0.15)
            branch(x1,y1,na,L*rnd.uniform(0.62,0.78),w1,depth-1,h0+1)
    # trunk with root flare
    rgb(c,(0.3,0.19,0.09))
    c.move_to(x-22*u,y+2*u); c.curve_to(x-11*u,y-6*u,x-9*u,y-18*u,x-8*u,y-40*u); c.line_to(x+8*u,y-40*u); c.curve_to(x+9*u,y-18*u,x+11*u,y-6*u,x+22*u,y+2*u); c.close_path(); c.fill()
    c.set_line_width(1.1*u)
    for k in range(6):
        a_=0.55+0.4*math.sin(t*2.2+k); c.set_source_rgba(1,0.85,0.35,a_*glowa); sx=x-14*u+k*5.6*u
        c.move_to(sx,y); c.curve_to(sx*0.7+x*0.3,y-14*u,x+rnd.uniform(-4,4)*u,y-26*u,x+rnd.uniform(-3,3)*u,y-40*u); c.stroke()
    for ang in (-0.62,-0.18,0.25,0.68):
        branch(x+ang*8*u,y-38*u,ang*0.9,26*u,9*u,3,0)
    # leaves at the tips
    for i,(tx,ty,ta) in enumerate(tips):
        for k in range(11):
            la=ta+rnd.uniform(-2.2,2.2)-PI/2; dist=rnd.uniform(2,13)*u
            lx=tx+math.cos(la)*dist; ly=ty+math.sin(la)*dist*0.8
            tw=0.95+0.12*math.sin(t*4+i*1.3+k)
            leaf(c,lx,ly,rnd.uniform(7,11)*u,la+rnd.uniform(-0.5,0.5)+math.sin(t*3+k)*0.06,shade=tw)
        if i%2==0: glow(c,tx,ty,14*u,(1,0.95,0.6),0.35*glowa*(0.7+0.3*math.sin(t*3+i)))
    if eye>0:
        ex,ey=x,y-24*u; e=min(1,eye)
        glow(c,ex,ey,26*u*e,(1,0.9,0.4),0.9)
        rgb(c,(0.15,0.08,0.03)); ell(c,ex,ey,10*u,5.5*u*e); c.fill(); rgb(c,(1,0.85,0.3)); ell(c,ex,ey,7.5*u,4.2*u*e); c.fill(); rgb(c,(0.1,0.05,0)); ell(c,ex,ey,2*u,3.8*u*e); c.fill()

def person_back(c,who,x,y,h,t=0,arms=0.0):
    """Seen from behind (facing into the picture). arms 0..1 raise."""
    u=h/100; top,bot=CLOTH[who]; hx,hy=x,y-77*u; r=14*u
    for s in (-1,1):
        sx=hx+s*9.5*u; sy=y-59*u; a=0.15+arms*2.3
        ex=sx+s*math.sin(a)*20*u; ey=sy+math.cos(a)*20*u*(1 if a<PI/2 else 1)
        taper(c,sx,sy,ex,ey,6*u,4.5*u,SKIN); hand(c,ex,ey,3*u,PI if arms>0.5 else 0)
        taper(c,sx,sy,sx+(ex-sx)*0.4,sy+(ey-sy)*0.4,8*u,6.5*u,top)
    shy=y-62*u
    c.move_to(hx-9*u,shy); c.curve_to(hx-3*u,shy-1.5*u,hx+3*u,shy-1.5*u,hx+9*u,shy); c.curve_to(hx+11.5*u,shy+5*u,hx+11.5*u,shy+10*u,hx+11*u,shy+14*u); c.line_to(hx-11*u,shy+14*u); c.curve_to(hx-11.5*u,shy+10*u,hx-11.5*u,shy+5*u,hx-9*u,shy); c.close_path(); fill_stroke(c,top,lw=0.7*u)
    hem=shy+31*u
    c.move_to(hx-10*u,shy+12*u); c.line_to(hx+10*u,shy+12*u); c.curve_to(hx+13*u,shy+20*u,hx+17*u,hem-4*u,hx+18*u,hem); c.curve_to(hx+8*u,hem+3*u,hx-8*u,hem+3*u,hx-18*u,hem); c.curve_to(hx-17*u,hem-4*u,hx-13*u,shy+20*u,hx-10*u,shy+12*u); c.close_path(); fill_stroke(c,bot,lw=0.7*u)
    rgb(c,SKIN); ell(c,hx-r*0.98,hy+r*0.1,r*0.17,r*0.24); c.fill(); ell(c,hx+r*0.98,hy+r*0.1,r*0.17,r*0.24); c.fill()
    rgb(c,HAIR); ell(c,hx,hy,r,r*1.05); c.fill()
    c.set_line_width(r*0.04); rgb(c,(0.25,0.22,0.22)); c.move_to(hx,hy-r*1.0); c.line_to(hx,hy+r*0.6); c.stroke()
    for s in (-1,1):
        bx=hx+s*r*0.45; c.set_line_width(r*0.32); rgb(c,HAIR); c.set_line_cap(cairo.LINE_CAP_ROUND)
        c.move_to(bx,hy+r*0.5); c.curve_to(bx+s*r*0.1,hy+r*1.4,bx,hy+r*2.2,bx+s*r*0.05,hy+r*2.9); c.stroke()
        rgb(c,(1,0.85,0.1)); ell(c,bx+s*r*0.05,hy+r*2.95,r*0.2,r*0.13); c.fill()

def leaf(c,x,y,L,ang,col=(1,0.8,0.25),a=1.0,vein=True,shade=None):
    if shade is not None: col=(min(1,shade),0.8*shade,0.25*shade); vein=L>14
    c.save(); c.translate(x,y); c.rotate(ang)
    c.move_to(0,0); c.curve_to(L*0.25,-L*0.32,L*0.75,-L*0.28,L,0); c.curve_to(L*0.75,L*0.28,L*0.25,L*0.32,0,0); c.close_path()
    g=cairo.LinearGradient(0,-L*0.3,0,L*0.3); g.add_color_stop_rgba(0,min(1,col[0]*1.05),min(1,col[1]*1.12),min(1,col[2]*1.3),a); g.add_color_stop_rgba(1,col[0]*0.78,col[1]*0.7,col[2]*0.5,a)
    c.set_source(g); c.fill_preserve(); c.set_source_rgba(0.55,0.35,0.05,0.7*a); c.set_line_width(max(0.6,L*0.03)); c.stroke()
    if vein:
        c.set_source_rgba(0.7,0.45,0.08,0.8*a); c.set_line_width(max(0.5,L*0.035)); c.move_to(L*0.05,0); c.line_to(L*0.92,0); c.stroke()
        for k in range(3):
            px=L*(0.25+k*0.22); c.move_to(px,0); c.line_to(px+L*0.12,-L*0.13); c.stroke(); c.move_to(px,0); c.line_to(px+L*0.12,L*0.13); c.stroke()
    c.restore()
_TREE=None
def _tree_struct():
    global _TREE
    if _TREE: return _TREE
    R=random.Random(11); br=[]; tips=[]
    def grow(x,y,ang,L,w,d):
        x2=x+math.sin(ang)*L; y2=y-math.cos(ang)*L; br.append((x,y,x2,y2,w,d))
        if d>=5 or L<6: tips.append((x2,y2,d)); return
        n=2 if d<2 else R.choice((2,3))
        for i in range(n):
            na=ang+(i-(n-1)/2)*R.uniform(0.45,0.75)+R.uniform(-0.15,0.15); grow(x2,y2,na,L*R.uniform(0.68,0.8),w*0.66,d+1)
    grow(0,-58,0,22,9,0)
    for k in range(2): grow(0,-50,(k*2-1)*0.9,20,6,1)
    leaves=[]
    for (x,y,d) in tips:
        for j in range(R.randint(5,8)):
            leaves.append((x+R.uniform(-9,9),y+R.uniform(-8,6),R.uniform(7,10.5),R.uniform(0,2*PI),R.uniform(-0.06,0.06),R.random()*6))
    for (x0,y0,x1,y1,w,d) in br:
        if d>=3:
            for j in range(2): f=R.random(); leaves.append((x0+(x1-x0)*f+R.uniform(-5,5),y0+(y1-y0)*f+R.uniform(-5,5),R.uniform(6,9),R.uniform(0,2*PI),R.uniform(-0.06,0.06),R.random()*6))
    _TREE=(br,leaves); return _TREE
def tree(c,x,y,s,t,sway=0,glowa=1.0,eye=0):
    u=s/100; br,leaves=_tree_struct()
    glow(c,x,y-75*u,110*u,(1,0.8,0.3),0.35*glowa)
    def P(px,py): k=max(0,-(py+58))/80.0; return x+(px+sway*12*k*k)*u, y+py*u
    g=cairo.LinearGradient(x-14*u,0,x+14*u,0); g.add_color_stop_rgb(0,0.3,0.18,0.09); g.add_color_stop_rgb(0.5,0.5,0.33,0.16); g.add_color_stop_rgb(1,0.24,0.14,0.07)
    c.set_source(g); c.move_to(x-16*u,y); c.curve_to(x-8*u,y-25*u,x-12*u,y-45*u,x-7*u,y-60*u); c.line_to(x+7*u,y-60*u); c.curve_to(x+12*u,y-45*u,x+8*u,y-25*u,x+16*u,y); c.close_path(); c.fill()
    rnd=random.Random(5); c.set_line_width(1.2*u)
    for k in range(7):
        a_=0.6+math.sin(t*2+k)*0.3; c.set_source_rgba(1,0.85,0.35,a_*glowa); sx=x-10*u+k*3.3*u
        c.move_to(sx,y); c.curve_to(sx+rnd.uniform(-4,4)*u,y-15*u,sx+rnd.uniform(-4,4)*u,y-30*u,x+rnd.uniform(-5,5)*u,y-56*u); c.stroke()
    for s_ in (-1,1):
        c.set_line_width(5*u); rgb(c,(0.33,0.2,0.1)); c.move_to(x+s_*10*u,y-2*u); c.curve_to(x+s_*20*u,y,x+s_*26*u,y+1*u,x+s_*32*u,y+2*u); c.stroke()
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    for (x0,y0,x1,y1,w,d) in br:
        X0,Y0=P(x0,y0); X1,Y1=P(x1,y1); c.set_line_width(w*u); rgb(c,(0.36+d*0.02,0.22+d*0.015,0.11)); c.move_to(X0,Y0); c.line_to(X1,Y1); c.stroke()
    for i,(lx,ly,L,ang,da,ph) in enumerate(leaves):
        X,Y=P(lx,ly); tw=0.9+0.1*math.sin(t*4+ph)
        leaf(c,X,Y,L*u,ang+math.sin(t*2.2+ph)*0.15,(1.0*tw,0.78*tw,0.2),vein=(L*u>14))
        if i%11==0: glow(c,X,Y,8*u,(1,0.95,0.6),0.45*tw*glowa)
    if eye>0:
        ex,ey=x,y-38*u; e=min(1,eye)
        glow(c,ex,ey,22*u*e,(1,0.9,0.4),0.9); rgb(c,(0.15,0.08,0.03)); ell(c,ex,ey,11*u,6*u*e); c.fill()
        rgb(c,(1,0.85,0.3)); ell(c,ex,ey,8*u,4.6*u*e); c.fill(); rgb(c,(0.1,0.05,0.0)); ell(c,ex,ey,2.2*u,4*u*e); c.fill()
