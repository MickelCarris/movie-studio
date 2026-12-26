import subprocess, numpy as np, json
P=subprocess.Popen(['ffmpeg','-v','error','-i','ov/patched.mp4','-vf','crop=1280:320:0:400','-f','rawvideo','-pix_fmt','bgr24','-'],stdout=subprocess.PIPE)
tops=[]; bc=np.array([31,14,15])
while True:
    b=P.stdout.read(1280*320*3)
    if len(b)<1280*320*3: break
    F=np.frombuffer(b,np.uint8).reshape(320,1280,3).astype(int)
    inner=(np.abs(F[:,48:1232:8]-bc).sum(2)<30).mean(1)
    side=(np.abs(F[:,4:34:3]-bc).sum(2)<30).mean(1)
    sidedif=np.abs(F[:,20]-F[:,60]).sum(1)  # contrast across box left edge
    ok=(inner>0.6)&((side<0.5)|(sidedif>25))
    idx=np.where(ok[:-2]&ok[1:-1]&ok[2:])[0]
    top=int(idx[0]) if len(idx) else None
    tops.append(None if top is None else top+400)
json.dump(tops,open('boxtops.json','w'))
v=[t for t in tops if t]; import collections; print(len(v), collections.Counter(v).most_common(12))
