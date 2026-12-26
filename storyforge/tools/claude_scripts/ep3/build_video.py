import json, subprocess, os, sys
from concurrent.futures import ThreadPoolExecutor
P=json.load(open('plan.json'))['pieces']; FPS=30
SRC='/home/claude/ep3/clean1080.mp4'
items=[]
for p in P:
    if p['type']=='copy' and p['a']<=1002 and p['b']>=1124:
        items+= [dict(type='copy',a=p['a'],b=1002),dict(type='card'),dict(type='copy',a=1124,b=p['b'])]
    else: items.append(p)
items=[it for it in items if it['type']!='copy' or it['b']>it['a']]
ENC=['-c:v','libx264','-preset','veryfast','-crf','17','-pix_fmt','yuv420p','-r','30','-an','-video_track_timescale','15360']
def job(k):
    it=items[k]; out=f'pv/{k:03d}.mp4'
    if os.path.exists(out): return
    tmp=out[:-4]+'.tmp.mp4'
    if it['type']=='card':
        cmd=['ffmpeg','-v','error','-y','-i','card/card_ta.mp4']+ENC+[tmp]
    elif it['type']=='copy':
        n=it['b']-it['a']
        cmd=['ffmpeg','-v','error','-y','-ss',f"{it['a']/FPS:.6f}",'-i',SRC,'-frames:v',str(n),'-vf','scale=1920:1080:flags=lanczos']+ENC+[tmp]
    else:
        n0=it['b']-it['a']; f=it['n']/n0
        cmd=['ffmpeg','-v','error','-y','-ss',f"{it['a']/FPS:.6f}",'-i',SRC,'-vf',f"trim=end_frame={n0},setpts=(PTS-STARTPTS)*{f:.6f},fps=30,scale=1920:1080:flags=lanczos",'-frames:v',str(it['n'])]+ENC+[tmp]
    subprocess.run(cmd,check=True); os.rename(tmp,out)
with ThreadPoolExecutor(2) as ex: list(ex.map(job,range(len(items))))
with open('pv/list.txt','w') as f:
    for k in range(len(items)): f.write(f"file '{k:03d}.mp4'\n")
json.dump(items,open('pv/items.json','w'))
print('done',len(items))
