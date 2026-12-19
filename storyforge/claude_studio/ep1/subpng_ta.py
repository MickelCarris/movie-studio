import os, sys, soundfile as sf
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0,'/home/claude/tamil'); import script_ta
part=sys.argv[1]; os.environ['PART']=part; os.environ['VO_DIR']='/home/claude/tamil/vo_ta'
from render import load_plan
plan,T=load_plan()
F=ImageFont.truetype('/home/claude/tamil/fonts/MuktaMalar-Bold.ttf',36,layout_engine=ImageFont.Layout.RAQM)
os.makedirs(f'/tmp/subta{part}',exist_ok=True); items=[]
def wrap(txt,maxw=1100):
    words=txt.split(); lines=['']
    for w in words:
        t=(lines[-1]+' '+w).strip()
        if F.getlength(t)>maxw and lines[-1]: lines.append(w)
        else: lines[-1]=t
    return lines
for s in plan:
    if not s['line']: continue
    vd=sf.info(f"/home/claude/tamil/vo_ta/{s['sid']}.wav").duration
    a=s['t0']+s['lead']-0.05; b=s['t0']+s['lead']+vd+0.2
    L=wrap(script_ta.TA[s['sid']]); im=Image.new('RGBA',(1280,150),(0,0,0,0)); d=ImageDraw.Draw(im)
    y0=150-18-len(L)*50
    for i,l in enumerate(L):
        w=F.getlength(l); d.text(((1280-w)/2,y0+i*50),l,font=F,fill=(255,255,255,255),stroke_width=4,stroke_fill=(0,0,0,235))
    p=f"/tmp/subta{part}/{s['sid']}.png"; im.save(p); items.append((p,a,b))
# ffmpeg filter script
inputs=' '.join(f'-i {p}' for p,_,_ in items)
chain=[]; prev='[0:v]'
for k,(p,a,b) in enumerate(items):
    out=f'[v{k}]'; chain.append(f"{prev}[{k+2}:v]overlay=0:570:enable='between(t,{a:.2f},{b:.2f})'{out}"); prev=out
open(f'/tmp/subta{part}/inputs.txt','w').write(inputs); open(f'/tmp/subta{part}/filter.txt','w').write(';'.join(chain)); open(f'/tmp/subta{part}/last.txt','w').write(prev)
print(len(items))
