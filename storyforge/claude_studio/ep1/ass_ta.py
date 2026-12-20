import os, sys, soundfile as sf
sys.path.insert(0,'/home/claude/tamil'); import script_ta
part=sys.argv[1]; os.environ['PART']=part; os.environ['VO_DIR']='/home/claude/tamil/vo_ta'
from render import load_plan
plan,T=load_plan()
def ts(x): h=int(x//3600); m=int(x%3600//60); s=x%60; return f'{h}:{m:02d}:{s:05.2f}'
out=['[Script Info]','ScriptType: v4.00+','PlayResX: 1280','PlayResY: 720','WrapStyle: 0','',
 '[V4+ Styles]','Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding',
 'Style: T,Mukta Malar,38,&H00FFFFFF,&H00FFFFFF,&H00000000,&H64000000,-1,0,0,0,100,100,0,0,1,3,1,2,90,90,26,1','',
 '[Events]','Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text']
for s in plan:
    if not s['line']: continue
    vd=sf.info(f"/home/claude/tamil/vo_ta/{s['sid']}.wav").duration
    a=s['t0']+s['lead']-0.05; b=s['t0']+s['lead']+vd+0.2
    out.append(f"Dialogue: 0,{ts(a)},{ts(b)},T,,0,0,0,,{script_ta.TA[s['sid']]}")
open(f'/tmp/ta_p{part}.ass','w').write('\n'.join(out)+'\n'); print('ok',T)
