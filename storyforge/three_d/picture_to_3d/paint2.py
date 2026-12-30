import numpy as np
from PIL import Image
from scipy import ndimage as nd
exec(open('join.py').read().split("import sys\n")[0])
d=np.load('joined2.npz'); P,F,N,part,wf,col=[d[k] for k in('P','F','N','part','wf','col')]
def er(im,n=5): im=im.copy(); im[...,3]=nd.minimum_filter(im[...,3],n); return im
fr=er(np.array(Image.open('x4_noarm.png')).astype(float)); 
def samp(im,x,y):
    a=((x-480)*4).astype(int);b=((y-40)*4).astype(int);ok=(a>=0)&(b>=0)&(a<im.shape[1])&(b<im.shape[0]);o=np.zeros((len(x),4));o[ok]=im[b[ok],a[ok]];return o
c=samp(fr,P[:,0],P[:,1]); wf=wf*np.clip((c[:,3]-150)/80,0,1); C=c[:,:3]*wf[:,None]; T=wf.copy()
zn=P[(part==1)&(abs(P[:,0]-672)<9)&(P[:,1]>150)&(P[:,1]<200),2].max()
for n,s in(('side_left',1),('side_right',-1)):
    im=er(np.array(Image.open(f'x4_{n}.png')).astype(float)); A=np.array(Image.open(f'{n}.png'))[...,3]>128
    row=np.where(A[165:190].any(0))[0]; xn=row.min() if s>0 else row.max()
    x=xn+s*(zn-P[:,2]); k=np.stack([x,P[:,1]],1)
    S=2;W_,Ht=800,1500; a=np.clip(((x-480)*S).astype(int),0,W_-1);b=np.clip(((P[:,1]-30)*S).astype(int),0,Ht-1);dep=s*P[:,0]
    D=np.full((Ht,W_),-1e9);np.maximum.at(D,(b,a),dep);D=nd.grey_closing(D,3);vis=dep>nd.maximum_filter(D,3)[b,a]-3
    c=samp(im,x,P[:,1]); w=np.clip((s*N[:,0]-.25)/.35,0,1)*vis*np.clip((c[:,3]-150)/80,0,1)
    lm=c[:,:3].mean(1); c[:,:3]*=np.where((part==1)&(lm>150),150/np.maximum(lm,1),1)[:,None]
    # hair of the picture's side view may only colour hair, never a cheek
    w*=~((part==0)&(P[:,1]<648)&(P[:,1]>234))
    w=w*(1-wf)*.9; C+=c[:,:3]*w[:,None];T+=w; print(n,xn,(w>.4).mean())
# the back: her blouse and skirt as the asset sheets have them, without plaits and arms
def sheet(p):
    im=np.array(Image.open(p).convert('RGBA')).astype(float); ok=im[...,3]>200; return im,nd.minimum_filter(ok,5)
import glob
for f,y0,y1 in(('MALLI_TORSO',243,402),):
    im,ok=sheet(glob.glob(f'a/*/02*/{f}.png')[0]); idx=nd.distance_transform_edt(~ok,return_distances=False,return_indices=True)
    a=np.clip(P[:,0].astype(int),0,1343);b=np.clip(P[:,1].astype(int),0,755); cc=im[idx[0][b,a],idx[1][b,a],:3]; inside=nd.binary_dilation(ok,iterations=6)[b,a]
    arm=(abs(P[:,0]-672)>np.interp(P[:,1],[243,330,400,440,500,640],[80,66,200,200,200,200]))
    w=np.clip(-N[:,2]*4+.6,0,1)*(part==0)*(P[:,1]>y0)*(P[:,1]<y1)*inside*(~arm)*(P[:,2]<-14)
    keep=1-w; C=C*keep[:,None]+cc*w[:,None]*1.0; T=T*keep+w; wf=wf*keep
# the skirt goes round: the same cloth, mirrored, on her sides and back
sk=(part==0)&(P[:,1]>398)&(P[:,1]<652)&~((P[:,1]>636)&(C.mean(1)<1)&False)
row=np.clip(((P[:,1]-40)*4).astype(int),0,2783);al=fr[...,3]>200;hw=np.array([ (np.where(r)[0].max()-np.where(r)[0].min())/8 if r.any() else 1 for r in al]);hw=np.maximum(nd.uniform_filter1d(hw,9),40)
yb=np.arange(398,653,4.);zm=np.array([np.percentile(P[sk&(abs(P[:,1]-q)<4),2],[2,98]).mean() for q in yb]);zc=np.interp(P[:,1],yb,nd.gaussian_filter1d(zm,3))
th=np.arctan2(P[:,0]-672,P[:,2]-zc);fo=np.where(abs(th)>np.pi/2,np.sign(th)*(np.pi-abs(th)),th);fr2=fr[...,:3].copy();lu=fr2.mean(-1);okm=fr[...,3]>200;num=nd.gaussian_filter(np.where(okm,lu,0),(40,45));den=nd.gaussian_filter(okm.astype(float),(40,45));low=num/np.maximum(den,.05);tg=np.array([np.median(l[o_]) if o_.any() else 100 for l,o_ in zip(low,okm)]);gain=np.clip(nd.gaussian_filter1d(tg,25)[:,None]/np.maximum(low,20),.7,1.7);frf=fr.copy();frf[...,:3]=np.clip(fr2*gain[...,None],0,235)
u=672+fo/(np.pi/2)*hw[row]*.86
cw=samp(frf,u,P[:,1]);good=sk&(cw[:,3]>200);front_=np.clip((N[:,2]-.12)/.3,0,1)*(wf>.02);w=np.where(good,1-front_,0)
C=C/np.maximum(T,1e-6)[:,None]*np.minimum(T,1)[:,None];C=C*(1-w)[:,None]+cw[:,:3]*w[:,None];T=np.minimum(T,1)*(1-w)+w;wf=np.where(good,np.minimum(wf,front_),wf)
sm=(part==0)&(P[:,1]>240)&(P[:,1]<300)&(abs(P[:,0]-672)>52);mus=(part==0)&(P[:,1]>280)&(P[:,1]<380)&(wf>.8)&(C[:,2]<.4*C[:,0])&(C.mean(1)>80);mc=np.median(C[mus],0);k_=(.7*np.clip((abs(P[:,0]-672)-52)/6,0,1)*sm);C=C*(1-k_)[:,None]+mc*k_[:,None];T=T*(1-k_)+k_;wf=wf*(1-k_)
A=L(len(P),F); X=C/np.maximum(T,1e-6)[:,None]; known=np.clip(T,0,1)[:,None]
G=C.copy();K=T.copy()[:,None]
for i in range(400):  # colours creep into the places no picture shows
    G=C+(A@G)*(1-known)*.9995; K=T[:,None]+(A@K)*(1-known)*.9995
base=np.where(K>1e-7,G/np.maximum(K,1e-7),0); un=(K[:,0]<=1e-7); print('unreached',un.mean())
if un.any():
    t=cKDTree(P[~un]); base[un]=base[~un][t.query(P[un])[1]]
# the back of the head is hair
hb=((part==1)&(P[:,2]<zn-62)&(P[:,1]<198)&(abs(P[:,0]-672)<62))|((part==1)&(P[:,2]<zn-88)); lum=base.mean(1); fixh=hb&(lum>70); base[fixh]=[26,22,21]; print('hair fixed',fixh.mean())
tf=np.interp(P[:,1],[245,270,300,320,340,365],[22,42,55,62,69,72]);axx=abs(P[:,0]-672);pb=(part==0)&(axx>22)&(axx<64)&(P[:,2]>tf)&(P[:,1]>240)&(P[:,1]<366)&((P[:,1]<291)|(P[:,1]>315))&(wf<.35)&(base.mean(1)>50);base[pb]=[27,23,22];print('plaits',pb.sum())
np.savez('painted2.npz',P=P,F=F,part=part,wf=wf,base=base,zn=zn)
