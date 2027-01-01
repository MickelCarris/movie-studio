import numpy as np
exec(open('join.py').read().split("import sys\n")[0])
d=dict(np.load('painted.npz')); P=d['P'].copy();F=d['F'];part=d['part'];zn=float(d['zn']);cx=672;N=normals(P,F);x=P[:,0]-cx;ax=abs(x);y=P[:,1];z=P[:,2]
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
arm=st(66,74,ax)*st(270,290,y)*(1-st(425,455,y)); hand=st(66,74,ax)*st(425,455,y)*(1-st(500,505,y))
leg=st(640,652,y)*(1-st(672,690,y)); foot=st(672,690,y); neck=(ax<30)*st(228,236,y)*(1-st(246,262,y)); torso=st(250,275,y)*(1-st(400,425,y))*(1-st(60,72,ax)); sk=st(400,425,y)*(1-st(640,648,y))*(1-arm)*(1-hand)
g=B*(~hairy)*(4.6*arm+2.0*hand+4.2*leg+1.8*foot+4.0*neck+3.6*torso+3.0*sk+ (1-st(60,72,ax)*0)*0)
sl=B*(~hairy)*st(56,68,ax)*st(245,258,y)*(1-st(280,300,y)); g=g+sl*3.6
for _ in range(110): g=A@g
Q+=Ns*g[:,None]
# plaits lie on the fuller body
h=(B*hairy*(y>235)).astype(float)
for _ in range(60): h=A@h
Q[:,2]+=h*3.6
# the head sits a little lower: a child's short neck
s=1.045; w=np.where(H,1,1-st(212,240,y))[:,None]; c=np.array([cx,214,z[H].mean()]); Q=Q*(1-w)+w*((Q-c)*s+c+[0,3.5,0])
nk=(~H)*(ax<34)*st(222,232,y)*(1-st(262,272,y))*(~hairy)
for _ in range(40): Q=Q+(nk*.6)[:,None]*(A@Q-Q)
d['UV']=P;d['P']=Q; np.savez('chubby.npz',**d)
