import sys, math, numpy as np, cairocffi as cairo
sys.path.insert(0,'/home/claude/ep1'); sys.path.insert(0,'/home/claude/tamil')
import art
import importlib
from ta_cards import text_layer, paste, AR, MK
W,H=2560,1440
s=cairo.ImageSurface(cairo.FORMAT_ARGB32,W,H); c=cairo.Context(s)
g=cairo.LinearGradient(0,0,0,H); g.add_color_stop_rgb(0,0.03,0.03,0.09); g.add_color_stop_rgb(0.5,0.08,0.06,0.16); g.add_color_stop_rgb(1,0.02,0.02,0.05); c.set_source(g); c.paint()
R=np.random.default_rng(4)
for i in range(260): art.glow(c,R.uniform(0,W),R.uniform(0,H),R.uniform(4,12),(1,0.82,0.4),R.uniform(0.2,0.7))
art.glow(c,W/2,H/2,900,(1,0.7,0.3),0.18)
# trees left & right of the safe area
art.glow(c,330,820,380,(1,0.75,0.3),0.35); art.tree2(c,330,1060,500,1.0,glowa=0.8); art.seed(c,330,1037,15,1.0)
art.glow(c,2230,820,380,(1,0.75,0.3),0.35); art.tree2(c,2230,1060,500,2.3,glowa=0.8)
# moon + eye hint
art.glow(c,1280,330,200,(0.8,0.85,1),0.25)
for x0 in (0,):
    pass
s.flush(); a=np.ndarray((H,W,4),np.uint8,s.get_data())
c.set_source_rgba(0,0,0,0.0)
paste(a,text_layer('தங்க விதை கதைகள்',AR,118),W/2,650,1.0)
paste(a,text_layer('மர்மம் • திரில்லர் • மாயாஜாலம்',MK,58,gold=False,col=(240,220,180)),W/2,790,1.0)
paste(a,text_layer('ஒவ்வொரு வாரமும் ஒரு புது கதை',MK,46,gold=False,col=(200,190,175)),W/2,870,1.0)
s.mark_dirty()
# gold divider
c.set_source_rgba(0.85,0.65,0.25,0.8); c.set_line_width(3); c.move_to(W/2-420,740); c.line_to(W/2+420,740); c.stroke()
s.write_to_png('/mnt/user-data/outputs/Golden Seed Stories Tamil - channel banner.png')
from PIL import Image
im=Image.open('/mnt/user-data/outputs/Golden Seed Stories Tamil - channel banner.png').convert('RGB'); im.save('/mnt/user-data/outputs/Golden Seed Stories Tamil - channel banner.png')
im.resize((1280,720)).save('/tmp/banner_small.jpg')
