import os; os.environ['PART']='2'
from render import load_plan
from mixlib import Mixer, X, M
plan,T=load_plan(); m=Mixer(plan,T,os.environ.get('VO_DIR','vo2')); m.voices(); S=m.S
m.amb('p01','p09',X.birds,0.7); m.amb('p01','p09',lambda d:X.wind(d,0.08),0.6); m.amb('p01','p09',X.chimes,0.25)
m.amb('p10','p19',X.birds,0.25)
m.amb('p20','p28',X.crickets,0.8); m.amb('p20','p28',lambda d:X.wind(d,0.08),0.6)
m.at('p01',0,X.rustle(3.4),1.0); m.at('p01',0,X.chimes(3.4),0.6)
m.at('p05',0,X.whoosh(1.8),0.35); m.at('p05',1.8,X.click(),0.5); m.at('p05',1.85,X.sparkle(1.0),0.6)
dd=S['p08']['d']; m.at('p08',0,X.flap(dd*0.55,6),0.9); m.at('p08',dd*0.55,X.thud(),0.5)
m.at('p10',0.6,X.click(),0.7); m.at('p10',0.7,X.scrape(0.3),0.3)
m.at('p11',0,X.shimmer(3.6),0.3)
m.at('p13',0.4,X.jingle(),0.8); m.at('p13',1.6,X.jingle(),0.6)
m.at('p15',0.1,X.creak(1.2),0.8); m.at('p15',1.4,X.step(0.6),0.6); m.at('p15',1.6,X.thud(),0.35); m.at('p15',2.3,X.step(0.6),0.6); m.at('p15',2.5,X.thud(),0.35)
dd=S['p20']['d']
for k in range(int(dd*0.9/0.42)): m.at('p20',k*0.42,X.step(0.5),0.6)
for k in range(0,int(dd*0.9/0.42),2): m.at('p20',k*0.42,X.jingle(),0.4)
m.at('p22',0,X.sparkle(3.0),0.7); m.at('p22',0,X.shimmer(3.4),0.6)
m.at('p23',0,X.rumble(4.0),0.8)
m.at('p26',0,X.hum(S['p26']['d'],42),0.7)
m.at('p28',0.6,X.creak(1.6),1.0); m.at('p28',0.8,X.rumble(3.0),0.9)
for k in range(3): m.at('p28',2.8+k*0.85,X.thud(),0.7); m.at('p28',3.05+k*0.85,X.thud(),0.45)
# score
m.cue('p01','p01',[(M.drone,0.9),(M.glass,0.8)])
m.cue('p05','p07',[(lambda d:M.cluster(d,130.8),0.5),(M.glass,0.5)])
m.cue('p10','p14',[(M.musicbox,0.9),(lambda d:M.drone(d,32.7),0.6)])
m.cue('p15','p19',[(M.drone,0.9),(lambda d:M.cluster(d,123.5),0.6),(lambda d:M.pulse(d,58),0.6)])
m.cue('p20','p25',[(M.drone,0.9),(M.glass,0.6),(lambda d:M.pulse(d,72),0.7)])
m.riserto('p23',1.4,2.5,0.6); m.hitat('p23',1.4,0.8)
m.riserto('p26',S['p26']['lead']+0.2,2.2,0.6)
m.cue('p26','p28',[(M.drone,1.0),(lambda d:M.cluster(d,110),0.7)])
m.hitat('p27',0,0.6); m.hitat('p28',0.9,1.0)
m.write(os.environ.get('MIX_OUT','/tmp/ep1_part2_mix.wav')); print('ok',T)
