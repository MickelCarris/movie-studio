"""Malli, made from her picture, walks up, stops, blinks, smiles and waves."""
import sys,os,time,math; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np,bpy,village
from film import setup,aim,fill,blink,smooth,FPS
from malli3d import Malli,Act,walk
out,w,h,spp=sys.argv[1],*map(int,sys.argv[2:5]);only=[int(x) for x in sys.argv[5].split(',')] if len(sys.argv)>5 else None
sc,cam=setup(w,h,spp);village.build();village.light();lamp=fill(cam);lamp.data.size=1.6;lamp.location=(-.7,.55,.6)
for q in bpy.data.objects:
    if q.type=='LIGHT' and q.data.type=='SUN':q.data.energy=3.2;q.data.angle=.12;q.rotation_euler=(1.0,0,-.75)
sc.world.node_tree.nodes['Background'].inputs[1].default_value=1.35
g=Malli();V=.60;A,B=2.6,3.6
def mix(a,b,q):
    o=Act()
    for k,v in a.__dict__.items():
        u=getattr(b,k)
        if k=='mouth': o.mouth={m:v.get(m,0)*(1-q)+u.get(m,0)*q for m in set(v)|set(u)}
        elif isinstance(v,dict): setattr(o,k,{s:(tuple(np.array(v[s])*(1-q)+np.array(u[s])*q) if isinstance(v[s],tuple) else v[s]*(1-q)+u[s]*q) for s in v})
        elif isinstance(v,tuple): setattr(o,k,tuple(np.array(v)*(1-q)+np.array(u)*q))
        else: setattr(o,k,v*(1-q)+u*q)
    return o
def shot1(t):
    T=.62;d=V*t;a=walk(Act(t=t,turn=T),d);a.x=-1.05+math.sin(T)*d;a.y=.75-math.cos(T)*d
    a.shake+=-.10+.10*math.sin(t*1.3);a.mouth={'smile':.45*smooth(1.2,2.0,t)};a.blink=blink(t,[.9,2.3]);g.pose(a)
    lamp.data.energy=34;aim(cam,(.25+.5*(a.x+1.05)*.5,-3.9,.86),(a.x*.9+.10,a.y,.66),50,4,(a.x,a.y-.1,1.0))
def shot2(t):
    T=.62*(1-smooth(.35,1.05,t))+.06;D=V*.62*(1-(1-min(1,t/.9))**2)*.75
    a=walk(Act(t=t),D+.02,1-smooth(.35,.95,t));s=Act(t=t);br=math.sin(t*2.1)
    s.lift=.0015*br;s.sway=.022*math.sin(t*1.3);s.arm={1:(.02,.05+.01*br,-.14,0.),-1:(.03,.06+.01*br,-.18,0.)};s.flow=(.004*math.sin(t*1.7),0);s.hair=(.004*math.sin(t*1.9),0)
    up=smooth(1.25,1.8,t)*(1-smooth(3.35,3.9,t));wv=math.sin((t-1.75)*10.5)*smooth(1.65,1.9,t)
    s.arm[1]=(-.25*up,.05+.50*up+.05*wv*up,-.14-2.2*up+.17*wv*up,-1.3*up);s.roll[1]=-.25*up;s.open[1]=.95*up;s.wrist[1]=.26*wv*up;s.wrist[-1]=.03*br
    p=mix(a,s,smooth(.2,.95,t));p.turn=T;p.x=math.sin(.62)*(D-.279);p.y=-math.cos(.62)*(D-.279)
    gl=smooth(.95,1.35,t);p.mouth={'smile':.45+.55*gl};p.brow=.55*smooth(.9,1.2,t)*(1-.55*smooth(1.8,2.4,t))
    p.shake+=-.30*smooth(0,.4,t)*(1-smooth(.4,1.0,t));p.tilt+=.085*smooth(1.25,1.8,t)+.018*math.sin(t*1.8);p.nod+=.05*math.exp(-((t-1.1)/.15)**2)-.01
    p.hair=(p.hair[0]-.012*math.exp(-((t-.95)/.2)**2),p.hair[1]-.006*math.exp(-((t-.75)/.2)**2));p.blink=blink(t,[.45,2.35,3.4]);g.pose(p)
    lamp.data.energy=26;aim(cam,(.18-.03*t,-3.55+.09*t,1.0),(.05,0,.90),78,3.2,(0,-.14,1.05))
N=int((A+B)*FPS);os.makedirs(out,exist_ok=True)
for f in only or range(N):
    t=f/FPS;p=f'{out}/{f:04d}.png'
    if os.path.exists(p) and not only:continue
    t0=time.time();shot1(t) if t<A else shot2(t-A);sc.render.filepath=p;t1=time.time();bpy.ops.render.render(write_still=True);print('FRAME',f,round(t1-t0,1),round(time.time()-t0,1),flush=True)
