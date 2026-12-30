import numpy as np,trimesh
from PIL import Image
from scipy.spatial import cKDTree
import scipy.sparse as sp
from scipy import ndimage as nd
def load(n,box):
    m=trimesh.load(n+'.ply',process=False); c=trimesh.graph.connected_component_labels(m.face_adjacency,node_count=len(m.faces)); cnt=np.bincount(c); m.update_faces(cnt[c]>400); m.remove_unreferenced_vertices()
    v=np.array(m.vertices); lo,hi=v.min(0),v.max(0); sx=(box[2]-box[0])/(hi[0]-lo[0]); sy=(box[3]-box[1])/(hi[1]-lo[1]); print(n,len(v),'scale',sx,sy)
    p=np.stack([box[0]+(v[:,0]-lo[0])*sx,box[1]+(hi[1]-v[:,1])*sy,v[:,2]*(sx+sy)/2],1); return p,np.array(m.faces)
def L(n,F):
    e=np.concatenate([F[:,[0,1]],F[:,[1,2]],F[:,[2,0]]]); e=np.concatenate([e,e[:,::-1]]); A=sp.coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(n,n)).tocsr(); A.data[:]=1
    return sp.diags(1/np.maximum(1,np.asarray(A.sum(1)).ravel()))@A
def normals(p,F):
    fn=np.cross(p[F[:,1]]-p[F[:,0]],p[F[:,2]]-p[F[:,0]]); N=np.zeros_like(p)
    for i in range(3): np.add.at(N,F[:,i],fn)
    return N/(np.linalg.norm(N,axis=1,keepdims=True)+1e-9)
import sys
B,BF=load('bare_1',(563.75,66.75,781.25,710.25)); H,HF=load('head_1',(597,67,747,225))
cx=672
nose=lambda P:P[(abs(P[:,0]-cx)<9)&(P[:,1]>150)&(P[:,1]<200),2].max()
print('nose',nose(B),nose(H)); H[:,2]+=nose(B)-nose(H)
# calm the rough back of the hair
A=L(len(H),HF); zc=np.median(H[:,2]); w=np.clip((nose(H)-48-H[:,2])/25,0,1)*(1-np.clip((H[:,1]-185)/25,0,1)*0.0)
for _ in range(60): H=H+w[:,None]*.6*(A@H-H)
# the body's own head goes inside the new one
hc=np.array([cx,140,H[:,2].mean()]); hc[2]=nose(H)-75
zn=nose(H); f=H[:,2]<zn-105; H[f,2]=zn-105+(H[f,2]-zn+105)*.55
bz=B[:,2]
br=np.clip((abs(B[:,0]-cx)-30)/5,0,1)*np.clip((B[:,1]-192)/5,0,1)*(bz<zn-45)*(bz>-33)
q=np.clip((232-B[:,1])/14,0,1)*(1-br); B=B+(q*np.where(B[:,1]<205,.55,.42))[:,None]*(hc-B)
A=L(len(B),BF)
# a stray lump on the blouse
k=np.exp(-(((B[:,0]-cx)/13)**2+((B[:,1]-330)/11)**2)**2)*(B[:,2]>B[:,2].mean())
for _ in range(500): B=B+k[:,None]*.9*(A@B-B)
A=L(len(H),HF)
for s_ in(-1,1):
    k=np.exp(-(((H[:,0]-cx-s_*20)/6)**2+((H[:,1]-196)/6)**2)**2)*(H[:,2]>zn-45)
    for _ in range(60): H=H+k[:,None]*.6*(A@H-H)
P=np.concatenate([B,H]); F=np.concatenate([BF,HF+len(B)]); part=np.r_[np.zeros(len(B)),np.ones(len(H))]
N=normals(P,F)
if N[part==1][:,2][H[:,2]>nose(H)-20].mean()<0: F=F[:,::-1]; N=-N; print('flip')
# what the camera of the picture saw: a depth map
S=2; W_=300*S;Ht=700*S; ix=lambda P:(np.clip(((P[:,0]-525)*S).astype(int),0,W_-1),np.clip(((P[:,1]-40)*S).astype(int),0,Ht-1))
def seen(depth,a,b):
    D=np.full((Ht,W_),-1e9); np.maximum.at(D,(b,a),depth); D=nd.grey_closing(D,3); return depth>nd.maximum_filter(D,3)[b,a]-3.0
xi,yi=ix(P); vis=seen(P[:,2],xi,yi); wf=np.clip((N[:,2]-.04)/.16,0,1)*vis
fr=np.array(Image.open('x4_noarm.png')).astype(float)
def samp(im,x,y):
    a=np.clip(((x-480)*4).astype(int),0,im.shape[1]-1);b=np.clip(((y-40)*4).astype(int),0,im.shape[0]-1);return im[b,a]
face=(part==1)&(abs(P[:,0]-cx)<46)&(P[:,1]>112)&(P[:,1]<224)&(P[:,2]>nose(H)-52)
wf=np.where(face,np.clip((N[:,2]+.10)/.25,0,1),wf)
c=samp(fr,P[:,0],P[:,1]); wf*=(c[:,3]>200); col=c[:,:3]
np.savez('joined2.npz',P=P,F=F,N=N,part=part,wf=wf,col=col); print(P.min(0),P.max(0),(wf>.5).mean())
