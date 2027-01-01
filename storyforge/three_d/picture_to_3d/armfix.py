"""The free arm: coloured, straightened to hang, measured in the picture's pixels; +z looks at the viewer."""
import sys,numpy as np,trimesh
from PIL import Image
from scipy import ndimage as nd
exec(open('join.py').read().split("import sys\n")[0])
P,F=load('arm_1',(76,90,445,680));N=normals(P,F);im=np.array(Image.open('x4_arm.png')).astype(float)
if N[P[:,2]>np.percentile(P[:,2],95),2].mean()<0:F=F[:,::-1];N=-N
S=.5;a,b=(P[:,0]*S).astype(int),(P[:,1]*S).astype(int);D=np.full((400,260),-1e9);np.maximum.at(D,(b,a),P[:,2]);D=nd.grey_closing(D,3);vis=P[:,2]>nd.maximum_filter(D,3)[b,a]-9
ok=nd.minimum_filter(im[...,3]>200,7);i=nd.distance_transform_edt(~ok,return_distances=False,return_indices=True);y,x=P[:,1].astype(int).clip(0,799),P[:,0].astype(int).clip(0,519);c=im[i[0][y,x],i[1][y,x],:3]
# take the picture's own light away, slowly varying part only
w=np.clip((N[:,2]-.1)/.3,0,1)*vis;A=L(len(P),F);G=c*w[:,None];K=w[:,None].copy()
for _ in range(500):G=c*w[:,None]+(A@G)*(1-w)[:,None]*.9995;K=w[:,None]+(A@K)*(1-w)[:,None]*.9995
base=G/np.maximum(K,1e-6);l=base.copy()
for _ in range(400):l=A@l
base=base*(.45+.55*l.mean(0)/l) 
# bones, from slices across the arm
def slc(p,d,r=14):
    m=abs((P-p)@d)<r;m&=np.linalg.norm(P-p,axis=1)<130;lo,hi=np.percentile(P[m],[2,98],axis=0);return (lo+hi)/2
z0=np.median(P[:,2]);u1=np.array([.12,1,0]);u1/=np.linalg.norm(u1);u2=np.array([.58,.81,0]);u2/=np.linalg.norm(u2)
T=slc(np.array([120,130,z0]),u1);E=slc(np.array([140,235,z0]),np.array([.38,.92,0]));W=slc(np.array([318,480,z0]),u2);H=slc(np.array([370,600,z0]),np.array([.35,.94,0]))
print('bones',T.round(),E.round(),W.round(),H.round())
def rotto(a,b):
    a=a/np.linalg.norm(a);b=b/np.linalg.norm(b);v=np.cross(a,b);c=a@b;X=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]);return np.eye(3)+X+X@X/(1+c)
st=lambda a,b_,u:(lambda t:t*t*(3-2*t))(np.clip((u-a)/(b_-a),0,1))
dn=np.array([0,1.,0]);fw=np.array([.0,.985,.17]) # the forearm hangs a little forward
R1,R2=rotto(E-T,dn),rotto(W-E,fw);dh=H-W;R3=rotto(dh,np.array([-.10,.98,.12]))
E1=E;W1=E1+R2@(W-E)
q=(P-E)@(((E-T)/np.linalg.norm(E-T)+(W-E)/np.linalg.norm(W-E))/2);k=st(-34,34,q)[:,None];h=st(-22,26,(P-W)@u2)[:,None]
low=((P-E)@R2.T+E1)*(1-h)+h*((P-W)@R3.T+W1);Q=((P-E)@R1.T+E1)*(1-k)+low*k
T1=(T-E)@R1.T+E1;tip=Q[:,1].max();print('hang',T1.round(),E1.round(),W1.round(),'tip',tip,'top',Q[:,1].min())
np.savez('arm.npz',P=Q,F=F,base=base,T=T1,E=E1,W=W1)
from PIL import ImageDraw
def pic(P,F,base,f,yaw):
    N=normals(P,F);c,s=np.cos(yaw),np.sin(yaw);x=c*(P[:,0]-250)+s*(P[:,2]-z0);z=-s*(P[:,0]-250)+c*(P[:,2]-z0);nz=-s*N[:,0]+c*N[:,2]
    o=np.argsort(z);I=np.full((800,400,3),200.);X=(x+200).astype(int).clip(0,398);Y=P[:,1].astype(int).clip(0,798);lit=(.45+.55*np.clip(nz,0,1))[:,None]*base
    for dx in(0,1):
        for dy in(0,1):I[Y[o]+dy,X[o]+dx]=lit[o]
    return I.astype(np.uint8)
Image.fromarray(np.concatenate([pic(P,F,base,0,0)]+[pic(Q,F,base,0,t) for t in(0,1.57,3.14,-1.57)],1)).save('arm.jpg',quality=92)

# from the wrist up: a clean round arm that follows the made one; the hand stays as it is
def slices(P,ys,r=8):
    c=[]
    for q in ys:
        m=abs(P[:,1]-q)<r;c.append((np.percentile(P[m],3,0)+np.percentile(P[m],97,0))/2)
    return np.array(c)
yt=np.arange(-60,554,6.);n=72;tt=np.arange(n)/n*2*np.pi
ys=np.arange(330,560,6.);c=slices(Q,ys);cx_=np.interp(yt,ys,nd.gaussian_filter1d(c[:,0],2));cz_=np.interp(yt,ys,nd.gaussian_filter1d(c[:,2],2))
RR=np.zeros((len(yt),n))
for j,q in enumerate(yt):
    if q<330: continue
    m=abs(Q[:,1]-q)<7;dx,dz=Q[m,0]-cx_[j],Q[m,2]-cz_[j];an=np.arctan2(dz,dx);rr=np.hypot(dx,dz)
    for k_,a in enumerate(tt):
        e=abs((an-a+np.pi)%(2*np.pi)-np.pi)<.12;RR[j,k_]=np.percentile(rr[e],80) if e.sum()>2 else np.nan
j0=np.where(yt>=330)[0][0]
for j in range(j0,len(yt)):
    b_=np.isnan(RR[j]);RR[j,b_]=np.interp(tt[b_],tt[~b_],RR[j,~b_],period=2*np.pi)
top=RR[j0:j0+4].mean(0);print('radius at the top',top.min(),top.max())
for j in range(j0): 
    k=st(330,200,yt[j]);RR[j]=top*(1-k)+(66-3*np.cos(2*tt))*k
RR[j0:]=nd.gaussian_filter(RR[j0:],(1.2,2.2),mode=('nearest','wrap'));RR=nd.gaussian_filter1d(RR,2,axis=0,mode='nearest');RR+=1.5;RR[-4:]-=np.array([1,3,6,10])[:,None]
G=np.stack([cx_[:,None]+RR*np.cos(tt),np.repeat(yt[:,None],n,1),cz_[:,None]+RR*np.sin(tt)],-1).reshape(-1,3)
a=np.arange(len(yt)-1)[:,None]*n+np.arange(n);b2=np.arange(len(yt)-1)[:,None]*n+(np.arange(n)+1)%n
GF=np.concatenate([np.stack([a,b2,b2+n],-1).reshape(-1,3),np.stack([a,b2+n,a+n],-1).reshape(-1,3)])
keep=Q[:,1]>530;ff=F[keep[F].all(1)]
# the little finger hid behind the others in the picture: a smaller copy of its neighbour
hy=Q[:,1]>640;zz=Q[:,2];hist=np.histogram(zz[Q[:,1]>700],40);print('tips z',[(int(e),int(h)) for h,e in zip(*hist)])
V=[Q];FF=[ff];BB=[base]
np.savez('hand_dbg.npz',Q=Q,F=ff,base=base)
fin=np.zeros(len(Q),bool) if len(sys.argv)<2 else None
fing=(Q[:,1]>655)&(Q[:,2]<28);f1=F[fing[F].all(1)];o=np.array([Q[fing,0].mean(),660,14.]);nq=(Q-o)*np.array([.86,.84,.80])@rotto(np.array([0,1.,0]),np.array([0,1.,-.10])).T+o;k_=st(652,704,Q[:,1])[:,None];nq=o+(nq-o)*(.62+.38*k_)+np.array([4,-10,14.])*(1-k_)+np.array([6,-12,-23.])*k_
from scipy.spatial import cKDTree
tb=cKDTree(Q[(Q[:,1]>300)]);bb=base[Q[:,1]>300]
skin=np.median(base[(Q[:,1]>470)&(Q[:,1]<520)],0)
col=bb[tb.query(np.c_[G[:,0],np.maximum(G[:,1],330),G[:,2]],k=30)[1]].mean(1);kc=st(545,440,G[:,1])[:,None];col=col*(1-kc)+(col*.35+skin*.65)*kc
def norm_ok(P,F): return normals(P,F)
g=normals(G,GF);out=((G-np.stack([np.repeat(cx_,n),G[:,1],np.repeat(cz_,n)],1))*g).sum(1).mean()
if out<0:GF=GF[:,::-1]
V.append(nq);FF.append(f1+len(Q));BB.append(base);V.append(G);FF.append(GF+2*len(Q));BB.append(col)
P_=np.concatenate(V);F_=np.concatenate(FF);B_=np.concatenate(BB);u=np.unique(F_);mp=np.zeros(len(P_),int);mp[u]=np.arange(len(u))
pin=np.r_[np.zeros(len(Q)),np.ones(len(nq)),np.zeros(len(G))][u];X=P_[u]
J=np.stack([np.where(pin>0,128,np.where(X[:,2]>62,139,136)),np.where(pin>0,676,np.where(X[:,2]>62,700,np.where(X[:,2]<28,700,703))),X[:,2]],1).astype(float)
qq=((X-J)*np.array([-.7,.72,0])).sum(1);fw_=st(-15,15,qq)*(X[:,1]>640)*~((X[:,2]>60)&(X[:,1]<660));fa=np.where(X[:,2]>62,.85,1.15)
np.savez('arm.npz',fw=fw_,fj=J,fa=fa,P=P_[u],F=mp[F_],base=B_[u],E=np.array([cx_[np.searchsorted(yt,240)],240,cz_[np.searchsorted(yt,240)]]),W=W1,H=np.array([W1[0],620,W1[2]]))
