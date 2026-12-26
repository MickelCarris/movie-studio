import sys, math, json, subprocess, numpy as np, cv2, cairocffi as cairo, soundfile as sf
import art, bgs
from art import rgb, ell, glow, person, crow, tree, seed, PI
import os, importlib
PART=os.environ.get('PART','1'); SH=importlib.import_module('shots'+PART); SHOTS=SH.SHOTS; VO=os.environ.get('VO_DIR') or ('vo' if PART=='1' else 'vo'+PART)
W,H,FPS=1280,720,30
def load_plan():
    plan=[]; t=0
    for sid,kind,d,sp,line,ex in SHOTS:
        env=None; lead=0
        if line:
            a,sr=sf.read(f'{VO}/{sid}.wav'); vd=len(a)/sr; lead=0.25
            d=vd+lead+(0.75 if sp=='Narrator' else 0.4)+ex.get('hold',0)+ex.get('tail',0)
            hop=sr//FPS; n=len(a)//hop
            rms=np.array([np.sqrt((a[i*hop:(i+1)*hop]**2).mean()) for i in range(n)])
            rms=np.convolve(rms,[0.25,0.5,0.25],'same'); env=list(np.clip(rms/(rms.max()+1e-9)*1.6,0,1))
        plan.append(dict(sid=sid,kind=kind,d=d,sp=sp,line=line,ex=ex,t0=t,env=env,lead=lead)); t+=d
    return plan,t
def blink_at(t,seed_=0):
    p=(t+seed_*0.77)%3.3; return 1.0 if p<0.12 else 0.0
def mouth_at(s,t):
    if not s['env']: return 0
    i=int((t-s['lead'])*FPS)
    return s['env'][i] if 0<=i<len(s['env']) else 0
def cam_bg(name,z,cx,cy,blur=False):
    src=bgs.get(name,blur); S=bgs.SS
    M=np.float32([[S/z,0,(cx-640/z)*S],[0,S/z,(cy-360/z)*S]])
    return cv2.warpAffine(src,M,(W,H),flags=cv2.INTER_LINEAR|cv2.WARP_INVERSE_MAP,borderMode=cv2.BORDER_REFLECT)
def blank(col):
    a=np.zeros((H,W,4),np.uint8); a[...,0]=int(col[2]*255); a[...,1]=int(col[1]*255); a[...,2]=int(col[0]*255); a[...,3]=255; return a
def ctx_for(a,z=1,cx=640,cy=360):
    s=cairo.ImageSurface.create_for_data(memoryview(a.reshape(-1)),cairo.FORMAT_ARGB32,W,H); c=cairo.Context(s)
    c.translate(640,360); c.scale(z,z); c.translate(-cx,-cy); return s,c
def ease(x): x=min(1,max(0,x)); return x*x*(3-2*x)
def fog(c,t,col=(0.8,0.85,1),a=0.12,y=560):
    for k in range(6):
        x=((k*260+t*25*(1+k%3*0.3))%1700)-200; glow(c,x,y+(k%3)*40,260,col,a)
EXPR={'Malli':'surprised','Bala':'surprised','Grandma':'worried','Murugan':'angry','Kaakai':None}
WHO={'Malli':'malli','Bala':'bala','Grandma':'grandma','Murugan':'murugan'}
def frame(s,t):
    k=s['kind']; ex=s['ex']; d=s['d']; p=t/d; m=mouth_at(s,t)
    if k=='cu':
        sp=s['sp']; z=1.0+0.045*p
        a=cam_bg(ex['bg'],1.0+0.02*p,640,330,blur=True); sf_,c=ctx_for(a,z,640,360)
        if ex['bg']=='kitchen': glow(c,320,300,500,(1,0.75,0.3),0.25)
        if sp=='Kaakai':
            if ex.get('wall'):
                rgb(c,(0.45,0.42,0.4)); c.rectangle(0,630,1280,90); c.fill(); rgb(c,(0.35,0.32,0.3)); c.set_line_width(3)
                for xx in range(0,1280,110): c.move_to(xx,630); c.line_to(xx,720); c.stroke()
                c.move_to(0,675); c.line_to(1280,675); c.stroke()
            elif ex['bg']=='bedroom':
                rgb(c,(0.35,0.24,0.15)); c.rectangle(0,620,1280,100); c.fill()
            else:
                c.set_line_width(46); rgb(c,(0.25,0.15,0.08)); c.move_to(0,640); c.curve_to(400,610,800,630,1280,600); c.stroke()
            crow(c,520,640,560,t,mouth=m,blink=blink_at(t,2))
        else:
            expr=EXPR[sp]
            if sp=='Malli' and s['sid'] in ('s27',): expr='smile'
            if sp=='Bala' and s['sid']=='s15': expr='worried'
            if sp=='Grandma' and s['sid']=='s24': expr='worried'
            if ex.get('dazed'): expr='dazed'
            if s['sid']=='s34': expr='surprised'
            expr=ex.get('expr',expr)
            look=(0.35,0) if sp in ('Malli',) else (-0.35,0)
            person(c,WHO[sp],640,1185,1110,t=t,mouth=m,blink=blink_at(t,len(sp)),expr=expr,look=look,seedr=(3.4 if ex.get('seed') else 0),arm={-1:0.1,1:0.1})
            if ex['bg']=='kitchen' and ex.get('seed'): glow(c,700,640,300,(1,0.8,0.3),0.25)
        return a
    if k=='well_cu':
        a=blank((0.02,0.03,0.07)); sf_,c=ctx_for(a,1+0.08*p)
        g=cairo.RadialGradient(640,360,40,640,360,520); g.add_color_stop_rgb(0,0.05,0.08,0.12); g.add_color_stop_rgb(0.6,0.03,0.04,0.07); g.add_color_stop_rgb(1,0.25,0.25,0.3)
        c.set_source(g); c.arc(640,360,520,0,2*PI); c.fill()
        for i in range(36):
            ang=i*2*PI/36; rgb(c,(0.32+0.05*(i%3),0.32,0.36)); c.save(); c.translate(640+math.cos(ang)*470,360+math.sin(ang)*470); c.rotate(ang); c.rectangle(-45,-38,90,76); c.fill(); c.restore()
        rgb(c,(0.04,0.08,0.12)); c.arc(640,360,300,0,2*PI); c.fill()
        for j in range(4):
            r=((t*60+j*75)%300); c.set_line_width(2.5); c.set_source_rgba(1,0.85,0.4,0.5*(1-r/300)); ell(c,640,360,r,r*0.9); c.stroke()
        seed(c,640,360,26,t)
        glow(c,640,360,320,(1,0.75,0.3),0.15+0.08*math.sin(t*3))
        return a
    if k=='village_night':
        a=cam_bg('village_night',1.02+0.06*p,640+20*p,380); sf_,c=ctx_for(a,1.02+0.06*p,640+20*p,380)
        fog(c,t,a=0.10,y=590)
        if s['sid']=='s02':
            glow(c,600,628,60,(1,0.8,0.3),0.35+0.2*math.sin(t*3))
        return a
    if k in ('forest_walk','forest_kneel','crow_land'):
        z={'forest_walk':1.0+0.05*p,'forest_kneel':1.55+0.05*p,'crow_land':1.12}[k]; cx={'forest_walk':640,'forest_kneel':780,'crow_land':700}[k]
        cy=560 if k=='forest_kneel' else 400
        a=cam_bg('forest',z,cx,cy); sf_,c=ctx_for(a,z,cx,cy)
        if k=='forest_walk':
            x=380+330*min(1,p*1.12); art.person_side(c,'malli',x,640,300,t=t,phase=(t*0.95 if p<0.89 else round(0.89*d*0.95*2)/2),blink=blink_at(t,1))
            rgb(c,(0.55,0.55,0.5)); ell(c,820,655,40,12); c.fill(); glow(c,820,652,40,(1,0.8,0.3),0.4+0.3*math.sin(t*4))
        elif k=='forest_kneel':
            sx=820+90*ease((t-1.0)/1.4)
            glow(c,820,650,60,(1,0.8,0.3),0.4+0.5*ease((t-1.0)/1.4))
            seed(c,820,648,9,t) if t>1.3 else None
            rgb(c,(0.55,0.55,0.5)); ell(c,sx,655,46,14); c.fill(); rgb(c,(0.4,0.4,0.36)); ell(c,sx,652,30,8); c.fill()
            person(c,'malli',730,670,330,t=t,pose='kneel',expr='surprised',look=(0.6,0.6),arm={-1:0.6,1:1.1},blink=blink_at(t))
        else:
            c.set_line_width(26); rgb(c,(0.2,0.12,0.06)); c.move_to(520,470); c.curve_to(700,455,860,470,1100,440); c.stroke()
            q=ease(p/0.6); x=1250-420*q; y=180+280*q-40*math.sin(q*PI)
            crow(c,x,y,190,t,flap=(math.sin(t*22)*0.8 if q<1 else 0),look=-1,blink=blink_at(t,3))
        return a
    if k=='stone_cu':
        a=blank((0.22,0.18,0.1)); sf_,c=ctx_for(a,1+0.06*p)
        for i in range(300):
            rr=np.random.default_rng(i); rgb(c,(0.3+rr.random()*0.15,0.24+rr.random()*0.1,0.12)); ell(c,rr.random()*1280,rr.random()*720,rr.uniform(3,12),rr.uniform(2,8)); c.fill()
        pul=0.5+0.5*math.sin(t*4)
        glow(c,640,380,330,(1,0.75,0.25),0.35+0.35*pul)
        g=cairo.RadialGradient(600,330,20,640,380,330); g.add_color_stop_rgb(0,0.65,0.65,0.6); g.add_color_stop_rgb(1,0.38,0.38,0.35)
        c.set_source(g); c.move_to(340,380); c.curve_to(460,230,820,230,940,380); c.curve_to(820,530,460,530,340,380); c.fill()
        rgb(c,(0.28,0.28,0.26)); ell(c,640,380,90,90); c.fill(); rgb(c,(0.2,0.2,0.18)); ell(c,640,380,38,38); c.fill()
        c.set_line_width(3); c.set_source_rgba(1,0.85,0.35,0.5+0.5*pul); c.move_to(340,380); c.curve_to(460,230,820,230,940,380); c.curve_to(820,530,460,530,340,380); c.stroke()
        return a
    if k=='seed_cu':
        a=blank((0.15,0.1,0.06)); sf_,c=ctx_for(a,1+0.08*p)
        glow(c,640,380,500,(1,0.6,0.2),0.25)
        rgb(c,art.SKIN); ell(c,640,470,300,130); c.fill(); rgb(c,art.SKIN_D); c.set_line_width(4); ell(c,640,470,300,130); c.stroke()
        seed(c,640,380,95,t,sym=ease(p*1.4))
        return a
    if k=='lane_run':
        a=cam_bg('lane',1.0,640+60*p,380); sf_,c=ctx_for(a,1.0,640+60*p,380)
        x=150+1000*p; art.person_side(c,'malli',x,650,300,t=t,phase=t*2.0,run=True,seedr=3,blink=blink_at(t))
        return a
    if k=='pot_cu':
        a=blank((0.12,0.06,0.03)); sf_,c=ctx_for(a,1+0.05*p)
        for i in range(9):
            fx=520+i*30; fh=120+50*math.sin(t*13+i*1.7)
            g=cairo.LinearGradient(0,690,0,690-fh); g.add_color_stop_rgba(0,1,0.5,0.05,0.95); g.add_color_stop_rgba(1,1,0.9,0.3,0)
            c.set_source(g); c.move_to(fx-30,690); c.curve_to(fx-20,690-fh*0.5,fx,690-fh*0.7,fx,690-fh); c.curve_to(fx+5,690-fh*0.6,fx+25,690-fh*0.4,fx+30,690); c.fill()
        glow(c,640,600,300,(1,0.55,0.15),0.5)
        g=cairo.LinearGradient(380,0,900,0); g.add_color_stop_rgb(0,0.5,0.32,0.08); g.add_color_stop_rgb(0.35,1,0.82,0.4); g.add_color_stop_rgb(1,0.45,0.28,0.06)
        c.set_source(g); ell(c,640,420,270,200); c.fill()
        rgb(c,(0.6,0.4,0.1)); ell(c,640,250,200,40); c.fill(); rgb(c,(0.95,0.93,0.85)); ell(c,640,252,180,32); c.fill()
        for i in range(14):
            rr=np.random.default_rng(i); ph=(t*1.8+rr.random())%1; bx=480+rr.random()*320; by=252+rr.uniform(-18,18)
            c.set_line_width(2); rgb(c,(0.8,0.78,0.7)); ell(c,bx,by,14*ph,8*ph); c.stroke()
        for i in range(5):
            ph=(t*0.35+i*0.2)%1; glow(c,560+i*40+math.sin(t+i)*30,230-ph*260,70,(1,1,1),0.18*(1-ph))
        return a
    if k=='kitchen_stir':
        a=cam_bg('kitchen',1.15,640,420); sf_,c=ctx_for(a,1.15,640,420)
        frz=t>1.5
        if frz: glow(c,300,330,int(420*ease((t-1.5)/0.8)),(1,0.8,0.3),0.6)
        # low clay stove with fire and the brass pot
        for i_ in range(6):
            fh=40+18*math.sin(t*13+i_*1.9); fx=735+i_*14
            g=cairo.LinearGradient(0,615,0,615-fh); g.add_color_stop_rgba(0,1,0.5,0.05,0.95); g.add_color_stop_rgba(1,1,0.9,0.3,0); c.set_source(g)
            c.move_to(fx-12,615); c.curve_to(fx-8,615-fh*0.5,fx,615-fh*0.7,fx,615-fh); c.curve_to(fx+3,615-fh*0.6,fx+10,615-fh*0.4,fx+12,615); c.fill()
        glow(c,770,600,140,(1,0.55,0.15),0.45)
        rgb(c,(0.55,0.32,0.2)); c.move_to(690,640); c.curve_to(690,590,700,570,712,565); c.line_to(828,565); c.curve_to(840,570,850,590,850,640); c.close_path(); c.fill()
        rgb(c,(0.25,0.12,0.06)); c.move_to(740,640); c.curve_to(740,610,800,610,800,640); c.fill()
        g=cairo.LinearGradient(705,0,835,0); g.add_color_stop_rgb(0,0.55,0.36,0.1); g.add_color_stop_rgb(0.4,1,0.82,0.4); g.add_color_stop_rgb(1,0.5,0.3,0.08)
        c.set_source(g); ell(c,770,530,72,48); c.fill(); rgb(c,(0.6,0.4,0.1)); ell(c,770,488,50,11); c.fill(); rgb(c,(0.95,0.93,0.85)); ell(c,770,489,44,8); c.fill()
        for i_ in range(3): glow(c,760+i_*12,470-((t*0.4+i_*0.33)%1)*120,40,(1,1,1),0.15)
        aa=(1.25+0.25*math.sin(t*6)) if not frz else 1.25
        person_sit=art.person_sit; h_=430; u_=h_/100; x_,y_=560,640
        person_sit(c,'grandma',x_,y_,h_,t=t,expr=('worried' if frz else 'smile'),look=((-0.8,0) if frz else (0.6,0.4)),arm={1:aa,-1:0.3},blink=blink_at(t))
        shy=y_+27*u_-62*u_+math.sin(t*2.2)*0.6*u_; hxx=x_+9.5*u_+math.sin(aa)*20*u_; hyy=shy+3*u_+math.cos(aa)*20*u_
        c.set_line_width(5); rgb(c,(0.45,0.3,0.15)); c.move_to(hxx,hyy); c.line_to(770+18*math.sin(t*6)*(0 if frz else 1),495); c.stroke()
        return a
    if k=='photo_cu':
        a=blank((0.3,0.18,0.1)); sf_,c=ctx_for(a,1.0+0.12*ease(t/1.9),640,330)
        glow(c,640,300,600,(1,0.7,0.35),0.25)
        rgb(c,(0.4,0.25,0.12)); c.rectangle(0,520,1280,60); c.fill(); rgb(c,(0.3,0.18,0.08)); c.rectangle(0,580,1280,20); c.fill()
        f=ease((t-2.0)/0.45)
        c.save(); c.translate(640,520); c.scale(1,max(0.02,math.cos(f*PI/2)))
        rgb(c,(0.35,0.2,0.08)); c.rectangle(-150,-380,300,380); c.fill()
        c.save(); c.rectangle(-125,-355,250,330); c.clip()
        rgb(c,(0.82,0.72,0.55)); c.paint()
        art.tree2(c,40,-40,120,0.0,glowa=0.3)
        art.person(c,'malli',-50,-35,230,t=0,expr='smile',blink=0)
        c.set_source_rgba(0.55,0.4,0.25,0.5); c.paint()
        g=cairo.RadialGradient(0,-190,60,0,-190,230); g.add_color_stop_rgba(0,0,0,0,0); g.add_color_stop_rgba(1,0.25,0.15,0.05,0.6); c.set_source(g); c.paint()
        c.restore(); c.restore()
        if f>0.98: rgb(c,(0.35,0.2,0.08)); c.rectangle(490,505,300,15); c.fill()
        return a
    if k=='bury':
        a=cam_bg('bedroom',1.6,640,330); sf_,c=ctx_for(a,1.0,640,360)
        glow(c,640,360,520,(0.6,0.7,1),0.18)
        h_=820; u_=h_/100; X0,Y0=640,800
        art.person_sit(c,'malli',X0,Y0,h_,t=t,expr='smile',look=(0,0.9),arm={-1:0.1,1:0.1},blink=0)
        px,py=640,700
        q=ease((t-0.3)/1.7)
        g=cairo.LinearGradient(px-240,0,px+240,0); g.add_color_stop_rgb(0,0.45,0.22,0.12); g.add_color_stop_rgb(0.4,0.8,0.45,0.28); g.add_color_stop_rgb(1,0.4,0.2,0.1)
        c.set_source(g); c.move_to(px-245,py); c.line_to(px+245,py); c.line_to(px+190,py+120); c.line_to(px-190,py+120); c.close_path(); c.fill()
        rgb(c,(0.22,0.13,0.08)); ell(c,px,py,245,38); c.fill()
        shy=Y0+27*u_-62*u_
        if t<2.0:
            hy_=590+105*q
            sx_,sy_=px,hy_-30
            seed(c,px,hy_-12,20,t)
        else:
            glow(c,px,py,90,(1,0.8,0.3),0.55*(0.6+0.4*math.sin(t*5)))
            pat=abs(math.sin((t-2.0)*7.0)); hy_=py-4-14*pat
        for s_ in (-1,1):
            hx_=px+s_*(48 if t<2.0 else 75)
            art.taper(c,X0+s_*9.5*u_,shy+4*u_,hx_,hy_,6*u_,4.6*u_,art.SKIN)
            art.taper(c,X0+s_*9.5*u_,shy+4*u_,X0+s_*9.5*u_+(hx_-X0-s_*9.5*u_)*0.35,shy+4*u_+(hy_-shy-4*u_)*0.35,8*u_,6.5*u_,art.CLOTH['malli'][0])
            art.hand(c,hx_,hy_,3.2*u_,PI if t<2.0 else 0)
        if t<2.0: seed(c,px,hy_-10,18,t)
        return a
    if k in ('window_open','crow_sill'):
        a=cam_bg('bedroom',1.15,640,330); sf_,c=ctx_for(a,1.15,640,330)
        if k=='window_open':
            o=ease((t-0.6)/1.0)
            glow(c,640,500,int(150+300*o),(0.7,0.8,1),0.35*o)
            for s_ in (-1,1):
                w=180*(1-o*0.85); x0=640 if s_>0 else 640-w
                if s_>0: x0=640+ (180-w)*0 
                xs=640-w if s_<0 else 640
                c.rectangle(xs,140,w,300); rgb(c,(0.36,0.24,0.13)); c.fill()
                c.set_line_width(3); rgb(c,(0.22,0.14,0.07)); c.rectangle(xs+6,150,max(1,w-12),280); c.stroke()
            art.person_back(c,'malli',640,860,500,t=t,arms=min(1,0.4+o))
        else:
            rgb(c,(0.6,0.35,0.2)); ell(c,560,430,50,14); c.fill(); rgb(c,(0.55,0.3,0.18)); c.rectangle(512,395,96,36); c.fill(); rgb(c,(0.25,0.15,0.1)); ell(c,560,395,48,12); c.fill()
            q=ease(p/0.6); x=1000-300*q; y=120+300*q-60*math.sin(q*PI)
            crow(c,x,y,170,t,flap=(math.sin(t*22)*0.8 if q<1 else 0),look=-1,blink=blink_at(t,3))
        return a
    if k=='plant_kneel':
        a=cam_bg('bedroom',1.6,640,560); sf_,c=ctx_for(a,1.6,640,560)
        glow(c,640,420,260,(0.6,0.7,1),0.25)
        person(c,'malli',640,640,250,t=t,pose='kneel',expr='surprised',look=(0,0.9),arm={-1:-0.55,1:-0.55},blink=0)
        q=ease((t-1.0)/1.6)
        if q<1: seed(c,640,560+40*q,6*(1-0.5*q),t)
        glow(c,640,600,int(40+60*q),(1,0.8,0.3),0.3+0.4*q)
        g=cairo.LinearGradient(600,0,680,0); g.add_color_stop_rgb(0,0.5,0.25,0.12); g.add_color_stop_rgb(0.4,0.85,0.5,0.3); g.add_color_stop_rgb(1,0.45,0.22,0.1)
        c.set_source(g); c.move_to(598,600); c.line_to(682,600); c.line_to(670,650); c.line_to(610,650); c.close_path(); c.fill()
        rgb(c,(0.22,0.13,0.08)); ell(c,640,600,42,8); c.fill()
        for i in range(4): rgb(c,(0.3,0.18,0.1)); ell(c,618+i*14+math.sin(t*9+i)*2,598,4,2); c.fill()
        return a
    if k=='soil_cu':
        a=blank((0.06,0.08,0.18)); sf_,c=ctx_for(a,1+0.06*p)
        glow(c,640,200,500,(0.6,0.7,1),0.2)
        g=cairo.LinearGradient(380,0,900,0); g.add_color_stop_rgb(0,0.45,0.22,0.12); g.add_color_stop_rgb(0.4,0.8,0.45,0.28); g.add_color_stop_rgb(1,0.4,0.2,0.1)
        c.set_source(g); c.move_to(360,330); c.line_to(920,330); c.line_to(840,720); c.line_to(440,720); c.close_path(); c.fill()
        rgb(c,(0.22,0.13,0.08)); ell(c,640,330,280,60); c.fill()
        if ex['phase']=='plant':
            q=ease(p/0.7); sy=150+180*q
            if q<1: seed(c,640,sy,30*(1-0.4*q),t)
            else: glow(c,640,330,80,(1,0.8,0.3),0.4)
            rgb(c,(0.3,0.18,0.1)); ell(c,640,330,280,60) if False else None
        else:
            pul=0.5+0.5*math.sin(t*6); glow(c,640,330,int(150+250*p),(1,0.8,0.3),0.4+0.4*p)
            c.set_line_width(4)
            for i in range(7):
                ang=i*PI/3.5+0.3; c.set_source_rgba(1,0.9,0.5,0.4+0.5*pul); c.move_to(640,330); c.line_to(640+math.cos(ang)*200*p,330+math.sin(ang)*45*p); c.stroke()
            for i in range(25):
                rr=np.random.default_rng(i); ph=(t*0.5+rr.random())%1; glow(c,640+rr.uniform(-200,200),330-ph*300,8,(1,0.9,0.5),0.8*(1-ph))
        return a
    if k in ('square_tree','tree_sway','tree_cu','leaf_fall'):
        if k=='square_tree': z=1.0+0.1*p; cx=640; cy=380
        elif k=='tree_sway': z=1.1; cx=640; cy=360
        elif k=='tree_cu': z=1.35+0.9*ease(p); cx=640; cy=360-60*ease(p)
        else: z=1.0; cx=640; cy=360
        if k=='leaf_fall':
            a=cam_bg('square',1.25,640,400,blur=True); sf_,c=ctx_for(a,1.0,640,360)
            land=2.0; ly=min(1,t/land)
            dazed=t>land+0.2
            person(c,'murugan',640,962,860,t=t,expr=('dazed' if dazed else 'angry'),look=((0,-0.6) if t<land else (0,0)),blink=blink_at(t))
            lx=640+70*math.sin(t*3.5)*(1-ly); lyy=-60+(185+60)*ease(ly)
            c.save(); c.translate(lx,lyy); c.rotate(math.sin(t*4)*0.6*(1-ly)); glow(c,0,0,40,(1,0.9,0.4),0.6); art.leaf(c,-24,0,50,0); c.restore()
            return a
        a=cam_bg('square_eve' if ex.get('eve') else 'square',z,cx,cy); sf_,c=ctx_for(a,z,cx,cy)
        sway=math.sin(t*1.3)*(0.6 if k=='tree_sway' else 0.25)
        art.tree2(c,640,650,430,t,sway=sway)
        for i in range(12):
            rr=np.random.default_rng(i+7); ph=(t*0.12+rr.random())%1; x=640+rr.uniform(-320,320)+math.sin(t*2+i)*30; y=200+ph*420
            art.leaf(c,x,y,16,t*2+i,a=1-ph)
        if k=='tree_cu':
            glow(c,640,330,260,(1,0.9,0.5),0.25+0.6*m+0.25*max(0,math.sin(t*2.5))*(t>2))
            if t>d-0.6: c.set_source_rgba(0,0,0,ease((t-(d-0.6))/0.6)); c.paint()
        fog(c,t,col=(1,0.95,0.85),a=0.08,y=600)
        return a
    if k=='square_leaves':
        a=cam_bg('square',1.0+0.06*p,640,380); sf_,c=ctx_for(a,1.0+0.06*p,640,380)
        art.tree2(c,640,650,430,t,sway=math.sin(t*1.3)*0.3)
        for i in range(40):
            rr=np.random.default_rng(i+50); ph=(t*0.18+rr.random())%1; x=rr.uniform(0,1280)+math.sin(t*1.5+i)*40; y=-20+ph*760
            art.leaf(c,x,y,rr.uniform(14,22),t*1.8+i,a=min(1,(1-ph)*2))
        fog(c,t,col=(1,0.95,0.85),a=0.08,y=600)
        return a
    if k=='leaf_glasses':
        a=cam_bg('square',1.25,640,400,blur=True); sf_,c=ctx_for(a,1.0,640,360)
        land=1.8; q=min(1,t/land)
        person(c,'bala',640,990,880,t=t,expr=('worried' if t>land else 'smile'),look=((0,-0.6) if t<land else (0,0)),blink=blink_at(t))
        hx,hy=640+0.42*14*8.8*1.06,990-77*8.8+0.02*14*8.8
        lx=hx+90*math.sin(t*3)*(1-q); ly=-60+(hy+60)*ease(q)
        glow(c,lx,ly,40,(1,0.9,0.4),0.6); art.leaf(c,lx-26,ly,52,math.sin(t*4)*0.5*(1-q)+0.3)
        return a
    if k=='crow_wall':
        a=cam_bg('square',1.15,640,420); sf_,c=ctx_for(a,1.15,640,420)
        rgb(c,(0.55,0.5,0.46)); c.rectangle(300,500,700,70); c.fill(); rgb(c,(0.42,0.38,0.35)); c.set_line_width(3)
        for xx in range(300,1000,70): c.move_to(xx,500); c.line_to(xx,570); c.stroke()
        q=ease(p/0.55); x=1150-450*q; y=100+400*q-50*math.sin(q*PI)
        crow(c,x,y-2,170,t,flap=(math.sin(t*22)*0.8 if q<1 else 0),look=-1,blink=blink_at(t,3))
        return a
    if k in ('photo_up','photo_full'):
        a=blank((0.4,0.27,0.16)); 
        if k=='photo_up':
            sf_,c=ctx_for(a,1.0+0.1*ease(p),640,360)
            rgb(c,(0.48,0.32,0.18)); c.rectangle(0,520,1280,60); c.fill()
            f=1-ease((t-0.6)/0.8); sc_=max(0.02,math.cos(f*PI/2))
        else:
            sf_,c=ctx_for(a,1.9+0.25*p,640,330); sc_=1
            glow(c,640,330,500,(1,0.8,0.5),0.2)
        c.save(); c.translate(640,520); c.scale(1,sc_)
        rgb(c,(0.35,0.2,0.08)); c.rectangle(-150,-380,300,380); c.fill()
        c.save(); c.rectangle(-125,-355,250,330); c.clip(); rgb(c,(0.82,0.72,0.55)); c.paint()
        art.tree2(c,40,-40,120,0.0,glowa=0.3); person(c,'malli',-50,-35,230,t=0,expr='smile',blink=0)
        c.set_source_rgba(0.55,0.4,0.25,0.5); c.paint()
        g=cairo.RadialGradient(0,-190,60,0,-190,230); g.add_color_stop_rgba(0,0,0,0,0); g.add_color_stop_rgba(1,0.25,0.15,0.05,0.6); c.set_source(g); c.paint()
        c.restore(); c.restore()
        if k=='photo_up' and t<1.4:
            hx_=640+40*math.sin(min(1,t/1.4)*PI); art.hand(c,hx_,505-200*ease((t-0.6)/0.8)*(1 if t>0.6 else 0),26,PI)
        if k=='photo_full':
            c.set_source_rgba(0,0,0,0.15+0.1*math.sin(t*2)); c.paint()
        return a
    if k=='anklet_cu':
        a=blank((0.42,0.28,0.17)); sf_,c=ctx_for(a,1.0+0.08*p,640,400)
        g=cairo.LinearGradient(0,300,0,720); g.add_color_stop_rgb(0,0.5,0.34,0.2); g.add_color_stop_rgb(1,0.35,0.22,0.13); c.set_source(g); c.rectangle(0,520,1280,200); c.fill()
        art.taper(c,600,-40,640,520,170,140,art.SKIN,out=6)
        rgb(c,art.SKIN); c.move_to(560,500); c.curve_to(560,600,900,620,960,580); c.curve_to(990,540,900,500,700,480); c.close_path(); c.fill_preserve(); rgb(c,(0.12,0.07,0.05)); c.set_line_width(4); c.stroke()
        sh=0.5+0.5*math.sin(t*3)
        c.set_line_width(16); rgb(c,(0.8,0.6,0.2)); ell(c,632,430,92,24); c.stroke()
        for i in range(9):
            ang=PI*0.1+i*PI*0.1; bx=632+math.cos(ang)*92; by=430+math.sin(ang)*24
            rgb(c,(0.95,0.78,0.3)); ell(c,bx,by+10,9,9); c.fill()
        sx_=540+250*((t*0.4)%1); glow(c,sx_,436,50,(1,1,0.8),0.7*sh)
        return a
    if k=='grandma_door':
        a=cam_bg('kitchen_day',1.0,640,360); sf_,c=ctx_for(a,1.0,640,360)
        rgb(c,(1,0.96,0.85)); c.rectangle(470,170,240,400); c.fill()
        glow(c,590,370,300,(1,0.95,0.8),0.35)
        rgb(c,(0.35,0.22,0.12)); c.set_line_width(16); c.rectangle(470,170,240,400); c.stroke()
        q=ease(t/1.2); person(c,'grandma',590,575,330,t=t,expr='worried',look=(0.3,0.1),blink=blink_at(t))
        c.set_source_rgba(0,0,0,0.25*(1-q)); c.rectangle(470,170,240,400); c.fill()
        return a
    if k=='walk_tree':
        a=cam_bg('square_eve',1.0+0.08*p,640,380); sf_,c=ctx_for(a,1.0+0.08*p,640,380)
        art.tree2(c,780,640,450,t,sway=math.sin(t*1.1)*0.2)
        glow(c,780,430,300,(1,0.8,0.3),0.25+0.1*math.sin(t*2))
        x=180+330*min(1,p*1.1); art.person_side(c,'malli',x,650,230,t=t,phase=(t*0.85 if p<0.9 else math.floor(0.9*d*0.85*2+0.5)/2),blink=blink_at(t))
        return a
    if k=='lights_rise':
        a=cam_bg('square_eve',1.15,640,300); sf_,c=ctx_for(a,1.15,640,300)
        art.tree2(c,640,700,480,t,sway=math.sin(t*1.1)*0.2)
        for i in range(45):
            rr=np.random.default_rng(i+90); ph=(t*0.25+rr.random())%1
            x=640+rr.uniform(-220,220)+math.sin(t*2+i)*20*ph; y=330-ph*420
            glow(c,x,y,14,(1,0.9,0.5),0.9*(1-ph)); rgb(c,(1,1,0.85),1-ph); ell(c,x,y,3,3); c.fill()
        return a
    if k=='sky_eye':
        a=blank((0.08,0.05,0.2)); sf_,c=ctx_for(a,1.0+0.1*p,640,330)
        g=cairo.LinearGradient(0,0,0,720); g.add_color_stop_rgb(0,0.05,0.03,0.15); g.add_color_stop_rgb(1,0.35,0.18,0.4); c.set_source(g); c.paint()
        for k_ in range(10):
            rr=np.random.default_rng(k_); cx_=((rr.uniform(0,1280)+t*12*(1+k_%3))%1500)-100; cy_=rr.uniform(380,640)
            for j in range(5): rgb(c,(0.25,0.18,0.3),0.8); ell(c,cx_+j*45-90,cy_+rr.uniform(-15,15),70,30); c.fill()
        o=ease((t-0.8)/2.2)
        glow(c,640,250,int(120+300*o),(1,0.85,0.4),0.5*o+0.1)
        c.save(); c.translate(640,250)
        c.move_to(-260,0); c.curve_to(-120,-150*o,120,-150*o,260,0); c.curve_to(120,150*o,-120,150*o,-260,0); c.close_path()
        rgb(c,(1,0.92,0.6),0.9*min(1,o*2)); c.fill()
        if o>0.05:
            c.move_to(-260,0); c.curve_to(-120,-150*o,120,-150*o,260,0); c.curve_to(120,150*o,-120,150*o,-260,0); c.close_path(); c.clip()
            rgb(c,(0.85,0.5,0.1)); ell(c,math.sin(t*0.8)*20,0,95,95); c.fill(); rgb(c,(0.15,0.05,0.0)); ell(c,math.sin(t*0.8)*20,0,22,80*o+5); c.fill()
            rgb(c,(1,1,1),0.7); ell(c,math.sin(t*0.8)*20-30,-30,14,14); c.fill()
        c.restore()
        return a
    if k=='tree_eye':
        z=2.0+0.5*ease(p); a=cam_bg('square_eve',z,640,470); sf_,c=ctx_for(a,z,640,470)
        art.tree2(c,640,650,430,t,sway=math.sin(t*1.2)*0.15,eye=ease((t-0.8)/1.8))
        hold=max(0,t-2.6)
        g=cairo.RadialGradient(640,520,80,640,520,600); g.add_color_stop_rgba(0,0,0,0,0); g.add_color_stop_rgba(1,0,0,0,min(0.85,0.2+0.2*hold)); c.set_source(g); c.paint()
        if t>d-1.0: c.set_source_rgba(0,0,0,ease(1-(d-t))); c.paint()
        return a
    raise ValueError(k)
def _wrap(txt,n=44):
    w=txt.split(); lines=['']
    for x in w:
        if len(lines[-1])+len(x)+1>n and lines[-1]: lines.append(x)
        else: lines[-1]=(lines[-1]+' '+x).strip()
    return lines
def subtitle(a,txt):
    sf_,c=ctx_for(a); c.select_font_face('DejaVu Sans',cairo.FONT_SLANT_NORMAL,cairo.FONT_WEIGHT_BOLD); c.set_font_size(34)
    L=_wrap(txt)
    for i,line in enumerate(L):
        xb,yb,tw,th,xa,ya=c.text_extents(line); x=(W-tw)/2-xb; y=H-40-(len(L)-1-i)*44
        c.move_to(x,y); c.text_path(line); c.set_source_rgba(0,0,0,0.85); c.set_line_width(6); c.set_line_join(cairo.LINE_JOIN_ROUND); c.stroke_preserve(); c.set_source_rgb(1,1,1); c.fill()
def render(t0,t1,out):
    plan,T=load_plan()
    p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgra','-s',f'{W}x{H}','-r',str(FPS),'-i','-','-c:v','libx264','-preset','veryfast','-crf','18','-pix_fmt','yuv420p',out],stdin=subprocess.PIPE)
    f0=int(round(t0*FPS)); f1=int(round(min(t1,T)*FPS))
    for fi in range(f0,f1):
        t=fi/FPS
        s=next(x for x in plan if x['t0']<=t<x['t0']+x['d']+1e-9) if t<T else plan[-1]
        a=frame(s,t-s['t0'])
        lt=t-s['t0']
        if lt<0.12 and s is not plan[0]: a=(a.astype(np.float32)*(0.55+0.45*lt/0.12)).astype(np.uint8)
        if s['line'] and s['env'] and not os.environ.get('NOSUB'):
            vd=len(s['env'])/FPS
            if s['lead']-0.05<=lt<=s['lead']+vd+0.25: subtitle(a,s['line'])
        p.stdin.write(a.tobytes())
    p.stdin.close(); p.wait(); print('ok',out)
if __name__=='__main__':
    if sys.argv[1]=='plan':
        plan,T=load_plan(); print(round(T,2)); json.dump([{k:v for k,v in s.items() if k!='env'} for s in plan],open('plan1.json','w'),indent=0)
    elif sys.argv[1]=='still':
        plan,T=load_plan()
        for sid in sys.argv[2].split(','):
            s=next(x for x in plan if x['sid']==sid); a=frame(s,s['d']*0.6); cv2.imwrite(f'/tmp/st_{sid}.png',a[...,:3])
    else: render(float(sys.argv[1]),float(sys.argv[2]),sys.argv[3])
