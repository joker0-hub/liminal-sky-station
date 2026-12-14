"""Raster typesetting for cab.glb. The English and Chinese lettering is baked offline.
Uses Windows' installed book faces. The finished atlas ships with the model.
"""
from pathlib import Path
import math
from PIL import Image, ImageFont, ImageDraw
from atelier_mesh import ROOT, np

SIZE = 2048
EMERALD, IVORY, NIGHT, RED = '#153c40', '#ffedbf', '#172b34', '#af3523'
GOLD, SEA = '#dbab67', '#467578'
BOOK, HEAD, CJK, FIG = 'georgia.ttf', 'georgiab.ttf', 'simsun.ttc', 'arialnb.ttf'
FONTS = Path('C:/Windows/Fonts')
REGIONS = {'speed': (0,0,512,512), 'air': (512,0,512,512),
           'amps': (1024,0,512,512), 'watch': (1536,0,512,512),
           'chart': (12,530,974,572), 'orders': (1024,530,720,980),
           'ticket': (1784,530,240,596), 'plate': (12,1130,976,160),
           'switches': (12,1320,972,80), 'left': (12,1440,328,110),
           'right': (380,1440,328,110), 'crest': (12,1590,976,212),
           'badge': (1024,1540,720,224)}


def typeset():
    art = Image.new("RGB",(SIZE,SIZE),NIGHT)
    d = ImageDraw.Draw(art)
    def text(x,y,string,pt,ink=NIGHT,font=HEAD,anchor='mm'):
        face = ImageFont.truetype(str(FONTS/font),pt)
        d.text((x,y),string,font=face,fill=ink,anchor=anchor)
    def ring(x,y,r,color,width=1,fill=None):
        d.ellipse((x-r,y-r,x+r,y+r),outline=color,width=width,fill=fill)
    def wings(x,y,k,ink):
        for sign in (-1,1):
            for i in range(3):
                d.polygon([(x+sign*k*a,y+k*b) for a,b in [
                    (15-2*i,-11+9*i),(66-i*13,-18+10*i),(55-i*13,-10+10*i),(15-2*i,-6+9*i)]],ink)
        ring(x,y,13*k,ink,int(2*k))
        d.polygon([(x,y-10*k),(x+4*k,y),(x,y+10*k),(x-4*k,y)],ink)

    for j,kind in enumerate(['speed','air','amps','watch']):
        cx,cy = j*512+256,256
        paper,ink,accent = (EMERALD, IVORY, '#ffad5a') if j==2 else (IVORY,NIGHT,RED)
        d.rectangle((cx-256,0,cx+255,511),paper)
        for r,width in [(248,3),(236,2),(232,1),(185,2)]:
            ring(cx,cy,r,ink,width)
        def pos(angle,r):
            return (cx+math.sin(angle)*r,cy-math.cos(angle)*r)
        if j==3:
            for i in range(60):
                a=i*math.pi/30
                d.line([pos(a,189 if i%5==0 else 208),pos(a,228)],ink,8 if i%5==0 else 3)
                if i%5==0: text(*pos(a,148),str(i//5 or 12),49,ink)
            wings(cx,183,1.2,RED)
            text(cx,325,"LIMINAL",24,ink)
            text(cx,353,"CHRONOMETER",13,ink,BOOK)
            continue
        n=[60,40,40][j]
        for i in range(n+1):
            a=-2.28+i*4.56/n
            major = i%5==0
            warning = i>=[50,35,35][j]
            d.line([pos(a,188 if major else 205),pos(a,227)],accent if warning else ink,7 if major else 3)
            if major and (j!=0 or i%10==0):
                val = [i,i//5,i*10][j]
                text(*pos(a,152),str(val),40 if j==0 else 36,accent if warning else ink,FIG)
        d.arc((cx-199,cy-199,cx+199,cy+199),44,136,ink,2)
        wings(cx,182,1.18,accent)
        text(cx,218,"L I M I N A L",15,ink)
        text(cx,308,['km/h','bar','AMP'][j],32,ink)
        if j==0:
            d.rounded_rectangle((cx-84,331,cx+84,368),4,fill=NIGHT)
            for i,num in enumerate('002486'):
                text(cx-69+i*27.5,348,num,28,'#f19358' if i==5 else IVORY,FIG)
                if i: d.line((cx-83+i*27.5,333,cx-83+i*27.5,366),'#796648',2)
        else:
            text(cx,352,['','BRAKE','TRACTION'][j],19,ink)
        text(cx,391,'No.  048',14,ink,BOOK)
        for sign in [-1,1]:
            d.line([pos(sign*1.85,235),pos(sign*2.26,235)],accent,4)

    # Driver's running orders, inked in two colours, with a round inspector's stamp.
    d.rectangle((1016,522,1752,1518),'#f5dfac')
    d.rectangle((1051,557,1717,1483),outline=SEA,width=4)
    d.rectangle((1060,566,1708,1474),outline=SEA,width=1)
    text(1384,641,'天 空 铁 道   行 车 时 刻 表',45,NIGHT,CJK)
    text(1384,700,'L I M I N A L     •     E A S T B O U N D',22,SEA)
    d.rectangle((1082,751,1685,823),EMERALD)
    for x,word in zip([1186,1371,1496,1624],['站   名','到 着','出 发','番 线']):
        text(x,785,word,31,IVORY,CJK)
    rows=[('晨雾港','—','06:20','2'),('白桦谷','06:41','06:43','1'),('云  岬','07:03','07:06','2'),
          ('天空车站','07:28','07:35','1'),('风车岭','07:53','07:54','3'),('星见原','08:16','08:20','1'),('月  湖','08:47','—','2')]
    for i,row in enumerate(rows):
        y=823+i*69
        if i==3: d.rectangle((1083,y,1684,y+69),'#f0c284')
        for j,word in enumerate(row):
            text([1186,1371,1496,1624][j],y+33,word,36,RED if i==3 else NIGHT,CJK if j==0 else FIG)
        d.line((1082,y+69,1685,y+69),SEA,2)
    for x in [1082,1303,1434,1560,1685]: d.line((x,814,x,1306),SEA,2)
    text(1254,1362,'EXPRESS   /   No. 048',25,EMERALD)
    text(1254,1413,'晨雾港   —   月湖',31,EMERALD,CJK)
    for r in (93,82): ring(1564,1366,r,RED,4)
    text(1564,1332,'乘 务',30,RED,CJK)
    text(1564,1374,'12 . 08',32,RED)
    text(1564,1414,'检',27,RED,CJK)
    # Fold-out route strip with topographic contours and branch line.
    d.rectangle((4,522,994,1110),'#e8d5a7')
    for j in range(2):
        for i in range(10):
            curve=[]
            for t in np.linspace(0,math.tau,120):
                x=252+473*j+(70+15*i)*math.sin(t)*(1+.16*math.sin(t*5))
                y=828+(27+12*i)*math.cos(t)*(1+.3*math.sin(t*4))
                curve.append((x,y))
            d.line(curve,'#c3b998',3)
    d.rectangle((33,551,965,1081),outline=SEA,width=4)
    text(303,615,'东 线   /   天 空 铁 道',41,EMERALD,CJK)
    text(293,664,'L I M I N A L    R A I L W A Y',19,EMERALD)
    points=[(98,925),(214,846),(345,846),(489,764),(621,826),(737,765),(874,765)]
    d.line([(621,826),(685,891),(895,891)],SEA,8)
    d.line(points,IVORY,23)
    d.line(points,RED,10)
    for i,((x,y),row) in enumerate(zip(points,rows)):
        ring(x,y,19 if i==3 else 13,RED,6,IVORY)
        text(x,y+(48 if i%2==0 else -53),row[0],31,NIGHT,CJK)
    text(496,1026,'MORNING    EXPRESS      •      148   km      •      EAST   LINE',21,EMERALD)
    wings(808,632,1.75,RED)
    d.rectangle((1776,522,2032,1134),'#d67f4d')
    d.rectangle((1795,547,2013,1109),outline=NIGHT,width=4)
    wings(1904,632,1.2,NIGHT)
    text(1904,704,'天空车站',36,NIGHT,CJK)
    text(1904,775,'048',68,NIGHT)
    text(1904,849,'急 行',40,NIGHT,CJK)
    for i in range(9): d.line((1798+24*i,943,1808+24*i,943),NIGHT,3)
    text(1904,1019,'006281',31,NIGHT)
    for key in ('plate','switches','left','right','crest','badge'):
        x,y,w,h=REGIONS[key]
        d.rectangle((x-6,y-6,x+w+6,y+h+6),EMERALD if key in ['crest','plate'] else NIGHT)
        if key!='switches': d.rounded_rectangle((x+9,y+9,x+w-9,y+h-9),15,outline=GOLD,width=4)
    text(500,1209,'L I M I N A L    •    0 4 8',64,IVORY)
    for j,title in enumerate(['BELL','LIGHTS','WIPER','FAN','RADIO','HEAT']):
        text(93+162*j,1360,title,34,IVORY)
    text(176,1494,'B R A K E',42,IVORY)
    text(544,1494,'P O W E R',40,IVORY)
    wings(201,1696,2.06,GOLD)
    text(642,1660,'天   空   铁   道',72,IVORY,CJK)
    text(641,1742,'L I M I N A L    R A I L W A Y',32,GOLD)
    text(1384,1611,'乘 务 室',66,IVORY,CJK)
    text(1384,1701,'C R E W    •    0 4 8',40,GOLD)
    art.save(ROOT/'assets/textures/cab-print.png',optimize=True)


if __name__=='__main__':
    typeset()
