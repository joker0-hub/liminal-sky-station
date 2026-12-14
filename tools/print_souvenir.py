"""Typeset both sides of the East Line ticket, the UI subset, and two paper sounds.
The engraved bridge, train, security pattern and postmark share a single coordinate grid.
"""
from pathlib import Path
from functools import lru_cache
import math
import wave
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter, distance_transform_edt
from fontTools import subset

ROOT=Path(__file__).resolve().parents[1]
FONTS=Path("C:/Windows/Fonts")
PRINTS=ROOT/"assets/textures"
HAND="FZSTK.TTF"
HEI="Noto Sans SC Bold (TrueType).otf"
BOOK="georgia.ttf"
TITLE="georgiab.ttf"
NUM="courbd.ttf"
INK="#193c3b"
VIRIDIAN="#23504d"
PALE="#e7cc93"
GOLD="#be8844"
DARK_GOLD="#93602f"
PAPER="#f8eccf"
STAMP="#b34431"
COPPER="#99402b"
W,H=1920,816
PERF=1496

@lru_cache(None)
def font(face,pt):
    return ImageFont.truetype(str(FONTS/face),pt)


class Ticket:
    def __init__(self,back=False):
        self.im=Image.new("RGB",(W,H),PAPER)
        self.d=d=ImageDraw.Draw(self.im)
        d.rectangle((PERF,0,W,H),VIRIDIAN)
        # Fine guilloche in two inks. Keep the reading area pale.
        for j in range(-24,86) if not back else ():
            points=[]
            for x in range(0,PERF+1,4):
                y=j*13+12*math.cos(.016*x+.17*j)+7*math.sin(.043*x-.35*j)
                points.append((x,y))
            d.line(points,fill="#eadcba",width=1)
        for j in range(132):
            d.line([(PERF+x,7*j-46+9*math.cos(.065*x+.21*j)+5*math.sin(.09*x-.33*j))
                    for x in range(0,W-PERF,3)],"#32615b",1)
        # Corners of a hand-set two-colour railway border.
        for off,c,t in [(25,GOLD,5),(35,INK,2)]:
            d.rounded_rectangle((off,off,PERF-off,H-off),27,None,c,width=t)
            d.rounded_rectangle((PERF+off,off,W-off,H-off),26,None,PALE if t==5 else GOLD,width=t)
        for x in (60,PERF-60):
            for y in (60,H-60):
                self.star(x,y,14,GOLD)
        for y in range(48,H-42,21):
            d.rectangle((PERF-2,y,PERF+2,y+11),"#ad854e")

    def label(self,x,y,s,pt,color=INK,face=BOOK,anchor='mm'):
        self.d.text((x,y),s,font=font(face,pt),fill=color,anchor=anchor)

    def line(self,x0,y0,x1,y1,col=GOLD,w=2):
        self.d.line((x0,y0,x1,y1),col,w)

    def ring(self,x,y,r,ink,w=2,fill=None):
        self.d.ellipse((x-r,y-r,x+r,y+r),fill=fill,outline=ink,width=w)

    def star(self,x,y,r,col):
        xy=[]
        for i in range(16):
            a=math.pi*i/8
            rr=r*(.22 if i%2 else (.56 if i%4 else 1.))
            xy.append((x+rr*math.cos(a),y+rr*math.sin(a)))
        self.d.polygon(xy,col)

    def arms(self,x,y,s=1.,color=GOLD):
        self.ring(x,y,22*s,color,3)
        self.star(x,y,18*s,color)
        for sign in [-1,1]:
            for i in range(3):
                self.d.polygon([(x+sign*s*a,y+s*b) for a,b in
                    [(28,-14+i*12),(100-16*i,-27+i*14),(89-16*i,-16+i*14),(27,-5+i*12)]],color)

    def stamp(self,x,y,r):
        for s,w in [(r,5),(r-9,2),(r-28,3)]:
            self.ring(x,y,s,STAMP,w)
        for k in range(36):
            a=k*math.tau/36
            self.line(x+(r-22)*math.cos(a),y+(r-22)*math.sin(a),
                      x+(r-14)*math.cos(a),y+(r-14)*math.sin(a),STAMP,2)
        self.label(x,y-39,'检  票',28,STAMP,HEI)
        self.line(x-55,y-18,x+55,y-18,STAMP,3)
        self.line(x-55,y+22,x+55,y+22,STAMP,3)
        self.label(x,y,"L • 048",32,STAMP,TITLE)
        self.star(x,y+44,14,STAMP)

    def panorama(self):
        """Print the miniature on five transparent plates with edge bleed.
        Atlas rows share a registration origin at (28,456) on the full sheet.
        Keep the stamp on the paper plane. The train runs along a fixed rail.
        """
        atlas = Image.new('RGBA',(1440,5*304))
        base=self.im
        rng=np.random.default_rng(702)

        def plate():
            self.im=Image.new("RGBA",(W,H))
            self.d=ImageDraw.Draw(self.im)
            return self.d

        def finish(i):
            atlas.paste(self.im.crop((28,456,1468,760)), (0,i*304))

        def gradient(points,inks):
            rows=np.arange(456,760)
            rgb=np.array([list(bytes.fromhex(col[1:])) for col in inks])
            colors=np.array([np.interp(rows,points,c) for c in rgb.T]).T
            for j,col in zip(rows,colors):
                self.line(28,int(j),1467,int(j),tuple(col.astype(int)))

        # A bank of cumulus built from silhouettes and fine contour lines.
        def clouds(x,y,width,h,ink,lip,etched=True):
            profile=[]
            bumps=[(rng.uniform(0,1),rng.uniform(.038,.117),rng.uniform(.38,1.)) for _ in range(24)]
            for dx in range(0,width+1,2):
                t=dx/width
                top=max(v*max(0,1-((t-mid)/r)**2)**.54 for mid,r,v in bumps)
                a=y-h*(.43+.57*math.sin(math.pi*t))*top
                profile.append((x+dx,int(a)))
            self.d.polygon(profile+[(x+width,y+46),(x,y+46)],ink)
            self.d.line(profile,lip,3,joint='curve')
            if etched:
                for k in [6,11]:
                    self.d.line([(a,b+k) for a,b in profile],lip,1)
                for _ in range(16):
                    xx=int(rng.integers(x,x+width-35))
                    yy=y-int(h*rng.uniform(.02,.26))
                    self.line(xx,yy,xx+int(rng.integers(18,71)),yy,lip,1)

        d=plate()
        gradient([456,502,581,684,759],['#b6c9bf','#f0d69c','#ffedc9','#e6a76d','#47696c'])
        # Crescent compass rays disappear behind the sun and cloud tops.
        for k in range(45):
            a=math.pi+k*math.pi/44
            l=200 if k%3 else 294
            self.line(1025,585,1025+math.cos(a)*l,585+math.sin(a)*l,'#f7e6b6',2)
        for r in [83,93,99]:
            self.ring(1025,585,r,'#fff6ce',2)
        self.ring(1025,585,75,"#fff3ce",2,"#ffefb1")
        for i in range(10):
            y=566+7*i
            self.line(953,y,1097,y,'#f5cf86',2)
        for j in range(34):
            x,y=int(rng.integers(80,1410)),int(rng.integers(469,584))
            self.star(x,y,int(rng.integers(2,7)),PAPER)
        for x,y,r in [(172,507,11),(565,497,10),(824,519,8),(1183,505,10),(1318,552,6)]:
            self.star(x,y,r,'#fffbe2')
        for x,y,w in [(611,511,14),(656,526,18),(687,509,10)]:
            for s in [-1,1]:
                d.line([(x,y),(x+s*w*.43,y-w*.39),(x+s*w,y-w*.43)],VIRIDIAN,2)
        finish(0)

        d=plate()
        # Distant mountains dissolve behind overlapping cream and jade clouds.
        for j,c in enumerate(['#cbab87','#ab9b85','#71958d']):
            path=[]
            for x in range(24,1470,2):
                y=563+30*j+24*math.cos(x*.011+j)+9*math.sin(x*.027+j)+4*math.cos(x*.064)
                path.append((x,y))
            d.polygon(path+[(1470,762),(24,762)],c)
            d.line(path,'#f6d7a1',3)
        for x,y,width,h in [(10,578,323,73),(307,609,434,54),(725,585,221,41),(1076,578,433,72)]:
            clouds(x,y,width,h,'#f9e4b5','#fff7dc',False)
        clouds(12,637,1470,88,'#bdc7b0','#fef3c9')
        clouds(12,685,1470,81,'#779d94','#ead8a5')
        clouds(12,733,1470,78,'#416f70','#abc3ad')
        finish(1)

        # Pier openings remain transparent right through to the distant bank.
        d=plate()
        deck=645
        for i in range(-1,16):
            x=62+i*98
            self.line(x,deck+3,x,762,INK,16)
            self.line(x-4,deck+9,x-4,761,'#42736a',3)
            self.line(x+6,deck+6,x+6,761,'#dca859',2)
            d.arc((x+2,deck+2,x+96,deck+112),180,360,INK,12)
            d.arc((x+7,deck+8,x+91,deck+108),180,360,'#ebc06f',3)
            d.rectangle((x-12,691,x+12,698),INK)
            self.line(x-11,697,x+11,697,PALE,2)
            self.ring(x+49,deck+8,5,INK,2,'#f2d484')
        self.line(20,deck-8,1472,deck-8,INK,17)
        self.line(20,deck-12,1472,deck-12,'#dea557',3)
        self.line(20,deck-6,1472,deck-6,'#669d91',3)
        for xx in range(30,1466,22):
            self.line(xx,609,xx,629,INK,2)
            self.ring(xx,609,3,DARK_GOLD,1,PALE)
        self.line(26,611,1470,611,INK,2)
        # Leaded glass, clerestory, spandrels, brass clock and a projecting canopy.
        for l,r in [(122,312),(529,664)]:
            d.rectangle((l,572,r,626),'#a3b8a3')
            for xx in range(l+9,r-8,18):
                d.rounded_rectangle((xx-6,578,xx+6,625),5,'#f3d794',INK,2)
                self.line(xx,589,xx,626,VIRIDIAN)
            self.line(l-7,570,r+7,570,INK,9)
            self.line(l-5,568,r+5,568,PALE,2)
        for x in [122,208,294,533,603,664]:
            self.line(x,568,x,628,INK,6)
            self.line(x+2,568,x+2,626,GOLD,1)
        d.pieslice((322,491,518,687),180,360,'#a6c7c6')
        for rr in [99,91,69]:
            d.arc((420-rr,589-rr,420+rr,589+rr),180,360,INK,5)
            d.arc((423-rr,592-rr,417+rr,586+rr),180,360,'#ecbd70',2)
            for s in [-1,1]:
                self.line(420+s*rr,587,420+s*rr,630,INK,6)
        for i in range(17):
            a=i*math.pi/16
            self.line(420,589,420+96*math.cos(a),589-96*math.sin(a),VIRIDIAN,3)
        self.line(313,589,527,589,INK,6)
        for x in range(328,518,19):
            self.line(x,589,x,629,INK,3)
        for x in [312,528]:
            self.line(x,526,x,627,INK,7)
            self.line(x-4,545,x-4,627,GOLD,2)
            self.star(x,527,12,GOLD)
        self.ring(420,549,34,INK,4,'#e8ac62')
        self.ring(420,549,28,INK,3,PAPER)
        for i in range(12):
            a=i*math.pi/6
            self.line(420+math.sin(a)*21,549+math.cos(a)*21,
                      420+math.sin(a)*25,549+math.cos(a)*25,INK,2)
        self.line(420,549,405,541,INK,4)
        self.line(420,549,433,533,INK,4)
        self.ring(420,549,4,COPPER,2,COPPER)
        for x in [91,693,1421]:
            self.line(x,626,x,550,INK,4)
            d.polygon([(x-10,556),(x,547),(x+10,556),(x+6,571),(x-6,571)],INK)
            d.rectangle((x-5,557,x+5,565),PAPER)
        finish(2)

        d=plate()
        for j in range(3):
            x=718+166*j
            d.rounded_rectangle((x,570,x+163,621),10,INK)
            d.rectangle((x+12,565,x+152,576),INK)
            self.line(x+14,568,x+151,568,GOLD,3)
            d.rectangle((x+3,577,x+160,605),'#32605b')
            self.line(x+1,606,x+160,606,PALE,4)
            self.line(x+3,614,x+158,614,GOLD,2)
            for k in range(8):
                a=x+8+k*18
                d.rounded_rectangle((a,581,a+14,600),3,'#ffe3a8',INK,2)
                self.line(a+3,584,a+11,584,PAPER,3)
                self.line(a+1,590,a+13,590,DARK_GOLD,1)
            for dx in [20,42,121,142]:
                self.ring(x+dx,622,7,INK,2,INK)
                self.ring(x+dx,622,4,GOLD,1)
            self.star(x+80,611,7,PALE)
        finish(3)

        d=plate()
        # Front bank, with open areas where the bridge casts a long shadow.
        for x,y,width,h in [(0,747,412,42),(352,768,664,58),(935,752,578,43)]:
            clouds(x,y,width,h,'#7daba1','#cfdfcc')
        finish(4)
        # A full, usable still at zero parallax, also the lowest mip fallback.
        for i in range(5):
            ink=atlas.crop((32,18+i*304,1408,288+i*304))
            base.paste(ink,(60,474),ink)
        atlas.save(PRINTS/'ticket-landscape.png',optimize=True)
        self.im=base
        self.d=ImageDraw.Draw(base)
        self.line(60,473,1436,473,DARK_GOLD,4)
        self.line(60,744,1436,744,INK,4)
        self.line(60,474,60,743,GOLD,3)
        self.line(1436,474,1436,743,GOLD,3)
        # Fixed overprint above the moving clouds, kept separate from the foil.
        plate()
        self.stamp(1316,584,88)
        base.paste(self.im,(0,0),self.im)
        self.im.crop((1216,484,1416,684)).save(PRINTS/'ticket-seal.png',optimize=True)
        self.im=base
        self.d=ImageDraw.Draw(base)

    def front(self):
        self.panorama()
        self.arms(183,107,1.02,INK)
        self.label(327,103,"天 空 铁 道",52,INK,HEI,"lm")
        self.label(662,107,"L I M I N A L    R A I L W A Y",30,INK,TITLE,"lm")
        self.label(1400,106,"No. 06281",42,COPPER,NUM,"rm")
        for y,w in [(159,5),(169,1),(396,2)]:
            self.line(82,y,1413,y,INK,w)
        self.label(381,258,"天空车站",109,INK,HEI)
        self.label(380,350,"S K Y   S T A T I O N",34,INK,TITLE)
        self.label(1118,258,"月  湖",109,INK,HEI)
        self.label(1118,350,"M O O N   L A K E",34,INK,TITLE)
        self.label(749,239,"048",53,COPPER,TITLE)
        self.line(629,291,860,291,INK,5)
        self.d.polygon([(854,283),(878,291),(854,299)],INK)
        self.ring(626,291,6,INK,2,INK)
        self.label(750,337,"急  行",29,DARK_GOLD,HEI)
        for x,label in [(243,"07:35  出发"),(718,"01  站台"),(1193,"单程  ·  一人")]:
            self.label(x,441,label,40,INK,HEI)
        for x in [480,957]:
            self.star(x,444,12,GOLD)
        self.label(748,763,"E A S T   L I N E      •      O N E   W A Y      •      S K Y   S T A T I O N",20,INK,TITLE)
        self.arms(1707,107,1.04,PALE)
        self.label(1707,188,"乘 车 券",59,PAPER,HEI)
        self.label(1707,253,"S I N G L E",30,PALE,TITLE)
        self.line(1569,308,1847,308,GOLD,2)
        self.label(1707,366,"车  厢    /    席  位",29,PALE,HEI)
        self.label(1707,453,"02 • 8A",63,PAPER,TITLE)
        self.line(1569,530,1847,530,GOLD,2)
        self.label(1707,593,"东 段 售 票 处",34,PAPER,HEI)
        self.label(1707,660,"E  0 6 2 8 1",32,PALE,NUM)
        for i in range(5):
            self.star(1607+i*50,728,14 if i==2 else 8,GOLD)

    def note(self,x,y,s,pt=57,color=INK,spacing=.995):
        """Register each impression with its reveal time, independently of the paper."""
        rng=np.random.default_rng(73+y)
        for i,c in enumerate(s):
            size=pt+int(rng.integers(-2,3))
            rise=2.4*math.sin(i*.7+y*.033)+rng.uniform(-1.6,1.6)
            # Bearings can overhang the advance. Record the actual ink pixels
            # so the previous letter never exposes part of its neighbour.
            glyph=Image.new('L',(112,112))
            ImageDraw.Draw(glyph).text((16,56),c,font=font(HAND,size),fill=255,anchor='lm')
            coverage=np.asarray(glyph)
            left,top=int(x)-16,int(y+rise)-56
            area=self.ink[top:top+112,left:left+112]
            mask=coverage>0
            area[mask,0]=coverage[mask]
            area[mask,1]=self.tick
            area[mask,2]={COPPER:255,INK:0,VIRIDIAN:128}[color]
            self.tick+=2 if c in '，。' else 1
            x+=pt*spacing*(.67 if c in '，。' else rng.uniform(.956,1.03))
        self.tick+=1
        return x

    def save_ink(self):
        # R = coverage, G = start time, B = ink colour. Pad the data channels
        # to keep the timing constant at thin edges under bilinear filtering.
        blank=self.ink[:,:,0]==0
        iy,ix=distance_transform_edt(blank,return_distances=False,return_indices=True)
        self.ink[:,:,1]=np.rint(self.ink[:,:,1]*(252./(self.tick-2)))
        self.ink[:,:,1:]=self.ink[iy,ix,1:]
        Image.fromarray(self.ink).save(PRINTS/'ticket-ink.png',optimize=True)

    def postmark(self):
        # A gummed postage stamp. Tiny bridge arches below a crescent sky.
        d=self.d
        x,y=1192,77
        d.rectangle((x-12,y-12,x+222,y+184),"#fef8e5",'#ceb88a',2)
        for j in range(15):
            for yy in (y-12,y+184):
                self.ring(x-6+j*16,yy,4,"#cfbc93",1,PAPER)
        for j in range(12):
            for xx in (x-12,x+222):
                self.ring(xx,y+16*j,4,'#cfbc93',1,PAPER)
        d.rectangle((x,y,x+210,y+172),VIRIDIAN)
        self.ring(x+100,y+67,37,PALE,2,PALE)
        self.ring(x+113,y+53,36,VIRIDIAN,1,VIRIDIAN)
        for dx,dy,r in [(28,43,9),(62,24,7),(124,53,6),(165,79,11),(156,43,6)]:
            self.star(x+dx,y+dy,r,PALE)
        self.label(x+175,y+19,'01',25,PAPER,TITLE)
        self.line(x+6,y+101,x+204,y+101,PALE,4)
        for i in range(4):
            d.arc((x+7+i*49,y+104,x+55+i*49,y+157),180,360,PALE,5)
        self.label(x+105,y+150,'L I M I N A L',20,PAPER,TITLE)
        # Muted oxblood cancelling ink.
        red='#ab5741'
        for i in range(4):
            d.line([(842+t,163+12*i+6*math.sin(.058*t)) for t in range(223)],red,2)
        for r,w in [(102,4),(94,2),(63,2)]:
            self.ring(1142,187,r,red,w)
        for a in np.arange(30)*math.pi/15:
            self.line(1142+87*math.cos(a),187+87*math.sin(a),
                      1142+91*math.cos(a),187+91*math.sin(a),red,3)
        self.star(1142,107,10,red)
        self.star(1142,266,10,red)
        self.label(1142,158,'天空车站',22,red,HEI)
        self.line(1090,176,1194,176,red,2)
        self.label(1142,193,'07:35',29,red,TITLE)
        self.line(1090,211,1194,211,red,2)
        self.label(1142,229,'E A S T',15,red,TITLE)

    def reverse(self):
        self.ink=np.zeros((H,W,3),np.uint8)
        self.tick=0
        d=self.d
        # Cotton stationery, light writing guides and a faint watermark.
        for x in [93,100]:
            self.line(x,70,x,648,'#dcad8a',1)
        for y in [143,224,295,371,445,526,604]:
            self.line(101,y,(825 if y<300 else 1412),y,'#dbccaa',1)
        for off in [0,9,18,27,36,45]:
            d.line([(887+i,589-.12*i+off+10*math.sin(.021*i)+5*math.cos(.048*i))
                    for i in range(538)],'#e3cea3',1)
        self.star(1110,542,14,'#d5b77b')
        self.star(1238,522,10,'#d5b77b')
        self.star(1282,494,6,'#d5b77b')
        self.note(143,105,"致旅人",70,COPPER,1.015)
        self.arms(445,111,.48,GOLD)
        self.postmark()
        for y,s in [
            (191,'在云海与星辰之间，'),
            (260,'有一座不属于任何时刻的车站。'),
            (339,'你可以在这里等一班列车，看一场缓慢沉落的夕阳，'),
            (410,'也可以什么都不做。'),
            (492,'我创造了这片天空，希望偶然抵达这里的你，'),
            (566,'能暂时忘记时间的流逝。')]:
            end=self.note(163,y,s,58,INK,.986)
            assert end<1450, (s,end)
        self.line(969,613,1057,613,DARK_GOLD,2)
        self.note(1072,611,"天空车站",58,VIRIDIAN)
        self.save_ink()
        d.rounded_rectangle((1324,581,1386,643),5,'#a64632')
        d.rounded_rectangle((1328,585,1382,639),4,None,PAPER,1)
        self.label(1355,610,'云',45,PAPER,HAND)
        self.line(102,665,1400,665,GOLD,2)
        self.label(119,714,"《天空车站》  ·  云上铁道漫游",34,INK,HEI,'lm')
        self.star(752,713,16,GOLD)
        self.label(1388,714,"BLENDER    ×    GODOT  4.7",32,INK,TITLE,'rm')

        # On the stub the four railway stops become a constellation.
        self.arms(1707,104,.92,PALE)
        self.label(1707,198,"东线沿途",52,PAPER,HAND)
        self.line(1571,254,1842,254,GOLD,2)
        rng=np.random.default_rng(163)
        for j in range(42):
            x,y=int(rng.integers(1555,1858)),int(rng.integers(277,636))
            self.star(x,y,int(rng.integers(1,7)),'#87a98f')
        path=[(1596,329),(1628,417),(1588,507),(1610,596)]
        d.line(path,PALE,3)
        for j,(stop,(x,y)) in enumerate(zip(['天空车站','风车岭','星见原','月湖'],path)):
            self.ring(x,y,11,PALE,2,VIRIDIAN)
            self.star(x,y,19 if j in (0,3) else 12,PALE)
            self.label(x+38,y,stop,48,PAPER,HAND,'lm')
        self.line(1570,652,1846,652,GOLD,2)
        self.label(1707,708,"No.  048",41,PALE,TITLE)

    def die(self):
        """Register the embossing height at print resolution. Text, ridges and
        gilt are raised, leaving the main paper surface and ink seal untouched."""
        pix=np.asarray(self.im).astype(np.float32)
        r,g,b=pix.transpose(2,0,1)
        y,x=np.ogrid[:H,:W]
        metal=np.zeros((H,W),np.uint8)
        dark=(g<135)&(x<PERF)
        metal[dark]=72
        metal[dark&(y<161)]=167
        metal[dark&(x<308)&(y<161)]=243
        metal[(x>PERF)&(g>120)]=146
        metal[(x>PERF)&(g>120)&((y<145)|(y>695))]=249
        metal[(r>170)&(b<135)&(g>95)]=255
        metal[(x<PERF)&(y>468)&(y<749)]=0
        metal[:,PERF-12:PERF+12]=0
        Image.fromarray(metal).save(PRINTS/'ticket-die.png',optimize=True)

    def save(self,path):
        # Pigment on fine cotton stock. Perforated corners and punched stub.
        arr=np.asarray(self.im).astype(np.float32)
        rng=np.random.default_rng(482)
        y,x=np.ogrid[:H,:W]
        edge=np.minimum(np.minimum(x,W-1-x),np.minimum(y,H-1-y))
        pattern=rng.normal(0,1,(H,W))
        paper=pattern*2.8+gaussian_filter(pattern,5)*15-17*np.exp(-edge/16.)
        rgb=np.uint8(np.clip(arr+paper[:,:,None],0,255))
        mask=Image.new('L',(W,H))
        cut=ImageDraw.Draw(mask)
        cut.rounded_rectangle((0,0,W-1,H-1),32,255)
        for yy in (0,H):
            cut.ellipse((PERF-29,yy-29,PERF+29,yy+29),fill=0)
        for xx in (0,W):
            for yy in range(72,H-42,28):
                cut.ellipse((xx-6,yy-6,xx+6,yy+6),fill=0)
        for yy in range(61,H-50,21):
            cut.ellipse((PERF-4,yy-4,PERF+4,yy+4),fill=0)
        proof=Image.fromarray(rgb)
        proof.putalpha(mask)
        proof.save(path,format='WEBP',quality=94,method=6,exact=True)


def interface_font():
    data=subset.load_font(str(FONTS/HEI),subset.Options())
    sel=subset.Subsetter()
    sel.populate(text='显示全文移动鼠标倾斜观赏来信读信来自天空的信封 · 购票点击车票查看项目简述翻回正面收起窗口轻触按关闭返回阅读领取售处发出空格键取再次东线单人 ·  /  FESC0123456789')
    sel.subset(data)
    data.save(ROOT/'assets/fonts/booking.otf')


def sounds():
    rng=np.random.default_rng(48)
    for i,name in enumerate(['ticket-press','ticket-turn']):
        t=np.arange(int(24000*(.76 if not i else .46)))/24000.
        n=rng.standard_normal(len(t))
        grain=gaussian_filter(n,1.4)-gaussian_filter(n,6.)
        mix=.082*grain*np.exp(-((t-(.52 if i==0 else .195))/.108)**2)
        if not i:
            for start,amp in [(0,.12),(.073,.058),(.17,.061),(.278,.15)]:
                dt=np.maximum(0,t-start)
                env=(t>=start)*np.exp(-dt/.026)
                mix+=amp*env*(.75*np.sin(dt*1460)+.24*np.sin(dt*4309)+grain*1.7)
            mix+=.035*np.exp(-np.maximum(0,t-.29)*9.)*np.sin(t*5377)*(t>.29)
        with wave.open(str(ROOT/'assets/audio'/(name+'.wav')),'wb') as f:
            f.setparams((1,2,24000,0,'NONE',''))
            f.writeframes((np.clip(mix,-1,1)*32767).astype('<i2').tobytes())


if __name__=='__main__':
    for face in ('front','reverse'):
        art=Ticket(face=='reverse')
        getattr(art,face)()
        if face=="front":
            art.die()
        art.save(PRINTS/('ticket-'+face+'.webp'))
    interface_font()
    sounds()
