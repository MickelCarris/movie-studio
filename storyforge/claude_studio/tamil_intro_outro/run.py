import sys; sys.path.insert(0,'.')
from make import *
import grow
T1=tlayer('தங்க விதை',AR,108,GOLD,var=b'Bold'); T2=tlayer('கதைகள்',MB,42,CREAM,glow=False)
def star(fr,cx,cy,size,a):
    if a<=0: return
    ov=fr.copy(); c=(220,245,255)
    cv2.line(ov,(int(cx-size),int(cy)),(int(cx+size),int(cy)),c,2,cv2.LINE_AA); cv2.line(ov,(int(cx),int(cy-size)),(int(cx),int(cy+size)),c,2,cv2.LINE_AA)
    cv2.line(ov,(int(cx-size*0.4),int(cy-size*0.4)),(int(cx+size*0.4),int(cy+size*0.4)),c,1,cv2.LINE_AA); cv2.line(ov,(int(cx-size*0.4),int(cy+size*0.4)),(int(cx+size*0.4),int(cy-size*0.4)),c,1,cv2.LINE_AA)
    fr[:]=cv2.addWeighted(ov,a,fr,1-a,0); glow_dot(fr,cx,cy,size*0.5,(255,240,200),0.6*a)
def grow_reveal(fr,cx,cy,scale,prog,alpha=1.0):
    E=emblem(scale).copy(); h,w=E.shape[:2]; sx,sy=w/2,350*scale
    ys,xs=np.mgrid[0:h,0:w]
    # distance along the tree from the seed: going up counts fully, sideways counts more (so the trunk leads, branches follow)
    d=np.maximum(sy-ys,0)+1.6*np.abs(xs-sx)+np.maximum(ys-sy,0)*2.5
    R=prog*(sy+1.6*w*0.45)
    m=np.clip((R-d)/(18*scale),0,1)
    E[...,3]=(E[...,3]*m).astype(np.uint8); paste(fr,E,cx,cy,alpha)
SEEDY=636
GL=[(-70,-180),(55,-150),(-20,-235),(90,-60),(-110,-90),(10,-120)]
def intro(t):
    fr=base_frame(t)
    # 1. the seed falls from the sky
    if 0.6<=t<1.45:
        q=((t-0.6)/0.85)**2; y=250+(SEEDY-250)*q
        glow_dot(fr,960,int(y),26,(255,205,100),0.25+0.3*q)
        cv2.ellipse(fr,(960,int(y)),(13,19),0,0,360,(110,215,245),-1,cv2.LINE_AA)
    # 2. landing: flash + rays fanning upwards
    if t>=1.45:
        k=(t-1.45)
        if k<0.9:
            ra=math.sin(math.pi*min(1,k/0.9)); L=60+170*eout(k/0.5)
            ov=fr.copy()
            for i in range(13):
                ang=math.radians(-60+i*10); x1=960+math.sin(ang)*L; y1=SEEDY-math.cos(ang)*L
                cv2.line(ov,(int(960+math.sin(ang)*30),int(SEEDY-math.cos(ang)*30)),(int(x1),int(y1)),(90,190,235),2,cv2.LINE_AA)
            fr[:]=cv2.addWeighted(ov,0.9*ra,fr,1-0.9*ra,0)
            glow_dot(fr,960,SEEDY,int(50+40*ra),(255,215,120),0.7*ra)
        glow_dot(fr,960,SEEDY,int(34+6*math.sin(t*3)),(255,200,90),0.5)
        # 3. trunk, then branches, then leaves grow out of the seed
        grow.tree_layer(fr,960,440,min(1,max(0,(t-1.55)/2.0)),t)
        grow.birds_layer(fr,960,440,t,3.3)
    # 4. circle draws itself, dotted ring appears
    circle_draw(fr,960,440,260,eout((t-3.6)/0.9),dotted_a=0.8*ease((t-4.3)/0.6))
    a=ease((t-4.6)/0.8); paste(fr,T1,960,812+22*(1-a),a,blur=5*(1-a))
    if 4.9<t<6.2:
        x=760+500*((t-4.9)/1.3); glow_dot(fr,int(x),812,40,(255,230,160),0.35*math.sin(math.pi*(t-4.9)/1.3))
    a=ease((t-5.3)/0.7); paste(fr,T2,960,906+12*(1-a),a)
    # 5. final glitter: twinkling stars around the tree and circle
    for i,(dx,dy) in enumerate(GL):
        t0=5.2+i*0.18; k=(t-t0)/0.45
        if 0<k<1: star(fr,960+dx*1.3,SEEDY+dy*1.3-60,14+6*math.sin(k*math.pi),math.sin(k*math.pi))
    for i in range(6):
        ang=i*1.05+0.4; t0=5.5+i*0.12; k=(t-t0)/0.4
        if 0<k<1: star(fr,960+math.cos(ang)*260,440+math.sin(ang)*260,10,math.sin(k*math.pi))
    f=min(1,t/0.6,(7.2-t)/0.5)
    if f<1: fr=(fr*max(0,f)).astype(np.uint8)
    return fr
O1=tlayer('பார்த்ததுக்கு நன்றி',MB,52,GOLD); OL=tlayer('அடுத்து பாருங்க',MB,30,CREAM,glow=False); OR=tlayer('இன்னும் திருப்பங்கள்',MB,30,CREAM,glow=False)
OS=tlayer('சப்ஸ்கிரைப்',MB,40,GOLD); OT=tlayer('இன்னும் மைண்ட்-ட்விஸ்ட் கதைகளுக்கு',MR,22,GREY,glow=False)
def rrect(fr,x0,y0,x1,y1,r,col,th,a):
    if a<=0: return
    ov=fr.copy(); c=col[::-1]
    cv2.line(ov,(x0+r,y0),(x1-r,y0),c,th,cv2.LINE_AA); cv2.line(ov,(x0+r,y1),(x1-r,y1),c,th,cv2.LINE_AA)
    cv2.line(ov,(x0,y0+r),(x0,y1-r),c,th,cv2.LINE_AA); cv2.line(ov,(x1,y0+r),(x1,y1-r),c,th,cv2.LINE_AA)
    for (cx,cy,ang) in ((x0+r,y0+r,180),(x1-r,y0+r,270),(x1-r,y1-r,0),(x0+r,y1-r,90)): cv2.ellipse(ov,(cx,cy),(r,r),ang,0,90,c,th,cv2.LINE_AA)
    fr[:]=cv2.addWeighted(ov,a,fr,1-a,0)
def play(fr,cx,cy,a):
    if a<=0: return
    ov=fr.copy(); pts=np.array([[cx-16,cy-22],[cx-16,cy+22],[cx+22,cy]],np.int32); cv2.fillPoly(ov,[pts],(95,100,98),cv2.LINE_AA); fr[:]=cv2.addWeighted(ov,a,fr,1-a,0)
def outro(t):
    fr=base_frame(t,leaves=True)
    glow_dot(fr,960,275,22,(255,200,90),0.5)
    emblem_reveal(fr,960,180,0.63,1.0,alpha=ease(t/0.6))
    circle_draw(fr,960,180,126,eout(t/0.9),th=3)
    a=ease((t-0.4)/0.8); paste(fr,O1,960,358+14*(1-a),a)
    b=ease((t-1.4)/0.9); s=0.96+0.04*b
    for (x0,x1) in ((148,788),(1128,1768)):
        cx=(x0+x1)/2; hw=(x1-x0)/2*s; hh=178*s
        if b>0:
            ov=fr.copy(); cv2.rectangle(ov,(int(cx-hw),int(686-hh)),(int(cx+hw),int(686+hh)),(14,20,18),-1); fr[:]=cv2.addWeighted(ov,0.55*b,fr,1-0.55*b,0)
        rrect(fr,int(cx-hw),int(686-hh),int(cx+hw),int(686+hh),14,GOLD,3,b)
        play(fr,int(cx),686,ease((t-2.2)/0.6))
    circle_draw(fr,960,688,120,eout((t-1.8)/0.8),th=3)
    ra=ease((t-2.4)/0.6)*(0.35+0.15*math.sin(t*2))
    if ra>0: ov=fr.copy(); cv2.circle(ov,(960,688),136,GOLD[::-1],2,cv2.LINE_AA); fr[:]=cv2.addWeighted(ov,ra,fr,1-ra,0)
    a=ease((t-2.2)/0.7); paste(fr,OL,468,476,a); paste(fr,OR,1448,476,a)
    a=ease((t-2.6)/0.7); paste(fr,OS,960,834,a); paste(fr,OT,960,884,a)
    f=min(1,(20-t)/0.5)
    if f<1: fr=(fr*max(0,f)).astype(np.uint8)
    return fr
which=sys.argv[1]
if which=='still':
    for name,fn,ts in (('i',intro,[2.0,2.4,2.8,3.2,3.6,4.2]),):
        ims=[cv2.resize(fn(x),(640,360)) for x in ts]; cv2.imwrite(f'/tmp/{name}_st.jpg',np.hstack(ims))
elif which=='intro': encode('/mnt/user-data/outputs/Golden Seed Stories Tamil - intro.mp4',7.2,intro,sys.argv[2])
elif which=='outro': encode('/mnt/user-data/outputs/Golden Seed Stories Tamil - outro.mp4',20.0,outro,sys.argv[2])
