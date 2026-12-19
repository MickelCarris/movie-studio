from PIL import Image, ImageDraw, ImageFont
BG=(14,26,31); GOLD=(232,181,69); CREAM=(243,235,216); GREY=(185,199,194)
def F(p,s,var=None):
    f=ImageFont.truetype(p,s,layout_engine=ImageFont.Layout.RAQM)
    if var:
        try: f.set_variation_by_name(var)
        except Exception: pass
    return f
AR='fonts/Arima.ttf'; MB='fonts/MuktaMalar-Bold.ttf'; MR='fonts/MuktaMalar-Regular.ttf'
def put(d,xy,txt,f,col,anchor='ls'): d.text(xy,txt,font=f,fill=col,anchor=anchor)
# banner
b=Image.open('/mnt/user-data/uploads/0f672c48-image.png').convert('RGB'); d=ImageDraw.Draw(b)
d.rectangle((985,540,2060,900),fill=BG)
put(d,(1006,682),'தங்க விதை',F(AR,128,b'Bold'),GOLD)
put(d,(1010,792),'கதைகள்',F(MB,66),CREAM)
put(d,(1008,870),'மர்மம் · மைண்ட் ட்விஸ்ட் · திரில்லர் · அனிமேஷன் கதைகள்',F(MR,40),GREY)
b.save('/mnt/user-data/outputs/Golden Seed Stories Tamil - channel banner.png')
# logo
l=Image.open('/mnt/user-data/uploads/f1946f68-image.png').convert('RGB'); d=ImageDraw.Draw(l)
d.rectangle((100,548,700,690),fill=BG)
put(d,(400,618),'தங்க விதை',F(AR,80,b'Bold'),GOLD,'ms')
put(d,(400,668),'கதைகள்',F(MB,40),CREAM,'ms')
l.save('/mnt/user-data/outputs/Golden Seed Stories Tamil - channel logo.png')
b.resize((1280,720)).save('/tmp/bn.jpg'); l.save('/tmp/lg.png')
