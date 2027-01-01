"""Malli, made from her picture, runs in, slows to a walk, stops, and jumps for joy."""
import sys,os,time,math; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np,bpy,village
from film import setup,aim,fill,blink,smooth,FPS
from malli3d import Malli,Act,gait,follow,lerp
out,w,h,spp=sys.argv[1],*map(int,sys.argv[2:5]);only=[int(x) for x in sys.argv[5].split(',')] if len(sys.argv)>5 else None
sc,cam=setup(w,h,spp);village.build();village.light();lamp=fill(cam);lamp.data.size=1.6;lamp.location=(-.7,.55,.6)
for q in bpy.data.objects:
    if q.type=='LIGHT' and q.data.type=='SUN':q.data.energy=3.2;q.data.angle=.12;q.rotation_euler=(1.0,0,-.75)
sc.world.node_tree.nodes['Background'].inputs[1].default_value=1.35
M=Malli();V=.60;A,B=2.25,4.95
def mix(a,b,q):
    o=Act()
    for k,v in a.__dict__.items():
        u=getattr(b,k)
        if k=='mouth': o.mouth={m:v.get(m,0)*(1-q)+u.get(m,0)*q for m in set(v)|set(u)}
        elif isinstance(v,dict): setattr(o,k,{s:(tuple(np.array(v[s])*(1-q)+np.array(u[s])*q) if isinstance(v[s],tuple) else v[s]*(1-q)+u[s]*q) for s in v})
        elif isinstance(v,tuple): setattr(o,k,tuple(np.array(v)*(1-q)+np.array(u)*q))
        else: setattr(o,k,v*(1-q)+u*q)
    return o
from malli3d import st
S=lambda a,b,t:float(st(a,b,t))
def travel(speed,T,n,x0,y0,turn,ph=0.):
    """Goes along; the speed alone decides between standing, walking and running."""
    acts=[];x,y=x0,y0
    for i in range(n):
        for k in range(4):
            t=(i+k/4)/FPS;v=speed(t);r=0.
            for _ in range(12): r=min(1,max(0,r-(lerp(1.07,1.95,r)*lerp(.56,.98,r)-v)/1.6))
            if k==0:
                t0=turn(t);am=min(1,v/.60);a=gait(Act(t=t,turn=t0),ph,r,lerp(.56,.98,r),am);a.x,a.y=x,y;a.r=r;a.am=am;acts.append(a)
            ph+=lerp(1.07,1.95,r)*min(1,.35+v/.6*.65 if v<.6 else 1)/FPS/4;x+=math.sin(T)*v/FPS/4;y-=math.cos(T)*v/FPS/4
    return acts
nA,nB=round(A*FPS),round(B*FPS)
run=travel(lambda t:1.91,1.30,nA,-2.2,.62,lambda t:1.30)
TB=.75;speed=lambda t:lerp(1.75,.60,S(.0,.75,t))*(1-S(1.45,2.05,t))
come=travel(speed,TB,nB,-1.33,.80,lambda t:lerp(TB,.10,S(1.35,2.1,t)),.3)
for i,a in enumerate(run):
    t=i/FPS;a.talk=(.30+.12*math.sin(t*12.2),.35,.85);a.brow=.35;a.blink=blink(t,[.95]);a.shake-=.22+.10*math.sin(t*1.6)
J=2.75                                    # the jump leaves the ground here
AIR=.40;H=9.8*AIR*AIR/8
for i,a in enumerate(come):
    t=i/FPS;q=S(1.5,2.1,t);br=math.sin(t*2.2);a.talk=(lerp(.28,.0,S(.7,1.3,t)),.35,.75);a.brow=.3
    a.lift+=.0015*br*q;a.sway+=.014*math.sin(t*1.3)*q;a.arm={s:tuple(np.array(a.arm[s])+np.array([0,.01*br*q,0,0])) for s in(1,-1)}
    dip=S(J-.42,J-.12,t)*(1-S(J-.10,J+.02,t));u=(t-J)/AIR;air=4*u*(1-u) if 0<u<1 else 0.;L=J+AIR
    land=math.exp(-((t-L-.075)/.075)**2)*(t>L-.02)*min(1,(t-L+.02)/.05) if t>L-.02 else 0.;second=.35*math.exp(-((t-L-.36)/.09)**2)
    push=S(J-.10,J,t)*(1-S(J+.02,J+.16,t));fly=S(J-.10,J+.08,t)*(1-S(L-.06,L+.22,t))
    a.lift+=-.105*dip+H*air-.085*land-.012*second+.030*push;a.lean+=.20*dip-.05*fly+.12*land;a.nod+=-.16*dip-.05*fly-.02*land
    for s in(1,-1):
        f=np.array(a.arm[s]);f=lerp(f,np.array([.55,.14,-.35,0]),dip);f=lerp(f,np.array([-1.05,.42,-1.75,-.30]),fly);f=f+np.array([-.12,.10,-.25,0])*land;a.arm[s]=tuple(f)
        fo=np.array(a.foot[s]);tuck=air*(.050 if s>0 else .085);a.foot[s]=(fo[0]-.05*air*(1 if s>0 else 1.7),fo[1]+H*air+tuck+.045*push*(1-air),fo[2]-.75*max(push,S(0,.25,u)*(1-S(.72,1,u)) if 0<u<1 else 0))
    j=S(J-.25,J,t);a.talk=(lerp(a.talk[0],.62*(1-S(L+.5,L+1.0,t))+.24,j),.4,lerp(.75,1.0,j));a.brow+=.45*j*(1-.6*S(L+.3,L+.9,t))
    e=S(L+.25,L+.7,t);a.tilt+=.09*e+.02*math.sin(t*2)*e;a.shake+=-.16*(1-S(1.2,1.9,t));a.lift+=.005*abs(math.sin((t-L)*10.5))*e*(1-S(L+.9,L+1.3,t))
    a.blink=max(blink(t,[.35,1.75,L+.06,4.55]),.30*air+.12*e)
follow(run);follow(come)
def shot1(t):
    a=run[min(nA-1,round(t*FPS))];M.pose(a);lamp.data.energy=36;cx=a.x*.92+.12;aim(cam,(cx+.75,-3.6,.80),(cx+.06,a.y,.60),50,4,(a.x,a.y-.1,.95))
def shot2(t):
    i=min(nB-1,round(t*FPS));a=come[i];M.pose(a);lamp.data.energy=34;s=S(0,2.2,t);aim(cam,(.42,-4.75,.92),(lerp(-.62,come[-1].x+.02,s),0,lerp(.62,.70,s)),lerp(58,54,s),4,(a.x,a.y-.1,1.0))
N=nA+nB;os.makedirs(out,exist_ok=True)
for f in only or range(N):
    p=f'{out}/{f:04d}.png'
    if os.path.exists(p) and not only:continue
    t1=time.time();shot1(f/FPS) if f<nA else shot2((f-nA)/FPS);sc.render.filepath=p;bpy.ops.render.render(write_still=True);print('FRAME',f,round(time.time()-t1,1),flush=True)
