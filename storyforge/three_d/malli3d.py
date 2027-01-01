"""Malli from the picture, alive: bones, face, plaits and skirt. Metres, looks to -Y."""
import numpy as np, bpy
from PIL import Image
from scipy import ndimage as nd
import os
MODELS=os.path.join(os.path.dirname(os.path.abspath(__file__)),'models')
D=os.path.join(MODELS,'malli_')
K=1.25/650
def st(a,b,u):
    t=np.clip((u-a)/(b-a),0,1);return t*t*(3-2*t)
def R(ax,a):
    c,s=np.cos(a),np.sin(a);return np.array({'x':[[1,0,0],[0,c,-s],[0,s,c]],'y':[[c,0,s],[0,1,0],[-s,0,c]],'z':[[c,-s,0],[s,c,0],[0,0,1]]}[ax])
def m(p): p=np.asarray(p,float);return np.stack([(p[...,0]-672)*K,-p[...,2]*K,(710-p[...,1])*K],-1)
class Act:
    """All that can move, at one moment."""
    def __init__(s,**k):
        s.x=s.y=s.turn=0.;s.lift=0.;s.lean=s.sway=s.twist=0.;s.nod=s.shake=s.tilt=0.
        s.arm={1:(0.,0.,.12,0.),-1:(0.,0.,.12,0.)}   # forward, outwards, elbow, turn of the upper arm
        s.wrist={1:0.,-1:0.};s.roll={1:0.,-1:0.};s.open={1:0.,-1:0.}   # roll: palm turns outwards, open: fingers stretch
        s.foot={1:(0.,0.,0.),-1:(0.,0.,0.)}          # forward, up, toe up
        s.talk=(0.,0.,0.)   # talking mouth: open 0..1, wide -1..1, smile 0..1
        s.blink=0.;s.brow=0.;s.frown=0.;s.mouth={}              # mouth: smile / open / wide 0..1
        s.x_=0.;s.flow=(0.,0.);s.hair=(0.,0.);s.t=0.;s.__dict__.update(k)
class Malli:
    HIP,KNEE,ANK=415,535,683
    def __init__(s,name='malli'):
        s.name=name;D=s.D=os.path.join(MODELS,name+'_')
        d=np.load(D+'rig.npz');s.d={k:d[k] for k in d.files};d=s.d
        s.V=m(d['P']);s.y=d['P'][:,1];F=d['F'];me=bpy.data.meshes.new('malli')
        me.vertices.add(len(s.V));me.loops.add(F.size);me.polygons.add(len(F));me.loops.foreach_set('vertex_index',F.ravel());me.polygons.foreach_set('loop_start',np.arange(0,F.size,3,dtype=np.int32));me.polygons.foreach_set('use_smooth',np.ones(len(F),bool))
        me.vertices.foreach_set('co',s.V.astype(np.float32).ravel());me.update(calc_edges=True)
        b=d['base']/255.;lin=np.where(b<=.04045,b/12.92,((b+.055)/1.055)**2.4)
        me.color_attributes.new('Col','FLOAT_COLOR','POINT').data.foreach_set('color',np.c_[lin,np.ones(len(b))].astype(np.float32).ravel())
        me.attributes.new('wf','FLOAT','POINT').data.foreach_set('value',d['wf'])
        dark=np.clip((75-d['base'].mean(1))/30,0,1);me.attributes.new('hair','FLOAT','POINT').data.foreach_set('value',dark.astype(np.float32))
        u=d['U'];uv=np.stack([(u[:,0]-480)/380,1-(u[:,1]-40)/696],1)[F.ravel()];me.uv_layers.new(name='UVMap').data.foreach_set('uv',uv.astype(np.float32).ravel())
        s.me=me;s.ob=bpy.data.objects.new('malli',me);bpy.context.scene.collection.objects.link(s.ob)
        s.face_setup();s.material();me.materials.append(s.mat)
        s.hp=m([672,s.HIP,float(d['legz'])*0+0]);s.neck=m([672,238,float(np.median(d['P'][(d['part']==0)&(abs(d['P'][:,0]-672)<20)&(abs(s.y-238)<5),2]))])
    # ---- face: her own pictures, mixed
    def face_setup(s):
        D=s.D
        g=lambda n:np.array(Image.open(D+n+'.png')).astype(np.float32)/255
        s.front=g('noarm');s.box=(slice(4*60,4*196),slice(4*112,4*272));alt={}
        for k,(img,ov) in dict(smile=('happy','SMILE'),open=('frightened','SLIGHT_OPEN'),wide=('surprised','WIDE_OPEN')).items():
            a=np.array(Image.open(D+f'mouth_{ov.lower()}.png'));a=np.array(Image.fromarray(a).resize((1520,2784),Image.BICUBIC)).astype(np.float32)/255
            yy,xx=np.mgrid[0:2784,0:1520];e=np.clip(1.25-np.hypot((xx-(672-480)*4)/(31*4),(yy-(200.5-40)*4)/(21.5*4)),0,.35)/.35
            i=g(img);w=(e*(a>.02))[...,None]
            # same light on both: match the skin round the mouth
            ring=(e>.02)&(e<.5);off=(s.front[ring][:,:3]-i[ring][:,:3]).mean(0);alt[k]=(np.clip(i[...,:3]+off,0,1)[s.box],w[s.box])
        s.alt=alt
        im=s.img=bpy.data.images.new('face',1520,2784,alpha=False);im.colorspace_settings.name='sRGB'
    def lips(s,fb,op,wd,sm):
        """Her own lips parted: upper lip up, lower lip and chin down, teeth and tongue behind them."""
        if s: s.hole=None
        if op<.01 and abs(wd)<.01 and abs(sm)<.01:return
        y0,y1,x0,x1=4*70,4*132,4*30,4*132;g=fb[y0:y1,x0:x1].copy();yy,xx=np.mgrid[0:y1-y0,0:x1-x0].astype(np.float32);Y=yy/4+170;X=xx/4+622
        cx,hw=673.3,20.5;wide=1+(.13*wd if wd>0 else .22*wd)+.10*sm-.05*op
        d=(X-cx);fall=np.exp(-(np.abs(d)/29)**4)*np.exp(-((Y-199)/19)**4);SX=cx+d*(1+(1/wide-1)*fall)
        q=np.clip((SX-cx)/hw,-1,1);line=199.8-4.0*np.abs(q)**2.2;cr=np.exp(-((np.abs(SX-cx)-hw)/7)**2)*np.exp(-((Y-196)/9)**2);Y=Y+2.6*sm*cr
        round_=max(0,-wd);prof=(1-q*q)**(.80-.20*round_);up=(.5+1.7*op+.5*max(0,sm))*min(1,op*4)*prof;dn=11.0*op*prof
        yu,yl=line-up,line+dn;SY=Y+2.6*sm*cr
        chin=224.;a=np.clip((Y-yl)/np.maximum(chin-yl,1),0,1);low=line+a*(chin-line)
        # the lip keeps its thickness, the skin under it is what gives
        t=np.maximum(Y-yl,0);k=np.clip(t/16,0,1);low=(line+t)*(1-k)+low*k
        nose=186.;b=np.clip((yu-Y)/np.maximum(yu-nose,1),0,1);t=np.maximum(yu-Y,0);k=np.clip(t/9,0,1);high=(line-t)*(1-k)+(line-b*(line-nose))*k
        sy=np.where(Y>=yl,np.where(Y<chin,low,Y),np.where(Y<=yu,np.where(Y>nose,high,Y),line))
        o=np.stack([nd.map_coordinates(g[...,c],[(sy-170)*4,(SX-622)*4],order=1,mode='nearest') for c in range(3)],-1)
        gap=yl-yu;ins=np.clip((np.minimum(Y-yu,yl-Y))*1.6+.25,0,1)*(np.abs(q)<.985)*(gap>.35)
        v=np.clip((Y-yu)/np.maximum(gap,.1),0,1);C=np.zeros_like(o)+np.array([.17,.035,.03])*(1-.35*v[...,None])
        # teeth one by one: two bigger ones in the middle, smaller and further back to the sides, round corners
        ed=np.array([0,5.5,10.1,14.2,17.7,20.5]);ln=np.array([1.,.87,.90,.76,.62]);tn=np.array([1.,.98,.93,.83,.66])
        dx=np.abs(SX-cx);i=np.clip(np.searchsorted(ed,dx,side='right')-1,0,4);u=(dx-(ed[i]+ed[i+1])/2)/((ed[i+1]-ed[i])/2)
        gum=np.clip((gap-10.5)*.22,0,.9)*(1-.5*round_)*(1-.25*np.abs(q)**2);full=np.minimum(4.4,gap*.40+.9)*(1-.45*round_);foot=full*ln[i]*(1-.20*np.abs(u)**3.2)
        top=gum*(.62+.75*np.abs(u)**2.6);hid=1.3*np.clip(1-gum,0,1);dep=Y-yu-gum*.62+hid;tw=.86+.06*max(0,wd);T=np.clip((foot-dep)*2.2+.5,0,1)*np.clip((tw-np.abs(q))*9,0,1)
        GM=(gum>.05)*np.clip((top+.25-(Y-yu))*2+.5,0,1)*np.clip((tw+.03-np.abs(q))*9,0,1)
        side=(1-np.abs(u))*(ed[i+1]-ed[i])/2;crack=1-.22*np.exp(-(side/.20)**2)-.09*np.exp(-(side/.65)**2)
        r=np.clip(dep/np.maximum(foot,.3),0,1);lit=tn[i]*(1-.10*np.abs(u)**2)*(.90+.10*np.sin(np.pi*np.clip(r*1.1,0,1)))*crack
        shine=.04*np.exp(-((u+.25)/.35)**2)*np.exp(-((r-.42)/.22)**2)*(i<3)
        tooth=np.stack([.88*lit+shine,(.835-.018*i)*lit+shine,(.765-.030*i)*lit+shine],-1)*(1-.30*np.abs(q)**2)[...,None]
        C=C*(1-T[...,None])+np.clip(tooth,0,1)*T[...,None]
        gl=(.86+.20*np.exp(-((u)/.5)**2))*(1-.35*np.abs(q)**2);C=C*(1-GM[...,None])+np.array([.86,.42,.42])*(gl*GM)[...,None]
        tg=np.clip((1-((SX-cx)/(hw*.62))**2-((Y-(yl+1.6))/np.maximum(gap*.42,.1))**2)*3,0,1)*(1-T)*np.clip((op-.22)*5,0,1);C=C*(1-tg[...,None])+np.array([.66,.27,.25])*tg[...,None]
        sh=np.clip(1-.42*np.exp(-np.maximum(Y-yu,0)/1.3),0,1)*(1-.30*np.exp(-np.maximum(yl-Y,0)/1.0));C=C*sh[...,None]
        if s: s.hole=nd.gaussian_filter(nd.grey_erosion(ins,(9,9)),(6,7))   # the mouth is a real hollow
        fb[y0:y1,x0:x1]=o*(1-ins[...,None])+C*ins[...,None]
    def face(s,a):
        f=s.front[...,:3].copy();fb=f[s.box]
        tot=sum(a.mouth.values());
        for k,v in a.mouth.items():
            if v>0: c,w=s.alt[k];fb[:]=fb+(c-fb)*(w*min(1,v/max(1,tot)))
        s.lips(fb,*a.talk)
        # brows and lids: the picture itself is pulled, nothing is painted over
        yy,xx=np.mgrid[0:fb.shape[0],0:fb.shape[1]].astype(np.float32);Y=yy/4+100;X=xx/4+592;src=Y.copy();dk=[]
        if abs(a.brow)>.01:
            w=np.exp(-((abs(X-672)-28)/15)**2)*np.exp(-((Y-137)/8.5)**2);src=src+w*a.brow*3.2
        if a.frown>.01:
            dx=abs(X-672);e=np.exp(-((Y-138)/9)**2);src=src-a.frown*e*(3.6*np.exp(-((dx-17)/9)**2)-1.6*np.exp(-((dx-42)/9)**2))
        bl=float(np.clip(a.blink,0,1))
        if bl>.01:
            for ex in(644.6,701.2):
                q=(X-ex)/16.5;on=abs(q)<1;e=np.sqrt(np.clip(1-q**2,0,1));top=159.5-12.2*e;bot=159.5+10.6*e;crease=top-4.5*e-.5
                lid=top+(bot-top)*bl;lash=2.6*e
                inlid=on&(Y>crease)&(Y<=lid);t=(Y-crease)/np.maximum(lid-crease,.1);rest=top-lash
                s1=np.where(Y>lid-lash,top-(lid-Y),crease+(rest-crease)*np.clip((Y-crease)/np.maximum(lid-lash-crease,.1),0,1))
                src=np.where(inlid,s1,src);dk.append((on,lid,e,bl))
        if bl>.01 or abs(a.brow)>.01 or a.frown>.01:
            sy=(src-100)*4
            for c in range(3): fb[...,c]=nd.map_coordinates(fb[...,c].copy(),[sy,xx],order=1,mode='nearest')
        for on,lid,e,b_ in dk:      # lashes on the edge of the lid, and a soft fold above
            k=np.where(on,np.exp(-((Y-lid)/(.55+.75*e))**4),0)*min(1,b_*3);fb[:]=fb*(1-.92*k[...,None])+np.array([.07,.035,.025])*(.92*k[...,None])
        o=np.ones((2784,1520,4),np.float32);o[...,:3]=f;
        im=bpy.data.images.new('face',1520,2784,alpha=False);im.pixels.foreach_set(o[::-1].ravel());im.update();old=s.tex.image;s.tex.image=im
        if old: bpy.data.images.remove(old)
    def material(s):
        ma=s.mat=bpy.data.materials.new('malli');ma.use_nodes=True;t=ma.node_tree;b=t.nodes['Principled BSDF'];N=t.nodes.new;k=t.links.new
        vc=N('ShaderNodeVertexColor');vc.layer_name='Col';im=s.tex=N('ShaderNodeTexImage');im.image=s.img;im.interpolation='Cubic';at=N('ShaderNodeAttribute');at.attribute_name='wf';mx=N('ShaderNodeMixRGB')
        k(at.outputs['Fac'],mx.inputs[0]);k(vc.outputs[0],mx.inputs[1]);k(im.outputs[0],mx.inputs[2]);k(mx.outputs[0],b.inputs['Base Color']);k(mx.outputs[0],b.inputs['Emission Color']);b.inputs['Emission Strength'].default_value=.12
        h=N('ShaderNodeAttribute');h.attribute_name='hair';r=N('ShaderNodeMath');r.operation='MULTIPLY_ADD';k(h.outputs['Fac'],r.inputs[0]);r.inputs[1].default_value=-.2;r.inputs[2].default_value=.6;k(r.outputs[0],b.inputs['Roughness'])
        b.inputs['Specular IOR Level'].default_value=.3;b.inputs['Subsurface Weight'].default_value=.10;b.inputs['Subsurface Scale'].default_value=.006;b.inputs['Subsurface Radius'].default_value=(1,.45,.3)
    # ---- body
    def pose(s,a):
        d=s.d;V=s.V;y=s.y;s.face(a);O=V.copy()
        hip=np.array([0,0,(710-s.HIP)*K]);B=R('z',a.twist)@R('y',a.sway)@R('x',a.lean)
        up=st(418,385,y)[:,None]              # the back bends above the belt
        bod=lambda v:(v-hip)@B.T+hip+[0,0,a.lift]
        # arms, before the body moves
        for i,sd in enumerate((1,-1)):
            S,E,W=(m(d[k][i]) for k in'SEW');fw,out,el,tw=a.arm[sd]
            u=(E-S)/np.linalg.norm(E-S);Ru=R('y',-sd*out)@R('x',fw)
            w=d['armw']*(sd*(d['P'][:,0]-672)>0);on=w>.001;v=V[on]
            e=st(358,386,y[on])[:,None];h=st(438,456,y[on])[:,None]
            Re=R('x',el);hinge=E+[0,.0,0]
            if a.open[sd]:
                f_=d['fw'][on];th=-sd*a.open[sd]*d['fa'][on]*f_;j_=m(d['fj'][on]);q=v-j_;c_,s_=np.cos(th),np.sin(th);v=np.where(f_[:,None]>0,j_+np.stack([c_*q[:,0]+s_*q[:,2],q[:,1],-s_*q[:,0]+c_*q[:,2]],1),v)
                g=(st(466,486,y[on])*st(26,20,d['P'][on,2]-(d['W'][i][2]))*(d['part'][on]==2))[:,None];kn=W+np.array([0,0,-29*K]);v=v*(1-g)+g*((v-kn)@R('y',-sd*a.open[sd]*.25).T+kn)
            if a.roll[sd]:
                g=a.roll[sd]*sd*st(380,440,y[on]);c_,s_=np.cos(g),np.sin(g);ce=E+(W-E)*np.clip((y[on]-372)/74,0,1)[:,None];q=v-ce;v=ce+np.stack([c_*q[:,0]-s_*q[:,1],s_*q[:,0]+c_*q[:,1],q[:,2]],1)
            v1=v*(1-h)+h*((v-W)@R('y',-sd*a.wrist[sd]).T+W)
            v1=(v1-hinge)@Re.T*e+(v1-hinge)*(1-e)+hinge
            if tw:   # the upper arm turns more and more towards the elbow
                g=tw*sd*st(300,372,y[on]);c_,s_=np.cos(g)[:,None],np.sin(g)[:,None];q=v1-S;v1=S+q*c_+np.cross(u,q)*s_+u*(q@u)[:,None]*(1-c_)
            v1=(v1-S)@Ru.T+S;w=w[on][:,None];O[on]=O[on]*(1-w)+v1*w
        if s.hole is not None:
            u_=d['U'];n_=np.where((d['part']==1)&(abs(u_[:,0]-673)<30)&(abs(u_[:,1]-202)<26)&(d['P'][:,2]>0))[0];O[n_,1]+=5.0*K*nd.map_coordinates(s.hole,[(u_[n_,1]-170)*4,(u_[n_,0]-622)*4],order=1)
        if a.talk[1]<-.02:   # oo, oh: the lips come forward
            pu=(d['part']==1)*np.exp(-((d['P'][:,0]-672)/15)**2-((y-201)/8)**2)*(d['P'][:,2]>0);O[:,1]-=pu*-a.talk[1]*(.35+min(1,a.talk[0]*2)*.65)*4.0*K
        # the jaw goes down with the mouth
        if a.talk[0]>.01:
            jw=(d['part']==1)*st(199,214,y)*st(70,45,abs(d['P'][:,0]-672))*st(-5,30,d['P'][:,2]);O[:,2]-=jw*a.talk[0]*4.2*K;O[:,1]+=jw*a.talk[0]*1.5*K
        # head and plaits
        H=R('z',a.shake)@R('y',a.tilt)@R('x',a.nod);w=d['headw'][:,None];O=O*(1-w)+w*((O-s.neck)@H.T+s.neck)
        p=(d['plait']*st(232,345,y))[:,None];O=O+p*np.array([a.hair[0],a.hair[1],a.hair[2] if len(a.hair)>2 else 0])
        O=(bod(O))*up+(O+[0,0,a.lift])*(1-up)
        O[:,0]+=a.x_*np.clip((710-y)/295,0,1)
        # legs and what the skirt does about them
        lz=-float(d['legz'])*K;fl=st(425,640,y)
        for i,sd in enumerate((1,-1)):
            f,z,toe=a.foot[sd];hp=np.array([lz,(710-s.HIP)*K+a.lift]);k0=np.array([lz,(710-s.KNEE)*K]);a0=np.array([lz,(710-s.ANK)*K]);an=a0+[-f,z]
            l1,l2=(s.KNEE-s.HIP)*K,(s.ANK-s.KNEE)*K;v=an-hp;Ln=min(np.linalg.norm(v),(l1+l2)*.9995);v=v/np.linalg.norm(v);q=(l1*l1-l2*l2+Ln*Ln)/(2*Ln);hh=np.sqrt(max(0,l1*l1-q*q));kn=hp+v*q+hh*np.array([v[1],-v[0]])*(1 if v[1]<0 else -1)
            if kn[0]>(hp+v*q)[0]: kn=2*(hp+v*q)-kn
            shin=(an-kn)/np.linalg.norm(an-kn);an2=kn+shin*l2;ang=np.arctan2(-shin[0],-shin[1])
            on=d['leg']&(sd*(d['P'][:,0]-672)>0);v0=V[on];L=np.array([sd*float(d['legx'])*K,a0[0],a0[1]])
            Rs=R('x',-ang);v1=(v0-L)@Rs.T;v2=(v0-L)@R('x',-toe).T;w=st(676,690,y[on])[:,None]
            O[on]=v1*(1-w)+v2*w+[L[0],an2[0],an2[1]]
            # cloth over a knee is a round fold; under the knee it hangs, it does not cling to the shin
            side=st(-.085,.085,sd*V[:,0]);zz=V[:,2];gz=np.linspace(-.02,hp[1]+.10,90);dg=gz[1]-gz[0]
            depth=np.clip((hp[1]-gz)/max(.05,hp[1]-kn[1]),0,1);below=np.clip((kn[1]-gz)/max(.05,kn[1]-an2[1]),0,1.1);rk,ra=kn[0]-lz,an2[0]-lz
            fr=np.minimum(0,rk*depth+(max(-.30,min(ra,rk*.62))-rk)*below);bk=np.maximum(0,rk*depth+(ra*.92-rk)*below)
            fr,bk=(nd.gaussian_filter1d(q_,.060/dg,mode='nearest')*np.clip((hp[1]+.02-gz)/.10,0,1) for q_ in(fr,bk))
            fb_=st(-.05,.05,V[:,1]-lz);push=(np.interp(zz,gz,fr)*(1-fb_*.75)+np.interp(zz,gz,bk)*(.25+.75*fb_))*side
            O[:,1]+=np.where(d['skirt'],push,0)
        sk=d['skirt'];O[sk]+=np.stack([a.flow[0]*fl[sk],a.flow[1]*fl[sk],0*fl[sk]],1)
        O=O@R('z',a.turn).T+[a.x,a.y,0];s.me.vertices.foreach_set('co',O.astype(np.float32).ravel());s.me.update()
def walk(a,dist,amount=1.,stride=.56):
    ph=dist/stride;c=2*np.pi*ph
    for sd,off in((1,0.),(-1,.5)):
        q=(ph+off)%1;h=stride*.30*amount
        if q<.6:
            u=q/.6;f=h-2*h*u;toe=.25*(1-u/.15) if u<.15 else -.7*float(st(.72,1,u));z=.040*float(st(.72,1,u))
        else:
            u=(q-.6)/.4;f=-h+2*h*(u*u*(3-2*u));z=.040*(1-u)+.045*np.sin(np.pi*u);toe=-.7*(1-float(st(0,.6,u)))+.25*float(st(.5,1,u))
        a.foot[sd]=(f,z*amount,toe*amount)
    a.lift=(-.012-.010*np.cos(2*c-.9))*amount;a.sway=.028*np.sin(c+.5)*amount;a.twist=.08*np.cos(c-.4)*amount;a.lean=.035*amount
    for sd in(1,-1):
        w=-sd*np.cos(c-.4);a.arm[sd]=(-(.36*w+.02)*amount,.05*amount,-(.22+.16*max(0,w))*amount-.1*(1-amount),0.)
    a.flow=(.014*np.sin(c)*amount,(.012+.010*np.sin(2*c))*amount);a.hair=(.010*np.sin(c-.5)*amount,-.008*(1+np.sin(2*c-.6))*amount)
    a.tilt=-.025*np.sin(c+.5)*amount;a.nod=(-.01+.014*np.sin(2*c))*amount;a.shake=-a.twist*.7
    return a

def lerp(a,b,q): return a+(b-a)*q
def gait(a,ph,r,stride,amount=1.):
    """One way of moving from a stroll (r=0) to a run (r=1). ph counts whole cycles (both feet).
    A foot on the ground goes back exactly as fast as she goes forward, so it never slides."""
    c=2*np.pi*ph;duty=lerp(.60,.37,r);h=duty*stride/2;A=amount;bias=-.035*r
    for sd,off in((1,0.),(-1,.5)):
        q=(ph+off)%1
        if q<duty:
            u=q/duty;f=bias+h-2*h*u;roll=float(st(lerp(.66,.50,r),1,u));land=max(0,1-u/.16)
            toe=lerp(.26,.10,r)*land-lerp(.62,.95,r)*roll;z=lerp(.036,.062,r)*roll
        else:
            u=(q-duty)/(1-duty);e=u*u*(3-2*u);e=lerp(e,.5-.5*np.cos(np.pi*min(1,u*1.06)),r)
            f=bias-h+2*h*e+r*.05*np.sin(np.pi*u)*(u-.35);z0=lerp(.036,.062,r)
            z=z0*(1-u)**2+lerp(.040,.0,r)*np.sin(np.pi*u)+r*.155*np.sin(np.pi*min(1,u**.72))**1.3
            toe=-lerp(.62,.95,r)*(1-float(st(0,lerp(.55,.75,r),u)))+lerp(.26,.10,r)*float(st(.6,1,u))
        a.foot[sd]=(f*A,z*A,toe*A)
    m2=2*(c-np.pi*duty)                                   # nought when a foot is right under her
    a.lift=A*lerp(-.011+.011*np.cos(m2),-.040-.030*np.cos(m2),r)
    side=np.cos(c-np.pi*duty)                              # +1: the weight is on her left foot
    a.x_=A*lerp(.014,.006,r)*side
    a.sway=A*lerp(-.030,-.020,r)*side;a.twist=A*lerp(.10,.17,r)*np.cos(c-.25);a.lean=A*(lerp(.03,.17,r)+lerp(.008,.02,r)*np.cos(m2+.6))
    for sd in(1,-1):
        w=-sd*np.cos(c-lerp(.35,.15,r));late=-sd*np.cos(c-lerp(.95,.5,r))
        a.arm[sd]=(A*(-lerp(.33,.62,r)*w+lerp(-.02,.22,r)),.05+A*lerp(.02,.16,r),-.16-A*(lerp(.10,1.35,r)+lerp(.15,.22,r)*late),A*r*.30)
        a.wrist[sd]=A*.10*late*(1-r);a.roll[sd]=0.;a.open[sd]=0.
    a.shake=-a.twist*.75;a.tilt=-a.sway*.8;a.nod=-a.lean*.72+A*lerp(.012,.022,r)*np.cos(m2-.9)
    return a
def follow(acts,fps=24,stiff=(9.,11.)):
    """Plaits and skirt are not steered: they are pulled along by what the body did just before."""
    n=len(acts);T=np.array([a.turn for a in acts]);head=np.array([[a.x,a.y,a.lift] for a in acts])
    loc=np.array([[.30*np.sin(a.sway)*1.+.0,-.30*np.sin(a.lean+a.nod*.4),0] for a in acts]);spin=np.array([a.turn+a.twist+a.shake*.8 for a in acts])
    k=4;tt=np.arange((n-1)*k+1)/k;I=lambda v:np.interp(tt,np.arange(n),v);dt=1/fps/k
    from scipy.ndimage import gaussian_filter1d as gf
    P=np.stack([gf(I(head[:,j]),k*.8,mode='nearest') for j in range(3)],1);Lc=np.stack([gf(I(loc[:,j]),k*.8,mode='nearest') for j in range(2)],1);Sp=gf(I(spin),k*.8,mode='nearest');Tu=I(T)
    acc=np.gradient(np.gradient(P,dt,axis=0),dt,axis=0);al=np.gradient(np.gradient(Lc,dt,axis=0),dt,axis=0);asp=np.gradient(np.gradient(Sp,dt),dt)
    c,s_=np.cos(Tu),np.sin(Tu);ax=c*acc[:,0]+s_*acc[:,1]+al[:,0];ay=-s_*acc[:,0]+c*acc[:,1]+al[:,1];az=acc[:,2]
    def spring(f,w,z=.32):
        x=v=0.;o=np.empty(len(f))
        for i,g in enumerate(f): v+=(-g-w*w*x-2*z*w*v)*dt;x+=v*dt;o[i]=x
        return o[::k]
    w1,w2=stiff;hx=spring(ax*.55+asp*.10,w1);hy=spring(ay*.55,w1);hz=spring(az*.55,w1*1.5,.35);sx=spring(ax*.45+asp*.05,w2,.4);sy=spring(ay*.45,w2,.4)
    lim=lambda v,m_:m_*np.tanh(v/m_)
    for i,a in enumerate(acts):
        a.hair=(a.hair[0]+lim(hx[i],.05),a.hair[1]+min(.004,lim(hy[i],.05)-abs(lim(hz[i],.04))*.55),max(0,lim(hz[i],.03)));a.flow=(a.flow[0]+lim(sx[i],.045),a.flow[1]+lim(sy[i],.05))
    return acts
