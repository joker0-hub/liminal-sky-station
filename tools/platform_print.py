"""Original letterpress artwork for the LIMINAL line. Run build_platform_life.py to bake."""
from functools import lru_cache
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
from atelier_mesh import ROOT, np

SIZE = 2048
REGIONS = dict(book=(10,10,976,690), news=(1008,10,710,936),
               poster=(10,728,624,896), fare=(660,730,314,452),
               head=(10,1672,1292,216), tag=(10,1902,787,133),
               letter=(1008,974,708,402), back=(1008,1396,708,232),
               rose=(658,1210,316,130), aqua=(658,1368,316,130),
               gilt=(658,1526,316,130), cup=(1748,10,288,288),
               route=(1748,322,286,454),ledger=(1748,798,286,213),
               open=(1334,1660,684,208), serial=(1340,1898,670,129))
for i in range(12):
    REGIONS['label'+str(i)] = (1748+(i%2)*147,1044+(i//2)*70,133,51)
NAVY, INK, RUBY = '#153244','#382d28','#983424'
PAPER, GOLD, SEA, RED = '#f3dfb7','#edb457','#28665f','#c65132'
BOOK, BOLD, CN, SCRIPT = 'georgia.ttf','georgiab.ttf','STSONG.TTF','STKAITI.TTF'


@lru_cache(None)
def face(name, pt):
    return ImageFont.truetype(str(Path("C:/Windows/Fonts")/name), pt)


def bake():
    atlas = Image.new('RGB',(SIZE,SIZE),NAVY)
    d = ImageDraw.Draw(atlas)
    rng = np.random.default_rng(24)

    def start(key, color):
        nonlocal ox, oy
        ox,oy,w,h=REGIONS[key]
        d.rectangle((ox-6,oy-6,ox+w+6,oy+h+6),color)
    def text(x,y,line,size,col=INK,font=BOOK,anchor='mm'):
        d.text((ox+x,oy+y),line,fill=col,font=face(font,size),anchor=anchor)
    def line(coords,col=INK,w=1):
        d.line([(ox+x,oy+y) for x,y in coords],col,w,joint='curve')
    def box(x,y,w,h,col=None,stroke=None,t=1):
        d.rectangle((ox+x,oy+y,ox+x+w,oy+y+h),fill=col,outline=stroke,width=t)
    def ring(x,y,r,col,stroke=None,t=1):
        d.ellipse((ox+x-r,oy+y-r,ox+x+r,oy+y+r),fill=col,outline=stroke,width=t)
    def poly(pts,col):
        d.polygon([(ox+x,oy+y) for x,y in pts],col)
    def star(x,y,r,c):
        poly([(x+(r if i%2==0 else r*.22)*np.cos(i*np.pi/4),
               y+(r if i%2==0 else r*.22)*np.sin(i*np.pi/4)) for i in range(8)],c)
    def wings(x,y,k,c):
        ring(x,y,16*k,None,c,max(2,int(k*2)))
        star(x,y,k*14,c)
        for s in (-1,1):
            for j in range(3):
                poly([(x+s*k*a,y+k*b) for a,b in [(20,-11+9*j),(67-10*j,-20+10*j),
                     (59-10*j,-11+10*j),(19,-5+9*j)]],c)
    def bridge(x,y,w,h,ink,sky):
        # Arched viaduct and a short rake with clerestory roofs.
        box(x,y,w,h,ink)
        span=w/6
        for j in range(6):
            r=span*.405
            cx=x+span*(j+.5)
            ring(cx,y+r+7,r,sky)
            box(cx-r,y+r+7,2*r,h-r-6,sky)
        for j in range(4):
            left=x+span*(j+.68)
            box(left,y-.345*span,span*.966,span*.325,ink)
            box(left+4,y-.37*span,span*.85,span*.05,ink)
            for k in range(5):
                box(left+span*(.075+.18*k),y-.278*span,span*.119,span*.153,sky)

    ox=oy=0
    start('book','#f8e8c5')
    for i in range(2):
        x=244+i*488
        text(x,45,('THE CLOUD ATLAS','THE EASTERN LINE')[i],14,RUBY,BOLD)
        line([(x-179,66),(x+179,66)],RUBY,2)
        text(x,643,'—   %s   —'%(114+i),16)
    text(244,117,'Chapter VII',29,RUBY,'georgiai.ttf')
    text(244,174,'The Last Viaduct',37,INK,BOLD)
    wings(244,228,.94,RUBY)
    story=("The first time we saw the lake it was as quiet as the sky. Below the last arch a white bird "
           "traced a curve through the mist, and for a moment we could see both its wings reflected in the blue. "
           "From the open window of our carriage came the fragrance of fresh rain and cedar. "
           "I took a sheet of paper from my pocket and began a letter to you. By the time we rounded the bend, "
           "there was only a small gold star where the station had stood. On the far shore the lamps were coming on, "
           "one at a time, just as you had described them. "
           "When the train stopped, I carried my letter to the little blue post box under the clock. "
           "Somewhere far beyond the hills the mail train was already on its way.").split()
    for cx,top,rows in [(244,285,12),(732,368,9)]:
        for j in range(rows):
            words=[]
            while story and d.textlength(' '.join(words+[story[0]]),font=face(BOOK,19)) < 379:
                words.append(story.pop(0))
            if not words: break
            text(cx-188,top+j*28,' '.join(words),19,INK,BOOK,'lm')
    ring(769,182,67,'#ca7647')
    for j in range(6):
        line([(554,191+j*6),(608+j*4,191+j*6),(667,159+j*6),(695,179+j*6),
              (796,134+j*6),(888,178+j*6)],SEA,2)
    bridge(545,237,374,56,NAVY,'#f8e8c5')
    text(732,322,'Fig. 12     •     Moon Lake Crossing',17,RUBY,'georgiai.ttf')
    for i in range(36):
        for x in (488-i,488+i):
            v=int(70*(1-i/36)**2)
            line([(x,0),(x,690)],(248-v,232-v,197-v))

    start('news','#e2cda1')
    text(356,30,'E A S T E R N    E D I T I O N       •       S A T U R D A Y    1 8    J U N E       •       N o .   2 4 8',13,INK,BOLD)
    for y,w in [(52,3),(148,4),(156,1),(239,2),(875,4),(882,1)]:
        line([(17,y),(694,y)],INK,w)
    text(355,91,'The Liminal Post',79,'#211d18','OLDENGL.TTF')
    text(355,195,'云  海  铁  路  全  线  通  车',48,INK,CN)
    box(22,259,434,251,'#9e906c')
    ring(206,355,72,PAPER)
    for j in range(11):
        line([(22,345+j*5),(90,322+j*5),(153,363+j*5),(323,304+j*5),(456,333+j*5)],'#736447',3)
    bridge(24,411,428,97,INK,'#9e906c')
    for j in range(35):
        box(23,261+7*j,431,1,'#baaa89')
    text(237,542,'Over the clouds to Moon Lake',25,INK,BOLD)
    text(580,284,'EAST LINE',32,INK,BOLD)
    text(580,320,'Summer Special',22,INK,'georgiai.ttf')
    news=('The morning express departed from Sky Station under clear skies earlier today. '
          'New services will call at Star Meadow on the way to Moon Lake. '
          'Visitors to the valley can now return by the evening train. '
          'The first tickets were sold shortly after sunrise at the little office beside the eastern clock tower. '
          'A brass band welcomed the new arrival on the lakeside platform. The station master presented the driver '
          'with a small silver compass to mark the opening of the line. The instrument was made in the harbour '
          'by the same craftsmen who tended the lighthouse clocks for more than a century. '
          'On the return journey our correspondent saw the first of the white swifts flying north above the bridge. '
          'For the next three weeks the observation car will be open to all passengers. '
          'Tea is served from seven in the morning. A limited number of bicycles may be carried in the last coach. '
          'The post office has issued a set of three stamps depicting the arches of the new viaduct. '
          'Letters collected before the first departure will reach the old town by noon. '
          'Clear skies are expected over the eastern hills this weekend. The lake ferry will meet each express. '
          'At the foot of the hill a path through the silver birches leads down to the southern pier. '
          'Guides to this walk are available from the booking office.').split()
    for j in range(2):
        top=571
        for k in range((863-top)//15):
            words=[]
            while news and d.textlength(' '.join(words+[news[0]]),font=face(BOOK,13)) < 205:
                words.append(news.pop(0))
            text(24+224*j,top+k*15,' '.join(words),13,INK,BOOK,'lm')
        if j: line([(12+j*224,top-9),(12+j*224,858)],INK)
    # The narrow outside column carries its own timetable-free excursion notice.
    box(480,370,194,204,None,INK,3)
    box(486,376,182,192,None,INK,1)
    wings(577,420,.98,INK)
    text(577,465,'MOON LAKE',23,INK,BOLD)
    text(577,503,'DAY TRIPS',23,INK,BOLD)
    text(577,544,'EASTERN    RAILWAY',13,INK,BOLD)
    text(577,614,'From the pier',23,INK,'georgiai.ttf')
    for k,part in enumerate(('Meet the morning ferry at the','foot of the old stone stairs.',
                            'Beyond the boathouse a path','through silver birches leads',
                            'to the southern shore. Walkers','returning by the last steamer',
                            'will see the new station lamps','reflected in the still water.',
                            'A map of the lake district may','be had at the booking office.')):
        text(480,652+k*19,part,14,INK,BOOK,'lm')
    line([(462,347),(462,859)],INK)
    text(355,903,'TRAVEL      •      LETTERS      •      WEATHER      •      COASTAL NEWS',15,INK,BOLD)
    line([(0,516),(710,516)],'#b7a17d',3)
    line([(0,521),(710,521)],'#f2deb3',3)

    start('poster','#ffdfa1')
    box(18,18,588,860,NAVY)
    for _ in range(57):
        star(int(rng.integers(42,578)),int(rng.integers(50,450)),rng.integers(2,10),PAPER)
    ring(320,311,182,'#ffb04d')
    ring(320,311,196,None,'#ffb04d',3)
    for row,(base,c) in enumerate([(311,'#fbdf9e'),(383,'#dc6a3c'),(427,'#499393')]):
        for x in range(68,586,62):
            r=int(rng.integers(35,71))
            y=int(base+75*np.cos(x*.023+row)+53*np.sin(x*.008))
            y=max(y,base-35)
            ring(x,y,min(r,x-18,604-x),c)
            box(x-47,y,94,575-y,c)
    box(19,486,584,96,'#499393')
    bridge(18,477,588,110,NAVY,'#499393')
    box(18,587,588,210,NAVY)
    text(312,654,'MOON LAKE',74,'#ffcf7d',BOLD)
    text(312,736,'月   湖   急   行',48,PAPER,CN)
    wings(312,806,1.55,GOLD)
    text(312,853,'L I M I N A L     R A I L W A Y',20,PAPER,BOLD)
    box(27,27,570,842,None,GOLD,2)
    start('fare',PAPER)
    box(10,10,294,432,None,SEA,4)
    wings(157,55,1.15,RUBY)
    text(157,116,'东  线  票  价',34,NAVY,CN)
    for j,(stop,fare) in enumerate([('风车岭','03'),('星见原','06'),('月  湖','08')]):
        line([(36,153+68*j),(278,153+68*j)],SEA,2)
        text(100,184+68*j,stop,31,NAVY,CN)
        text(238,184+68*j,fare,32,RUBY,BOLD)
    text(157,399,'SINGLE   •   FARES',20,SEA,BOLD)
    start('head',NAVY)
    text(333,105,'售  票  处',99,'#ffe5a8','simhei.ttf')
    text(947,108,'T I C K E T S',71,'#ffe5a8',BOLD)
    star(634,108,31,GOLD)
    for x in (50,1242):
        line([(x,64),(x,152)],GOLD,4)
    start('route','#f2e3bc')
    box(6,6,274,442,None,SEA,3)
    text(143,33,'天 空 铁 道',26,NAVY,'simhei.ttf')
    text(143,59,'E A S T E R N   L I N E',13,SEA,BOLD)
    ring(211,138,49,'#e29852')
    for j in range(5):
        line([(16,147+j*6),(64,120+j*6),(135,157+j*6),(202,103+j*6),(270,133+j*6)],'#baac8b',2)
    path=[(97,92),(128,141),(98,185),(134,231),(108,271),(145,310),(107,356)]
    line(path,PAPER,12)
    line(path,RUBY,4)
    for j,title in enumerate(['晨雾港','白桦谷','云岬','天空车站','风车岭','星见原','月湖']):
        x,y=path[j]
        ring(x,y,9 if j==3 else 6,PAPER,RUBY,3)
        text(x+(58 if j%2 else -46),y,title,19,RUBY if j==3 else NAVY,'simhei.ttf')
    bridge(15,397,256,32,SEA,'#f2e3bc')
    start('ledger','#ead5a5')
    for i in range(2):
        x=8+143*i
        box(x,24,126,174,None,SEA)
        text(x+63,13,('Booking Register','Liminal Railway')[i],11,INK,BOLD)
        for j in range(11):
            y=40+j*14
            line([(x,y),(x+126,y)],'#758377')
            if j<8-i:
                text(x+15,y-8,str(j+1),9,INK)
                text(x+67,y-8,['Lake','Harbour','Meadow'][j%3],13,NAVY,'FRSCRIPT.TTF')
                text(x+104,y-8,str(8+j),10,RUBY)
        for k in [27,91]:
            line([(x+k,24),(x+k,198)],SEA)
    box(140,0,6,213,'#ad8f68')
    ring(233,160,22,None,RUBY,2)
    text(233,160,'检',22,RUBY,'simhei.ttf')
    for i in range(12):
        start('label'+str(i),'#fce7b7')
        text(66,24,'E  %02d'%(i+1),35,NAVY,BOLD)
    start('open','#873221')
    box(8,8,668,192,None,PAPER,4)
    text(342,98,'购 票   TICKETS',76,PAPER,'simhei.ttf')
    start('serial',NAVY)
    text(335,64,'L I M I N A L    N o .  0 1',40,GOLD,BOLD)
    start('tag','#173d48')
    text(394,65,'E A S T    L I N E    •    0 4 8',44,'#fbdba1',BOLD)
    start('letter','#f6e6c6')
    for k in range(28):
        for y in (8,376):
            x=k*25
            poly([(x,y+17),(x+10,y),(x+23,y),(x+13,y+17)],RED if k%2 else NAVY)
    for i in range(2):
        x=481+i*94
        box(x,39,85,102,None,RUBY,3)
        box(x+5,44,75,92,[SEA,RUBY][i])
        star(x+42,80,26,PAPER)
        text(x+42,118,'15',20,PAPER,BOLD)
    ring(471,111,72,None,INK,4)
    ring(471,111,59,None,INK,2)
    text(471,111,'07 • 35',23)
    for j in range(4):
        line([(483+v,90+16*j+6*np.sin(v/18)) for v in range(183)],INK,2)
    text(273,199,'To my dear friend,',55,NAVY,'FRSCRIPT.TTF')
    text(367,275,'17   Willow Lane,   Moon Lake',47,NAVY,'FRSCRIPT.TTF')
    line([(134,315),(622,315)],INK,2)
    text(145,69,'航 空 邮 件',28,RUBY,SCRIPT)
    text(145,107,'PAR  AVION',22,RUBY,BOLD)
    start('back','#dabc8f')
    poly([(0,0),(354,178),(708,0)],'#efdbb8')
    line([(0,0),(354,178),(708,0)],'#957454',4)
    for key,bg,fg,num in [('rose','#f6a879',RUBY,'06281'),('aqua','#b0d9c8',NAVY,'06282'),('gilt','#ffda7f',RUBY,'06283')]:
        start(key,bg)
        box(5,5,306,120,None,fg,3)
        text(121,25,'L I M I N A L   •   0 4 8',13,fg,BOLD)
        text(120,65,'天空车站 → 月湖',26,INK,CN)
        text(121,103,'07:35     •     No.  '+num,14,fg,BOLD)
        for j in range(9): box(238,6+14*j,2,7,fg)
        text(275,50,'01',35,fg,BOLD)
        text(275,92,'急行',21,fg,CN)

    start('cup','#482111')
    for j in range(2450):
        a=rng.uniform(0,np.pi*2)
        r=rng.uniform(105,144)+6*np.sin(a*4)
        ring(144+r*np.cos(a),144+r*np.sin(a),rng.uniform(.6,4),rng.choice(['#ac5c20','#dd9a54','#6c3010']))
    for i in range(4):
        line([(144+(t*13+30+i*3)*np.cos(t),144+(t*13+30+i*3)*np.sin(t)) for t in np.arange(.5,5.9,.035)],'#8d4319',2)
    atlas.save(ROOT/'assets/textures/platform-print.png',optimize=True)
