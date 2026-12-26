import sys, math, numpy as np, cairocffi as cairo
sys.path.insert(0,'/home/claude/ep1'); import art
from PIL import Image, ImageDraw, ImageFont, ImageFilter
S=1024
s=cairo.ImageSurface(cairo.FORMAT_ARGB32,S,S); c=cairo.Context(s)
g=cairo.RadialGradient(S/2,S*0.42,40,S/2,S/2,S*0.72); g.add_color_stop_rgb(0,0.10,0.09,0.20); g.add_color_stop_rgb(1,0.02,0.02,0.06); c.set_source(g); c.paint()
art.glow(c,S/2,S*0.40,330,(1,0.75,0.3),0.35)
art.tree2(c,S/2,S*0.62,330,1.2,glowa=0.9)
art.seed(c,S/2,S*0.585,13,1.0,sym=1)
for r,w,a in ((S*0.465,10,0.95),(S*0.44,2.5,0.7)):
    gr=cairo.LinearGradient(0,0,S,S); gr.add_color_stop_rgba(0,1,0.9,0.55,a); gr.add_color_stop_rgba(0.5,0.85,0.6,0.18,a); gr.add_color_stop_rgba(1,1,0.85,0.45,a)
    c.set_source(gr); c.set_line_width(w); c.arc(S/2,S/2,r,0,2*math.pi); c.stroke()
im=Image.frombuffer('RGBA',(S,S),bytes(s.get_data()),'raw','BGRA',0,1).convert('RGBA')
def gold_text(txt,size,cy,font='fonts/Arima.ttf',var=b'Bold'):
    f=ImageFont.truetype(font,size,layout_engine=ImageFont.Layout.RAQM)
    try: f.set_variation_by_name(var)
    except Exception: pass
    bb=f.getbbox(txt); w,h=bb[2]-bb[0],bb[3]-bb[1]
    L=Image.new('RGBA',(w+60,h+60),(0,0,0,0)); d=ImageDraw.Draw(L); d.text((30-bb[0],30-bb[1]),txt,font=f,fill=(255,255,255,255),stroke_width=0)
    mask=L.split()[3]
    grad=Image.new('RGBA',L.size); gd=ImageDraw.Draw(grad)
    for y in range(L.size[1]):
        t=y/L.size[1]; col=(int(255),int(235-70*t),int(150-110*t),255); gd.line([(0,y),(L.size[0],y)],fill=col)
    out=Image.new('RGBA',L.size,(0,0,0,0)); out.paste(grad,(0,0),mask)
    sh=Image.new('RGBA',L.size,(0,0,0,0)); sh.paste((20,10,0,230),(0,0),mask.filter(ImageFilter.MaxFilter(7)))
    glow=Image.new('RGBA',L.size,(0,0,0,0)); glow.paste((255,190,60,150),(0,0),mask.filter(ImageFilter.GaussianBlur(10)))
    comp=Image.alpha_composite(Image.alpha_composite(glow,sh),out)
    im.alpha_composite(comp,(int(S/2-comp.size[0]/2),int(cy-comp.size[1]/2)))
gold_text('தங்க விதை',96,S*0.765)
gold_text('கதைகள்',66,S*0.875,font='fonts/MuktaMalar-Bold.ttf')
# circle crop (YouTube shows a circle)
m=Image.new('L',(S,S),0); ImageDraw.Draw(m).ellipse((S*0.03,S*0.03,S*0.97,S*0.97),fill=255)
bg=Image.new('RGBA',(S,S),(4,4,12,255)); bg.paste(im,(0,0),m)
bg.convert('RGB').save('/mnt/user-data/outputs/Golden Seed Stories Tamil - channel logo.png')
bg.convert('RGB').resize((400,400)).save('/tmp/logo_small.png')
