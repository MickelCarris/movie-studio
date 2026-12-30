import sys,time,gc,os; sys.path.insert(0,'/home/claude/malli/TripoSG')
import torch,numpy as np
from PIL import Image
torch.set_num_threads(2); torch.set_grad_enabled(False)
name,seed,steps,gs=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),float(sys.argv[4]); W='/home/claude/malli/w/'
import diffusers.models.normalization as _n
if not hasattr(_n,'LayerNorm'): _n.LayerNorm=torch.nn.LayerNorm
bf=torch.bfloat16; L=f'/home/claude/malli/lat_{name}_{seed}.pt'
from triposg.schedulers import RectifiedFlowScheduler
if not os.path.exists(L):
    from transformers import BitImageProcessor,Dinov2Model
    fe=BitImageProcessor.from_pretrained(W+'feature_extractor_dinov2'); enc=Dinov2Model.from_pretrained(W+'image_encoder_dinov2',torch_dtype=torch.float32).eval()
    px=fe(Image.open(f'/home/claude/malli/in_{name}.png'),return_tensors='pt').pixel_values
    e=enc(px).last_hidden_state; del enc; gc.collect(); print('enc',e.shape,flush=True)
    from triposg.models.transformers import TripoSGDiTModel
    import json; from safetensors import safe_open
    cfg={k:v for k,v in json.load(open(W+'transformer/config.json')).items() if k[0]!='_'}
    with torch.device('meta'): m=TripoSGDiTModel(**cfg)
    sd={}
    with safe_open(W+'transformer/diffusion_pytorch_model.safetensors','pt') as f:
        for k in f.keys(): sd[k]=f.get_tensor(k).to(bf)
    print(m.load_state_dict(sd,assign=True,strict=False),flush=True); del sd; gc.collect(); m.eval()
    bad=[n for n,b in list(m.named_buffers())+list(m.named_parameters()) if b.is_meta]; print('meta',bad)
    sch=RectifiedFlowScheduler.from_pretrained(W+'scheduler'); sch.set_timesteps(steps)
    x=torch.randn(1,2048,64,generator=torch.Generator().manual_seed(seed))
    e=e.to(bf); z=torch.zeros_like(e)
    for i,t in enumerate(sch.timesteps):
        t0=time.time()
        c=m(x.to(bf),t.expand(1),encoder_hidden_states=e,return_dict=False)[0].float()
        u=m(x.to(bf),t.expand(1),encoder_hidden_states=z,return_dict=False)[0].float()
        x=sch.step(u+gs*(c-u),t,x,return_dict=False)[0]
        if i%5==0: print(i,round(time.time()-t0,1),flush=True)
    torch.save(x,L); del m; gc.collect()
x=torch.load(L)
from triposg.models.autoencoders import TripoSGVAEModel
vae=TripoSGVAEModel.from_pretrained(W+'vae',torch_dtype=bf).eval()
kv=vae.post_quant(x.to(bf))
for b in vae.decoder.blocks[:-1]: kv=b(kv)
def q(p):
    out=[]
    for i in range(0,len(p),30000):
        s=vae.embedder(torch.from_numpy(p[i:i+30000]).float()[None]).to(bf)
        h=vae.decoder.blocks[-1](vae.decoder.proj_query(s),encoder_hidden_states=kv)
        out.append(-vae.decoder.proj_out(vae.decoder.norm_out(h))[0,:,0].float().numpy())
    return np.concatenate(out)
from scipy import ndimage as nd
from skimage.measure import marching_cubes
B=1.005; n=128; t0=time.time()
def pts(ix,n): return (ix/n*2*B-B).astype(np.float32)
g=np.stack(np.meshgrid(*[np.arange(n+1)]*3,indexing='ij'),-1).reshape(-1,3); v=q(pts(g,n)).reshape([n+1]*3); print('coarse',v.min(),v.max(),round(time.time()-t0,1),flush=True)
top=int(sys.argv[5]) if len(sys.argv)>5 else 512
while n<top:
    n*=2; v=nd.zoom(v,(n+1)/(n//2+1),order=1,grid_mode=False)
    s=v>0; near=nd.binary_dilation(nd.binary_dilation(s)^nd.binary_erosion(s),iterations=1)|(v>-6)&(v<4)
    ix=np.argwhere(near); v[near]=q(pts(ix,n)); print(n,len(ix),round(time.time()-t0,1),flush=True)
V,F,_,_=marching_cubes(v,0); V=V/n*2*B-B
import trimesh
me=trimesh.Trimesh(V.astype(np.float32),F); c=me.split(only_watertight=False) if False else None
me.export(f'/home/claude/malli/{name}_{seed}.ply'); print('mesh',me.vertices.shape,me.bounds,flush=True)
