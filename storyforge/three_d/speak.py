"""Malli, made from her picture, speaks: the lips follow the voice file."""
import sys,os,time,math; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np,bpy,village
from talk import hear
from film import setup,aim,fill,blink,smooth,FPS
from malli3d import Malli,Act,walk
out,w,h,spp=sys.argv[1],*map(int,sys.argv[2:5]);v1,v2=sys.argv[5:7];only=[int(x) for x in sys.argv[7].split(',')] if len(sys.argv)>7 else None
sc,cam=setup(w,h,spp);village.build();village.light();lamp=fill(cam);lamp.data.size=1.6;lamp.location=(-.7,.55,.6)
for q in bpy.data.objects:
    if q.type=='LIGHT' and q.data.type=='SUN':q.data.energy=3.2;q.data.angle=.12;q.rotation_euler=(1.0,0,-.75)
sc.world.node_tree.nodes['Background'].inputs[1].default_value=1.35
M=Malli();V=.60;A,B=3.15,3.85
def mix(a,b,q):
    o=Act()
    for k,v in a.__dict__.items():
        u=getattr(b,k)
        if k=='mouth': o.mouth={m:v.get(m,0)*(1-q)+u.get(m,0)*q for m in set(v)|set(u)}
        elif isinstance(v,dict): setattr(o,k,{s:(tuple(np.array(v[s])*(1-q)+np.array(u[s])*q) if isinstance(v[s],tuple) else v[s]*(1-q)+u[s]*q) for s in v})
        elif isinstance(v,tuple): setattr(o,k,tuple(np.array(v)*(1-q)+np.array(u)*q))
        else: setattr(o,k,v*(1-q)+u*q)
    return o
L1,L2=hear(v1),hear(v2);S1,S2=.20,.25      # when each line starts in its shot
def at(L,t):
    k=t*FPS;n=len(L[0])
    return [float(np.interp(k,np.arange(n),q,left=0,right=0)) for q in L]
def stand(t):
    s=Act(t=t);br=math.sin(t*2.1);s.lift=.0015*br;s.sway=.016*math.sin(t*1.3);s.flow=(.004*math.sin(t*1.7),0);s.hair=(.004*math.sin(t*1.9),0)
    s.arm={1:(.02,.05+.01*br,-.16,0.),-1:(.03,.06+.01*br,-.18,0.)};return s
def shot1(t):       # cross: "Bala! who did you ask before you took that murukku?"
    s=stand(t);o,w,l=at(L1,t-S1);s.talk=(.92*o,w,-.75*smooth(0,.25,t));c=smooth(0,.25,t);q=smooth(1.0,1.45,t);fall=smooth(2.65,3.1,t)
    s.frown=.95*c*(1-.45*smooth(1.7,2.2,t));s.brow=-.25*c;s.blink=max(blink(t,[1.02,2.75]),.10*c)
    hit=math.exp(-((t-.38)/.12)**2);s.nod=.07*hit+.05*l*math.sin(t*7.5)+.02;s.shake=.05-.12*q+.05*math.sin(t*5)*l;s.tilt=.07*q;s.lean=.05*c+.03*hit;s.twist=-.06*q
    # an open palm that asks: it arrives with a little overshoot, the hand opens after the arm, and it beats on the words
    g=q*(1-.45*fall)+.10*math.exp(-((t-1.47)/.09)**2);late=smooth(1.10,1.62,t)*(1-.45*smooth(2.72,3.15,t))
    beat=math.exp(-((t-1.86)/.10)**2)+.8*math.exp(-((t-2.30)/.11)**2);after=math.exp(-((t-1.94)/.11)**2)+.8*math.exp(-((t-2.38)/.12)**2)
    s.arm[1]=(-.24*g-.10*beat,.05+.17*g+.03*math.sin(t*2.3)*g,-.16-.92*g+.24*beat,-.46*g);s.roll[1]=.80*late;s.open[1]=.72*late+.16*after;s.wrist[1]=.10*late-.16*after
    s.arm[-1]=(.03-.10*g,.06+.05*g,-.18-.15*g,0.);s.turn=-.22;s.hair=(s.hair[0]+.006*math.sin(t*7)*l,s.hair[1]-.01*hit);M.pose(s)
    lamp.data.energy=26;aim(cam,(-.30,-3.35,1.0),(-.01,0,.905),84+2*t,3.2,(0,-.14,1.05))
def shot2(t):       # laughing: "from now on the chief will only shout Ammaa!"
    s=stand(t);o,w,l=at(L2,t-S2);c=smooth(0,.3,t);e=smooth(3.1,3.45,t);s.talk=(.88*o,w,.45+.25*l);
    if e>0:s.talk=(.88*o*(1-e)+.22*e,w*(1-e)+.45*e,(.45+.25*l)*(1-e)+1.0*e)
    s.brow=.35*c+.35*l;s.blink=max(blink(t,[.75,2.2,3.55]),.12*e);s.tilt=-.06+.05*math.sin(t*2.6)+.05*e;s.nod=.035*l*math.sin(t*8)-.03*smooth(1.6,2.0,t)*(1-e);s.shake=.10*math.sin(t*1.7+.4)
    up=.35*smooth(1.15,1.6,t)*(1-smooth(3.0,3.5,t));s.arm[-1]=(-.50*up+.03,.06+.12*up,-.18-1.25*up-.10*math.sin(t*9)*l*up,-.3*up);s.roll[-1]=-1.2*up;s.open[-1]=.75*up
    s.lift+=.006*abs(math.sin(t*11))*e;s.turn=.16;M.pose(s)
    lamp.data.energy=25;aim(cam,(.22,-3.3,1.05),(.0,0,.985),112+2*t,3.2,(0,-.14,1.05))
N=int((A+B)*FPS);os.makedirs(out,exist_ok=True)
OLD=os.environ.get('OLD')      # a folder of finished frames: only the mouth is drawn again and laid into them
if OLD:
    from bpy_extras.object_utils import world_to_camera_view as see
    from mathutils import Vector
    from PIL import Image
    u=M.d['U'];pick=np.where((M.d['part']==1)&(abs(u[:,0]-672)<62)&(u[:,1]>172)&(u[:,1]<236)&(M.d['P'][:,2]>0))[0][::40]
    def mouth_box():
        global BX
        bpy.context.view_layer.update();q=np.array([see(sc,cam,Vector(M.me.vertices[int(i)].co))[:2] for i in pick]);lo,hi=q.min(0),q.max(0);r=sc.render;r.use_border=True;r.use_crop_to_border=False
        r.border_min_x,r.border_min_y=np.clip(lo-[.008,.014],0,1);r.border_max_x,r.border_max_y=np.clip(hi+[.008,.014],0,1);BX=(r.border_min_x*w,(1-r.border_max_y)*h,r.border_max_x*w,(1-r.border_min_y)*h)
    def lay(p,f):
        new=np.array(Image.open(p).convert('RGB')).astype(float);old=np.array(Image.open(f'{OLD}/{f:04d}.png').convert('RGB')).astype(float);yy,xx=np.mgrid[0:h,0:w]
        e=np.clip((np.minimum(np.minimum(xx-BX[0],BX[2]-xx),np.minimum(yy-BX[1],BX[3]-yy))-2)/7,0,1)[...,None];Image.fromarray((old*(1-e)+new*e+.5).astype(np.uint8)).save(p)
for f in only or range(N):
    t=f/FPS;p=f'{out}/{f:04d}.png'
    if os.path.exists(p) and not only:continue
    t0=time.time();shot1(t) if t<A else shot2(t-A);sc.render.filepath=p;t1=time.time()
    if OLD: mouth_box()
    bpy.ops.render.render(write_still=True)
    if OLD: lay(p,f)
    print('FRAME',f,round(t1-t0,1),round(time.time()-t0,1),flush=True)
