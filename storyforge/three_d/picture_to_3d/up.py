import torch,torch.nn as nn,torch.nn.functional as F,numpy as np
from PIL import Image
torch.set_grad_enabled(False)
class RDB(nn.Module):
    def __init__(s,n=64,g=32):
        super().__init__()
        for i in range(5): setattr(s,f'conv{i+1}',nn.Conv2d(n+i*g,g if i<4 else n,3,1,1))
    def forward(s,x):
        L=[x]
        for i in range(4): L.append(F.leaky_relu(getattr(s,f'conv{i+1}')(torch.cat(L,1)),.2))
        return s.conv5(torch.cat(L,1))*.2+x
class RR(nn.Module):
    def __init__(s): super().__init__(); s.rdb1,s.rdb2,s.rdb3=RDB(),RDB(),RDB()
    def forward(s,x): return s.rdb3(s.rdb2(s.rdb1(x)))*.2+x
class Net(nn.Module):
    def __init__(s):
        super().__init__(); s.conv_first=nn.Conv2d(3,64,3,1,1); s.body=nn.Sequential(*[RR() for _ in range(23)])
        for n in('conv_body','conv_up1','conv_up2','conv_hr'): setattr(s,n,nn.Conv2d(64,64,3,1,1))
        s.conv_last=nn.Conv2d(64,3,3,1,1)
    def forward(s,x):
        f=s.conv_first(x); f=f+s.conv_body(s.body(f)); l=lambda a:F.leaky_relu(a,.2)
        f=l(s.conv_up1(F.interpolate(f,scale_factor=2))); f=l(s.conv_up2(F.interpolate(f,scale_factor=2))); return s.conv_last(l(s.conv_hr(f)))
net=Net(); net.load_state_dict(torch.load('esr.pth',map_location='cpu',weights_only=True)['params_ema']); net.eval()
for n in ('front','side_left','side_right','happy','surprised','frightened','angry'):
    a=np.array(Image.open(n+'.png')).astype(np.float32); y0,y1,x0,x1=40,736,480,860
    a=a[y0:y1,x0:x1]; al=a[...,3:]/255; ph=a[...,:3].copy()
    # grow colours outwards so that edges stay clean
    from scipy import ndimage as nd
    idx=nd.distance_transform_edt(al[...,0]<.95,return_distances=False,return_indices=True); ph=ph[idx[0],idx[1]]
    t=torch.from_numpy(ph/255).permute(2,0,1)[None].float(); out=torch.zeros(1,3,(y1-y0)*4,(x1-x0)*4)
    for y in range(0,y1-y0,174):
        p0,p1=max(0,y-12),min(y1-y0,y+186); r=net(t[:,:,p0:p1]); h=min(174,y1-y0-y); out[:,:,y*4:(y+h)*4]=r[:,:,(y-p0)*4:(y-p0+h)*4]
    o=(out[0].permute(1,2,0).clamp(0,1).numpy()*255).astype(np.uint8)
    A=np.array(Image.fromarray((al[...,0]*255).astype(np.uint8)).resize((o.shape[1],o.shape[0]),Image.BICUBIC))
    Image.fromarray(np.dstack([o,A])).save(f'x4_{n}.png'); print(n,flush=True)
