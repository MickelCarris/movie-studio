"""Cuts the figure into head, arms, legs, skirt and says which bone moves what."""
import numpy as np, fast_simplification as fs
from scipy.spatial import cKDTree
from scipy import ndimage as nd
from PIL import Image
import glob
exec(open('join.py').read().split("import sys\n")[0])
z=np.load('chubby2.npz');P0,F0,U0,part0,wf0,base0=z['P'],z['F'],z['UV'],z['part'],z['wf'],z['base'];zn=float(z['zn'])
Vs,Fs,pt=[],[],[];n=0
for k,target in((0,230000),(1,170000)):
    fm=(part0[F0]==k).all(1);f=F0[fm];ids=np.unique(f);mp=np.zeros(len(P0),int);mp[ids]=np.arange(len(ids))
    v,f2=fs.simplify(P0[ids].astype(np.float32),mp[f].astype(np.int32),target_count=target,agg=4); print(k,len(v),len(f2))
    dd,ii=cKDTree(P0[ids]).query(v,k=6);w=1/(dd+.05)**2;w/=w.sum(1,keepdims=True)
    g=lambda a:(a[ids][ii]*w[...,None]).sum(1) if a.ndim>1 else (a[ids][ii]*w).sum(1)
    Vs.append(np.c_[v,g(U0),g(wf0),g(base0)]);Fs.append(f2+n);pt.append(np.full(len(v),k));n+=len(v)
D=np.concatenate(Vs);F=np.concatenate(Fs);part=np.concatenate(pt);P,U,wf,base=D[:,:3],D[:,3:6],D[:,6],D[:,7:10]
A=L(len(P),F);cx=672;x=P[:,0]-cx;ax=abs(x);y=P[:,1];zz=P[:,2];B=part==0
st=lambda a,b,u:(lambda t:t*t*(3-2*t))(np.clip((u-a)/(b-a),0,1))
tx=np.array(Image.open('x4_noarm.png')).astype(float)
def tex(U):return np.stack([nd.map_coordinates(tx[...,k],[(U[:,1]-40)*4,(U[:,0]-480)*4],order=1,mode='nearest') for k in range(3)],1)
TC=tex(U);seen=wf>.35;shown=base*(1-wf)[:,None]+TC*wf[:,None]
# each plait has a middle line; what lies round it is hair (or ribbon), what does not is cloth
near=np.full(len(P),9.);rib=np.zeros(len(P),bool);yy_=np.arange(238,374,4.)
for s in(1,-1):
    c=[];rr=[]
    for q in yy_:
        m=B&(s*x>14)&(s*x<66)&(abs(y-q)<4)&seen&(TC.mean(1)<70)&(zz>np.percentile(zz[B&(abs(y-q)<4)&(ax<66)],55))
        if m.sum()<12:c.append([np.nan]*2);rr.append(np.nan);continue
        lo,hi=np.percentile(P[m,0],[4,96]);R_=np.clip((hi-lo)/2,5,13);c.append([(lo+hi)/2,np.percentile(zz[m],92)-R_]);rr.append(R_)
    c=np.array(c);rr=np.array(rr);ok=~np.isnan(rr);w0=rr.copy();rr=np.interp(yy_,[238,290,318,352,360],[13.5,12,12,7,5])
    c[ok,1]+=w0[ok]-rr[ok]
    c=np.stack([nd.gaussian_filter1d(nd.median_filter(np.interp(yy_,yy_[ok],c[ok,k]),5),2) for k in(0,1)],1)
    last=yy_[ok].max()+3;print('plait',s,last,np.c_[yy_,c-[cx,0],rr][::5].round())
    e=np.hypot(P[:,0]-np.interp(y,yy_,c[:,0]),zz-np.interp(y,yy_,c[:,1]))/np.interp(y,yy_,rr);near=np.where(B&(s*x>0)&(y>238)&(y<last),np.minimum(near,e),near)
nz=normals(P,F)[:,2];rb=(y>291)&(y<312);pl_=near<1.45;pale=shown.mean(1)>62
hair=np.array([30,25,24.])
m=pl_&~rb&(pale|(shown[:,0]-shown[:,2]>16));base[m]=hair;wf[m]=0;print('hair',m.sum())
m=pl_&rb&(shown.mean(1)<62)&(near<1.45);
mus0=B&(y>315)&(y<380)&(wf>.8)&(TC[:,2]<.4*TC[:,0])&(TC.mean(1)>90);mc0=np.median(TC[mus0],0)
base[m]=mc0;wf[m]=0
m=B&(near>=1.75)&(y>250)&(y<404)&(ax<72)&(shown.mean(1)<88);base[m]=mc0*.93;wf[m]=0;print('cloth',m.sum())
far=np.clip((near-1.75)*3,0,1)*B*(y>250)*(y<398)*(wf<.5);b2=base.copy()
for _ in range(25):b2=np.where((far>0)[:,None],A@b2,base)
base=np.where((far>0)[:,None],b2,base)
# the cheek's edge: the picture's own skin goes on round to the ear
H_=part==1;sk_=H_&(shown.mean(1)>75)&(y>118);fix=sk_&(wf>.75);g=np.where(fix[:,None],TC,0);k=fix.astype(float)
for _ in range(260):g=np.where(fix[:,None],TC,(A@g)*sk_[:,None]);k=np.where(fix,1,(A@k)*sk_)
ear=st(66,72,ax);m=sk_&(k>1e-4);n_=g/np.maximum(k,1e-6)[:,None];u=(m*(1-ear*.7)*(wf<=.75))[:,None];base=base*(1-u)+n_*u
# hair at the nape is gathered in, not cut straight
b_=H_&(shown.mean(1)<60)&(zz<25);t=b_.astype(float)
for _ in range(6):t=A@t
t=t*st(160,222,y)*st(30,-10,zz);P[:,2]+=(-28-P[:,2])*.45*t*(P[:,2]<-28);P[:,0]+=(cx-P[:,0])*.35*t;P[:,1]-=12*t
t2=np.clip(t*3,0,1)*.6
for _ in range(45):P=P+t2[:,None]*(A@P-P)
x=P[:,0]-cx;ax=abs(x);y=P[:,1];zz=P[:,2]
r,gc,bc=base.T;dark=base.mean(1)<62;cloth=(bc/np.maximum(r,1)<.36)&~dark;skin=~cloth&~dark
# arm axis: the middle of the skin-coloured part at each height
# the sleeve and the arm that hangs in it
S={};E={};Wr={};sh=np.zeros(len(P))
arm=np.zeros(len(P),bool)
for s in(1,-1):
    for q in(296,304,310,316,322,328):
        m=B&(s*x>57)&(abs(y-q)<3);print(s,q,m.sum(),np.percentile(P[m],[3,97],axis=0).round().ravel()[[0,3,2,5]] if m.sum()>20 else '')
    m=B&(s*x>60)&(abs(y-313)<4)&(~dark)&(zz<42);o=(np.percentile(P[m],3,0)+np.percentile(P[m],97,0))/2
    S[s]=np.array([cx+s*62.,266,o[2]]);E[s]=np.array([o[0]+s*9,372,o[2]-1]);Wr[s]=E[s]+[0,74,10]
    u=(np.array([o[0],313,o[2]])-S[s]);u/=np.linalg.norm(u);t=(P-S[s])@u
    sh=np.maximum(sh,B*(s*x>0)*st(-16,26,t)*st(50,61,s*x-np.clip((300-y)*.12,-3,8)))
hairy0=B&dark&(ax>24)&(ax<64)&(y<365)
low_=B&(y>283);
for _ in range(8):sh=np.where(hairy0|low_,0,A@sh)
sh[(B)&(y>340)]=0;sh=np.where(B&(y>283)&(zz>40),0,sh)
hw=np.where(B,(1-st(216,248,y)),1.);pl=B&dark&(ax>27)&(ax<62)&(y<365);q=pl.astype(float)
for _ in range(25): q=A@q
hw=np.where(B,hw*(1-q)+q*(1-st(222,300,y)),1.)
QP=q;TB=np.zeros(len(P),int);leg=B&(~arm)&((y>642)|((y>560)&(np.hypot(ax-27,zz-np.median(zz[B&(y>650)&(y<670)]))<20)))
skirt=B&~arm&~leg&(y>404)
B0,ax0,y0,z0,h0,near0=B,ax,y,zz,hairy0,near;a=dict(np.load('arm.npz'));ya=a['P'][:,1];cA=a['base'][(ya>380)&(ya<500)].mean(0);cH=np.median(a['base'][(ya>556)&(ya<610)],0);kh=st(505,560,ya)*(1-.45*st(600,720,ya));a['base']=a['base']*(1+(cA/cH-1)*kh[:,None]);print('hand tone',cA/cH);ae=a['E'];nv=len(P);ex=[];FW=np.zeros(len(P));FJ=np.zeros((len(P),3));FA=np.zeros(len(P))
for s in(1,-1):
    q=(a['P']-ae)*np.array([.272,.258,.272])*[s,1,1];yy=q[:,1]+372;up_=np.clip((372-yy)/59,0,1.4)
    FW=np.r_[FW,a['fw']];FA=np.r_[FA,a['fa']];FJ=np.r_[FJ,(a['fj']-ae)*np.array([.272,.258,.272])*[s,1,1]+E[s]]
    q=q+E[s]-np.outer(up_,[s*9,0,-1]);ff=a['F'][:,::-1] if s<0 else a['F']
    P=np.r_[P,q];U=np.r_[U,q];wf=np.r_[wf,np.zeros(len(q))];base=np.r_[base,a['base']];part=np.r_[part,np.full(len(q),2)];sh=np.r_[sh,np.ones(len(q))];hw=np.r_[hw,np.zeros(len(q))];Z0=np.zeros(len(q),bool);
    globals()['q_']=None;ex.append((ff+nv));nv+=len(q);leg=np.r_[leg,Z0];skirt=np.r_[skirt,Z0]

# sleeves of cloth over the arms: the made ones were fused with the arm, so they go
old=B0&(y0<336)&(((ax0>57)&(y0>284)&(z0<46)&~h0)|((ax0>65)&(y0>284)));oldp=np.zeros(len(P),bool);oldp[:len(old)]=old;
for s in(1,-1):
    S0=np.array([cx+s*61.,264,E[s][2]+1]);C=np.array([E[s][0]-s*7.5,319,E[s][2]+2]);q=P-S0;ln=np.linalg.norm(C-S0);dd=(C-S0)/ln;t=q@dd;r_=np.linalg.norm((q-t[:,None]*dd)*[1,1,.86],axis=1);t=t/ln
    oldp|=(part==0)&(t>.10)&(r_<27)&(P[:,2]<48)&(s*(P[:,0]-cx)>56)&(P[:,1]<336)
    w_=(part==0)*st(-.20,.06,t)*(t<.7)*(r_<34)*st(50,57,s*(P[:,0]-cx))*(P[:,1]<336)*(P[:,2]<50)*(base.mean(1)>50);R_=np.interp(t,[0,.12,.3,.5,1],[9,17.5,21,21.8,22.8])*.80
    rad_=q-t[:,None]*ln*dd;rl=np.linalg.norm(rad_*[1,1,1/1.17],axis=1);f_=np.minimum(1,R_/np.maximum(rl,1));P=P-(rad_*(1-f_)[:,None])*w_[:,None]*st(0,.12,t)[:,None]
mus=(part==0)&(P[:,1]>285)&(P[:,1]<380)&(wf>.8)&(base[:,2]<.4*base[:,0])&(base.mean(1)>80);mc=np.median(base[mus],0)
kc=((part==0)&(P[:,1]>236)&(P[:,1]<300)&(base.mean(1)>62))*st(50,58,abs(P[:,0]-cx));base=base*(1-kc)[:,None]+mc*kc[:,None];wf=wf*(1-kc)
F=F[~oldp[F].any(1)]
im=np.array(Image.open('x4_noarm.png')).astype(float);nt,na=64,96;ta=np.linspace(0,1,nt);an=np.arange(na)/na*2*np.pi
for s in(1,-1):
    S0=np.array([cx+s*61.,264,E[s][2]+1]);C=np.array([E[s][0]-s*7.5,319,E[s][2]+2]);d_=(C-S0)/np.linalg.norm(C-S0);e1=np.array([d_[1],-d_[0],0])*(1 if d_[1]*s>0 else -1);e2=np.array([0,0,1.])
    T_,A_=np.meshgrid(np.r_[ta,.985,.93],an,indexing='ij');rr=np.interp(T_,[0,.12,.3,.5,1],[9,17.5,21,21.8,22.8]);rr[-2]-=1.6;rr[-1]-=2.4
    fold=1+.035*np.sin(3*A_+1.3*s)*T_+.02*np.sin(7*A_+2)*T_**2
    G=(S0+T_[...,None]*(C-S0)+(rr*fold*np.cos(A_))[...,None]*e1+(rr*1.17*fold*np.sin(A_))[...,None]*e2).reshape(-1,3);n0=len(P)
    v_=1-abs(((A_/np.pi)+1)%2-1);v_=.06+.80*np.clip(v_,0,1);px=(1-T_)*((1-v_)*735+v_*747)+T_*((1-v_)*743.5+v_*762);py=(1-T_)*((1-v_)*270+v_*264)+T_*((1-v_)*320.5+v_*311)
    if s<0: px=1344.5-px
    col=np.stack([nd.map_coordinates(im[...,k],[(py-40)*4,(px-480)*4],order=1) for k in range(3)],-1)
    kt=st(.35,.62,T_)[...,None];col=mc*(1-kt)+col*kt;col[-2:]*=.6
    a_=np.arange(nt+1)[:,None]*na+np.arange(na);b_=np.arange(nt+1)[:,None]*na+(np.arange(na)+1)%na;gf=np.concatenate([np.stack([a_,b_,b_+na],-1).reshape(-1,3),np.stack([a_,b_+na,a_+na],-1).reshape(-1,3)])
    g_=normals(G,gf)
    if ((G-(S0+T_.reshape(-1,1)*(C-S0)))*g_).sum(1).mean()<0: gf=gf[:,::-1]
    P=np.r_[P,G];U=np.r_[U,G];wf=np.r_[wf,np.zeros(len(G))];base=np.r_[base,col.reshape(-1,3)];part=np.r_[part,np.full(len(G),3)];sh=np.r_[sh,st(-.12,.45,T_).ravel()];hw=np.r_[hw,np.zeros(len(G))];leg=np.r_[leg,np.zeros(len(G),bool)];skirt=np.r_[skirt,np.zeros(len(G),bool)];ex.append(gf+n0)
# the hole the old sleeves left at her sides: an under-shirt, a hair smaller than the body
ty=np.arange(262,352,3.);nb=90;tb_=np.arange(nb)/nb*2*np.pi;RB=[];ZB=[]
for q in ty:
    m=B0&(abs(y0-q)<4)&(ax0<57)&(near0>1.5);zt=P[:len(B0)][m][:,2];zc_=(np.percentile(zt[ax0[m]<25],3)+np.percentile(zt[ax0[m]<25],90))/2;dx,dz=P[:len(B0)][m][:,0]-cx,zt-zc_;a_n=np.arctan2(dz,dx);r_n=np.hypot(dx,dz);row=[]
    for a_ in tb_:
        e=abs((a_n-a_+np.pi)%(2*np.pi)-np.pi)<.10;fb=1/np.hypot(np.cos(a_)/55,np.sin(a_)/max(20,np.percentile(abs(dz),92)));v=np.percentile(r_n[e],70) if e.sum()>4 else fb;row.append(min(v,fb*1.03) if abs(np.cos(a_))>.55 else min(v,fb))
    RB.append(row);ZB.append(zc_)
RB=nd.gaussian_filter(np.array(RB),(2,2),mode=('nearest','wrap'))-1.2;ZB=nd.gaussian_filter1d(np.array(ZB),2)
G=np.stack([cx+RB*np.cos(tb_),np.repeat(ty[:,None],nb,1),ZB[:,None]+RB*np.sin(tb_)],-1).reshape(-1,3);n0=len(P);k_=np.arange(len(ty)-1)[:,None]*nb;a_=k_+np.arange(nb);b_=k_+(np.arange(nb)+1)%nb
gf=np.concatenate([np.stack([a_,b_,b_+nb],-1).reshape(-1,3),np.stack([a_,b_+nb,a_+nb],-1).reshape(-1,3)]);g_=normals(G,gf)
if ((G-[cx,0,0])*g_)[:,0].mean()<0:gf=gf[:,::-1]
gf=gf[(abs(G[gf][:,:,0]-cx)>41).all(1)];z_=np.zeros(len(G));P=np.r_[P,G];U=np.r_[U,G];wf=np.r_[wf,z_];base=np.r_[base,np.tile(mc*.93,(len(G),1))];part=np.r_[part,z_+4];sh=np.r_[sh,z_];hw=np.r_[hw,z_];leg=np.r_[leg,z_>1];skirt=np.r_[skirt,z_>1];ex.append(gf+n0)
F=np.concatenate([F]+ex);pq=np.r_[QP,np.zeros(len(P)-len(QP))]
lgz=np.median(zz[B&(y>650)&(y<670)]);lgx=np.median(ax[B&(y>650)&(y<670)]);print(lgz,lgx)
pad=len(P)-len(FW);FW=np.r_[FW,np.zeros(pad)];FA=np.r_[FA,np.zeros(pad)];FJ=np.r_[FJ,np.zeros((pad,3))]
np.savez_compressed('rig.npz',fw=FW.astype(np.float32),fa=FA.astype(np.float32),fj=FJ.astype(np.float32),P=P.astype(np.float32),F=F.astype(np.int32),U=U.astype(np.float32),wf=wf.clip(0,1).astype(np.float32),base=base.clip(0,255).astype(np.uint8),part=part.astype(np.uint8),armw=sh.astype(np.float32),headw=hw.astype(np.float32),plait=pq.astype(np.float32),leg=leg,skirt=skirt,
  S=np.stack([S[1],S[-1]]),E=np.stack([E[1],E[-1]]),W=np.stack([Wr[1],Wr[-1]]),legz=lgz,legx=lgx)
