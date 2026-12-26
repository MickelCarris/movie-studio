import sys, json, numpy as np, soundfile as sf, os
sys.path.insert(0,'/home/claude/tamil'); import gem_tts as G
G.KEY=os.environ['GK']
S=json.load(open('split.json')); L=json.load(open('lines.json')); T=json.load(open('tone.json'))
V={'bala':('Achird','a friendly young Tamil boy with a high childlike voice, excited and a bit scared'),
 'malli':('Leda','a curious, brave 9-year-old Tamil village girl, natural and expressive'),
 'grandma':('Gacrux','an old Tamil grandmother, slow, warm but worried, hiding a secret'),
 'murugan':('Fenrir','a loud, bossy but forgetful Tamil village headman, comic'),
 'kaakai':('Algenib','a dry, sarcastic, gravelly talking crow, deadpan'),
 'tree':('Algieba','an ancient magical tree speaking slowly in a deep, calm, eerie voice, every word clear and easy to understand, not whispering'),
 'young_grandma':('Kore','a brave 9-year-old Tamil girl from long ago'),
 'kandasamy':('Rasalgethi','a raspy, greedy old Tamil village moneylender in his sixties, quick, sly and comic'),
 'wife':('Pulcherrima','a fiery, sharp-tongued Tamil village wife in her thirties, loud and fast when angry'),
 'girl':('Achernar','a soft, gentle, slightly eerie and mysterious 9-year-old Tamil girl, warm and friendly')}
model=sys.argv[1]; who=sys.argv[2].split(',')
for sp in who:
    idx=[l['i'] for l in L if l['sp']==sp]
    lines=S[sp]['paras']; assert len(lines)==len(idx),(sp,len(lines),len(idx))
    notes=[T['lines'][i]['note'] for i in idx]
    voice,style=V[sp]
    st=style
    if len(lines)>1:
        st+=f'. There are {len(lines)} separate lines; leave a long silent pause of two seconds between each line. Delivery for each line, in order (do not read these notes aloud): '+'; '.join(f'line {k+1}: {n}' for k,n in enumerate(notes))
    else: st+=f'. Delivery: {notes[0]} (do not read this note aloud)'
    G.V['_b']=(voice,st)
    a,sr=G.tts_old('_b','\n\n'.join(lines),model=model)
    sf.write(f'v2/_{sp}.wav',a,sr); print(sp,'ok',round(len(a)/sr,1),'s',flush=True)
