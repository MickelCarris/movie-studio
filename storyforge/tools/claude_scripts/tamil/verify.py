import sys, time, difflib
sys.path.insert(0,'/home/claude/tamil'); import script_ta, gem_tts as G
bad=[]
for sid,txt in script_ta.TA.items():
    for k in range(3):
        try: tr=G.transcribe(f'vo_ta/{sid}.wav'); break
        except Exception as e: time.sleep(10); tr='ERR'
    r=difflib.SequenceMatcher(None,txt.replace(' ',''),tr.replace(' ','')).ratio()
    print(sid,round(r,2),'|',tr[:70],flush=True)
    if r<0.6: bad.append(sid)
    time.sleep(1)
print('BAD',bad)
