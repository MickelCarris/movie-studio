import numpy as np
from PIL import Image
from scipy import ndimage as nd
exec(open('join.py').read().split("import sys\n")[0])
d=np.load('joined.npz'); P,F,N,part,wf,col=[d[k] for k in('P','F','N','part','wf','col')]
def er(im,n=5): im=im.copy(); im[...,3]=nd.minimum_filter(im[...,3],n); return im
fr=er(np.array(Image.open('x4_front.png')).astype(float)); 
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
    w=w*(1-wf)*.9; C+=c[:,:3]*w[:,None];T+=w; print(n,xn,(w>.4).mean())
# the back: her blouse and skirt as the asset sheets have them, without plaits and arms
def sheet(p):
    im=np.array(Image.open(p).convert('RGBA')).astype(float); ok=im[...,3]>200; return im,nd.minimum_filter(ok,5)
import glob
for f,y0,y1 in(('MALLI_TORSO',243,409),('MALLI_PELVIS',405,642)):
    im,ok=sheet(glob.glob(f'a/*/02*/{f}.png')[0]); idx=nd.distance_transform_edt(~ok,return_distances=False,return_indices=True)
    a=np.clip(P[:,0].astype(int),0,1343);b=np.clip(P[:,1].astype(int),0,755); cc=im[idx[0][b,a],idx[1][b,a],:3]; inside=nd.binary_dilation(ok,iterations=6)[b,a]
    arm=(abs(P[:,0]-672)>np.interp(P[:,1],[243,330,400,440,500,640],[80,66,68,74,90,200]))
    w=np.clip(-N[:,2]*4+.6,0,1)*(part==0)*(P[:,1]>y0)*(P[:,1]<y1)*inside*(~arm)*(P[:,2]<zn-52)
    keep=1-w; C=C*keep[:,None]+cc*w[:,None]*1.0; T=T*keep+w; wf=wf*keep
A=L(len(P),F); X=C/np.maximum(T,1e-6)[:,None]; known=np.clip(T,0,1)[:,None]
G=C.copy();K=T.copy()[:,None]
for i in range(400):  # colours creep into the places no picture shows
    G=C+(A@G)*(1-known)*.9995; K=T[:,None]+(A@K)*(1-known)*.9995
base=np.where(K>1e-7,G/np.maximum(K,1e-7),0); un=(K[:,0]<=1e-7); print('unreached',un.mean())
if un.any():
    t=cKDTree(P[~un]); base[un]=base[~un][t.query(P[un])[1]]
# the back of the head is hair
hb=((part==1)&(P[:,2]<zn-62)&(P[:,1]<198)&(abs(P[:,0]-672)<62))|((part==1)&(P[:,2]<zn-88)); lum=base.mean(1); fixh=hb&(lum>70); base[fixh]=[26,22,21]; print('hair fixed',fixh.mean())
np.savez('painted.npz',P=P,F=F,part=part,wf=wf,base=base,zn=zn)
