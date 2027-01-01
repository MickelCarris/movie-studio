import numpy as np
exec(open('join.py').read().split("import sys\n")[0])
d=dict(np.load('painted2.npz')); P=d['P'].copy();F=d['F'];part=d['part'];zn=float(d['zn']);cx=672;N=normals(P,F);x=P[:,0]-cx;ax=abs(x);y=P[:,1];z=P[:,2]
A=L(len(P),F); Ns=N.copy()
for _ in range(25): Ns=A@Ns
Ns/=np.linalg.norm(Ns,axis=1,keepdims=True)+1e-9
b=lambda u,c,s:np.exp(-((u-c)/s)**2); st=lambda a,b_,u:(lambda t:t*t*(3-2*t))(np.clip((u-a)/(b_-a),0,1))
Q=P.copy(); H=part==1; front=np.clip((z-(zn-75))/30,0,1)
# round cheeks and a soft jaw
ch=H*front*(b(ax,37,15)*b(y,187,17)); Q+=Ns*(ch*5.5)[:,None]; Q[:,1]+=ch*1.5
jw=H*front*b(ax,24,20)*b(y,212,12); Q+=Ns*(jw*4.2)[:,None]
Q[:,2]+=H*b(ax,0,26)*b(y,222,10)*np.clip((zn-20-z)/30,0,1)*0
# the body: arms, tummy, legs, neck
hairy=(d['base'].mean(1)<62)&(ax>27)&(ax<64)&(y<360)
B=(~H)&(y>226)
arm=st(66,74,ax)*st(270,290,y)*(1-st(318,326,y)); hand=0*y
leg=st(640,652,y)*(1-st(672,690,y)); foot=st(672,690,y); neck=(ax<30)*st(228,236,y)*(1-st(246,262,y)); torso=st(250,275,y)*(1-st(400,425,y))*(1-st(60,72,ax)); sk=st(400,425,y)*(1-st(640,648,y))*(1-arm)*(1-hand)
g=B*(~hairy)*(4.6*arm+2.0*hand+4.2*leg+1.8*foot+4.0*neck+3.6*torso+3.0*sk+ (1-st(60,72,ax)*0)*0)
sl=B*(~hairy)*st(56,68,ax)*st(245,258,y)*(1-st(280,300,y)); g=g+sl*3.6
for _ in range(110): g=A@g
Q+=Ns*g[:,None]
# plaits lie on the fuller body
h=(B*hairy*(y>235)).astype(float)
for _ in range(60): h=A@h
Q[:,2]+=h*3.6;zz_=Q[:,2];Q[:,2]=np.where((~H)&(y>250)&(y<365)&(zz_>66)&(ax>20),66+(zz_-66)*.4,zz_)
# the head sits a little lower: a child's short neck
s=1.045; w=np.where(H,1,1-st(212,240,y))[:,None]; c=np.array([cx,214,z[H].mean()]); Q=Q*(1-w)+w*((Q-c)*s+c+[0,3.5,0])
nk=(~H)*(ax<34)*st(222,232,y)*(1-st(262,272,y))*(~hairy)
for _ in range(40): Q=Q+(nk*.6)[:,None]*(A@Q-Q)
ey=H*np.clip(1.5-np.hypot((ax-28.3)/14,(y-159)/12),0,.5)*2*front
for _ in range(120): Q=Q+(ey*.6)[:,None]*(A@Q-Q)
tf=np.interp(Q[:,1],[312,320,340,365],[60,64,71,74])-13*np.clip((ax-20)/40,0,1)**2-9
mu=((~H)&(P[:,1]>313)&(P[:,1]<372)&(ax>14)&(ax<62)&(Q[:,2]>tf)&(d['base'].mean(1)>66)&(d['base'][:,0]>95)).astype(float)
print('bulge',mu.sum());mk=mu.copy()
for _ in range(3): mk=A@mk
hr=(~H)&(d['base'].mean(1)<60);mk=np.where(hr,0,mk);Q[:,2]=np.where(Q[:,2]>tf,Q[:,2]*(1-mk)+tf*mk,Q[:,2])
d['UV']=P;d['P']=Q; np.savez('chubby2.npz',**d)
