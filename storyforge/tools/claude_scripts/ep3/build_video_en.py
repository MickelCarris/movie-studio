import json, subprocess, os
from concurrent.futures import ThreadPoolExecutor
P=json.load(open('plan_en.json'))['pieces']; FPS=30
SRC='/home/claude/ep3/ov/patched_en.mp4'
TI='/mnt/user-data/outputs/Golden Seed Stories Tamil - intro.mp4'; TO='/mnt/user-data/outputs/Golden Seed Stories Tamil - outro.mp4'
SPEC=[(787,1003,'intro'),(1003,1124,'card'),(8096,8696,'outro')]
items=[]
for p in P:
    if p['type']!='copy': items.append(p); continue
    a,b=p['a'],p['b']
    for s0,s1,kind in SPEC:
        if a<s1 and b>s0:
            if a<s0: items.append(dict(type='copy',a=a,b=s0))
            items.append(dict(type=kind,a=s0,b=s1)); a=s1
    if b>a: items.append(dict(type='copy',a=a,b=b))
ENC=['-c:v','libx264','-preset','veryfast','-crf','17','-pix_fmt','yuv420p','-r','30','-an','-video_track_timescale','15360']
def job(k):
    it=items[k]; out=f'pve/{k:03d}.mp4'
    if os.path.exists(out): return
    tmp=out[:-4]+'.tmp.mp4'
    if it['type']=='intro': cmd=['ffmpeg','-v','error','-y','-i',TI,'-frames:v','216']+ENC+[tmp]
    elif it['type']=='outro': cmd=['ffmpeg','-v','error','-y','-i',TO,'-frames:v','600']+ENC+[tmp]
    elif it['type']=='card': cmd=['ffmpeg','-v','error','-y','-i','card/card_ta.mp4','-vf','trim=start_frame=1,setpts=PTS-STARTPTS','-frames:v','121']+ENC+[tmp]
    elif it['type']=='copy':
        cmd=['ffmpeg','-v','error','-y','-ss',f"{it['a']/FPS:.6f}",'-i',SRC,'-frames:v',str(it['b']-it['a']),'-vf','scale=1920:1080:flags=lanczos']+ENC+[tmp]
    else:
        n0=it['b']-it['a']; f=it['n']/n0
        cmd=['ffmpeg','-v','error','-y','-ss',f"{it['a']/FPS:.6f}",'-i',SRC,'-vf',f"trim=end_frame={n0},setpts=(PTS-STARTPTS)*{f:.6f},fps=30,scale=1920:1080:flags=lanczos",'-frames:v',str(it['n'])]+ENC+[tmp]
    subprocess.run(cmd,check=True); os.rename(tmp,out)
os.makedirs('pve',exist_ok=True)
with ThreadPoolExecutor(2) as ex: list(ex.map(job,range(len(items))))
with open('pve/list.txt','w') as f:
    for k in range(len(items)): f.write(f"file '{k:03d}.mp4'\n")
json.dump(items,open('pve/items.json','w'))
print('done',len(items))
