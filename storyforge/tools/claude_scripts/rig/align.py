import numpy as np, cv2, sys
from PIL import Image
def rgba(p): return np.array(Image.open(p).convert('RGBA'))
HEADF=0.22
def overlay(base_p, var_p, out_p, region='mouth'):
    A=rgba(base_p); B=rgba(var_p)
    ga=cv2.cvtColor(A[...,:3],cv2.COLOR_RGB2GRAY).astype(np.float32)/255*(A[...,3]/255)
    gb=cv2.cvtColor(B[...,:3],cv2.COLOR_RGB2GRAY).astype(np.float32)/255*(B[...,3]/255)
    # coarse-to-fine affine ECC
    W=np.eye(2,3,dtype=np.float32)
    for s in (0.25,0.5,1.0):
        a=cv2.resize(ga,None,fx=s,fy=s); b=cv2.resize(gb,None,fx=s,fy=s)
        Ws=W.copy(); Ws[:,2]*=s
        try:
            _,Ws=cv2.findTransformECC(a,b,Ws,cv2.MOTION_AFFINE,(cv2.TERM_CRITERIA_EPS|cv2.TERM_CRITERIA_COUNT,200,1e-6),None,5)
        except cv2.error as e: print('ecc fail',e); 
        W=Ws.copy(); W[:,2]/=s
    h,w=A.shape[:2]
    Bw=cv2.warpAffine(B,W,(w,h),flags=cv2.INTER_LINEAR|cv2.WARP_INVERSE_MAP)
    d=np.abs(A[...,:3].astype(int)-Bw[...,:3].astype(int)).sum(2)*(A[...,3]>200)
    ys,xs=np.where(A[...,3]>20); y0,y1=ys.min(),ys.max(); x0,x1=xs.min(),xs.max()
    head=np.zeros_like(d,bool); head[y0:y0+int((y1-y0)*HEADF), x0:x1]=True
    m=((d>70)&head).astype(np.uint8)
    m=cv2.morphologyEx(m,cv2.MORPH_OPEN,np.ones((3,3),np.uint8))
    n,lab,st,_=cv2.connectedComponentsWithStats(m,8)
    keep=np.zeros_like(m)
    for i in range(1,n):
        if st[i,4]>40: keep[lab==i]=1
    keep=cv2.dilate(keep,np.ones((15,15),np.uint8))
    mask=cv2.GaussianBlur(keep.astype(np.float32),(0,0),5)[...,None]
    out=A.astype(np.float32); out=out*(1-mask)+Bw.astype(np.float32)*mask
    out[...,3]=A[...,3]
    Image.fromarray(out.astype(np.uint8)).save(out_p)
    resid=np.abs(A.astype(int)-Bw.astype(int))[...,:3].sum(2)[(A[...,3]>200)&~head].mean()
    ys,xs=np.where(keep); print(out_p.split('/')[-1],'resid outside head %.1f'%resid,'patch bbox',(xs.min(),ys.min(),xs.max(),ys.max()) if len(xs) else None)
if __name__=='__main__':
    overlay(*sys.argv[1:4])
