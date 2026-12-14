"""v048 station additions. Run with Python, NumPy, Pillow and the local atelier tools.
Metres, Y up, Z toward the tracks. Keep each composition local to its support.
"""
from atelier_mesh import (Kit, Mesh, X, Y, Z, np, unit, cubic, plane, BRASS, BRONZE,
                          GILT, number)
from build_ironwork import compass
from build_cab import slab, trim, torus
from platform_print import REGIONS, SIZE, bake

DECK = 10.513
WALNUT = ('67301f',.011,.46)
HONEY = ('b66835',.011,.39)
OAK = ('914724',.011,.43)
ROSE = ('66241e',.011,.4)
JADE = ('164544',.31,.34)
NIGHT = ('162d43',.38,.36)
PETROL = ('214962',.37,.4)
CREAM = ('fff4d6',.02,.22)
PAPER = ('f5deb1',.03,.81)
EDGE = ('b28e5d',.03,.72)
CARMINE = ('a62428',.08,.35)
LAMP = ('ffe5a7',0.,.045)
PATINA = ('347477',.42,.52)
TAU = 2*np.pi


def point(x,y,z):
    return np.array([x,y,z],float)


def box(m,p,w,h,d,c,bevel=0):
    m.beam(p-Z*d/2,p+Z*d/2,w,h,c,X,bevel)


def axes(yaw):
    return X*np.cos(yaw)-Z*np.sin(yaw), -X*np.sin(yaw)-Z*np.cos(yaw)


class Prints:
    """One indexed, UV-mapped surface per group. Local coordinates run from top left."""
    def __init__(self):
        self.vertices=[]
        self.faces=[]

    def vertex(self,key,p,n,u,v):
        x,y,w,h=REGIONS[key]
        self.vertices.append([*p,*n,(x+u*w)/SIZE,(y+v*h)/SIZE])

    def grid(self,key,points):
        pts=np.array(points)
        rows,cols,_=pts.shape
        normals=unit(np.cross(np.gradient(pts,axis=0),np.gradient(pts,axis=1)))
        for j,row in enumerate(pts):
            for i,p in enumerate(row):
                a=len(self.vertices)
                self.vertex(key,p,normals[j,i],i/(cols-1),j/(rows-1))
                if i and j:
                    self.faces.extend([(a-cols-1,a-1,a),(a-cols-1,a,a-cols)])

    def rect(self,key,p,u,v):
        self.grid(key,[[p+i*u+j*v for i in [-.5,.5]] for j in [.5,-.5]])

    def disc(self,key,p,r):
        a=len(self.vertices)
        self.vertex(key,p,Y,.5,.5)
        for j in range(48):
            u,v=np.cos(TAU*j/48),np.sin(TAU*j/48)
            self.vertex(key,p+r*(u*X-v*Z),Y,.5+.5*u,.5-.5*v)
            self.faces.append((a,a+1+j,a+1+(j+1)%48))

    def save(self,kit,name,origin,yaw=0):
        data=np.array(self.vertices)
        attrs={k:kit.accessor(v) for k,v in [('POSITION',data[:,:3]),('NORMAL',data[:,3:6]),
                                             ('TEXCOORD_0',data[:,6:])]}
        idx=kit.accessor(np.array(self.faces).ravel(),True)
        mesh=len(kit.doc['meshes'])
        kit.doc['meshes'].append(dict(name=name,primitives=[dict(attributes=attrs,indices=idx)]))
        kit.place(mesh,origin,yaw)
        return mesh


def mail(m,art,key,p,yaw,w=.111):
    u,v=axes(yaw)
    h=w*REGIONS[key][3]/REGIONS[key][2]
    t=.0026 if key in ['letter','back'] else .00115
    m.beam(p,p+Y*t,w,h,PAPER if t>.002 else EDGE,u,.001)
    art.rect(key,p+Y*(t+.00035),u*w,v*h)
    if key=='back':
        m.turned(p,Y,[(.0028,.013),(.0053,.012),(.006,.010)],CARMINE,16)
        compass(m,p+.006*Y,Y,.008)


def book(kit):
    m,art=Mesh(),Prints()
    origin=point(30.10,DECK+.416,-2.692)
    # Cloth boards, blind-tooled edges, gathered signatures and a loose silk marker.
    for s in [-1,1]:
        p=s*.107*X
        slab(m,p,X,-Z,.213,.302,.006,.004,JADE)
        trim(m,p+.0061*Y,X,-Z,.206,.295,.006,.0015,BRASS)
    m.rod(-.149*Z+.006*Y,.149*Z+.006*Y,.008,JADE,12)
    def height(x):
        r=abs(x)/.204
        return .016+.035*(1-np.exp(-9*r))-.026*r+.005*np.sin(r*np.pi)
    for s in [-1,1]:
        for j in range(6):
            def strip(t,offset):
                x=s*(.202+.0004*j)*t
                y=.006+((height(x)-.006)*(j+offset)/6)
                return point(x,y,0.)
            rings=[]
            for t in np.linspace(.003,1.,26):
                a,b=strip(t,0),strip(t,.97)
                e=Z*(.1425+.00028*j)
                rings.append([a-e,a+e,b+e,b-e][::int(-s)])
            m.loft(rings,PAPER if j%2 else ('e7c99b',.03,.76))
    art.grid('book',[[point(x,height(x)+.0006,z) for x in np.linspace(-.204,.204,65)]
                      for z in [-.144,.144]])
    ribbon=np.array([point(.001,.018,.054),point(.001,.018,.144),point(.002,.017,.154),
                     point(.004,.012,.158),point(.01,.001,.164),point(.024,.001,.19),
                     point(.034,-.002,.216),point(.033,-.016,.224),point(.029,-.061,.229)])
    m.sweep(ribbon,X,.0011,.014,CARMINE)
    m.beam(ribbon[-1],ribbon[-1]-.005*Y,.016,.002,BRASS,X)
    kit.place(kit.template('Binding',m),origin,-.16)
    art.save(kit,'Pages',origin,-.16)
    m,art=Mesh(),Prints()
    # Loose correspondence beside the reader, a corner of the second envelope visible.
    p=point(30.526,DECK+.4137,-2.706)
    mail(m,art,'back',-.015*X-.043*Z,-.09,.213)
    mail(m,art,'letter',.023*Z+.0064*Y,.19,.217)
    mail(m,art,'rose',.069*X+.081*Z+.0098*Y,-.32)
    mail(m,art,'aqua',.016*X+.092*Z+.0115*Y,.05)
    kit.place(kit.template('Post',m),p)
    art.save(kit,'Letters',p)


def newspaper(kit):
    # Pinned fold. The two free edges ripple independently in platform_paper.gdshader.
    sheet=Prints()
    for j in range(3):
        grid=[]
        for t in np.linspace(0,1,33):
            row=[]
            for u in np.linspace(0,1,23):
                x=(u-.5)*.312
                z=(t-.5)*.407
                y=.014*abs(2*t-1)**3+.006*max(1.-4*t,0.)+.0045*np.exp(-((t-.54)/.054)**2)
                y+=.0016*np.sin(13*u+9*t)+.0022*j+.0018
                row.append(point(x+.005*j*t,y,z+.002*j*(u-.3)))
            grid.append(row)
        sheet.grid('news',grid)
    idx=sheet.save(kit,'News',point(29.535,DECK+.4065,-2.692),.072)
    # Second copy on the exposed end of the other bench, closer to the train's wake.
    kit.place(idx,point(7.357,DECK+.4065,-2.684),-.11)


def table(kit):
    m,art=Mesh(),Prints()
    p=point(28.605,DECK,-2.168)
    # Continuous bell-shaped casting. A broad foot on the stone, a socket for
    # the turned oak column and a bolted flange directly under the tabletop.
    cast=('2e414e',.32,.49)
    patina=('956f48',.46,.46)
    oak=('794327',.011,.43)
    m.turned(Y*0,Y,[(0,.218),(.005,.235),(.016,.238),(.024,.236),(.031,.226),
                     (.033,.208),(.04,.205),(.047,.191),(.054,.165),(.062,.133),
                     (.074,.102),(.088,.086),(.113,.072),(.131,.067),(.141,.07),
                     (.148,.078),(.158,.078),(.164,.069),(.17,.063)],cast,56)
    m.turned(Y*0,Y,[(.17,.063),(.174,.058),(.183,.059),(.192,.064),(.20,.061),
                     (.208,.053),(.226,.046),(.249,.043),(.424,.038),(.49,.041),
                     (.518,.047),(.536,.056),(.542,.061),(.554,.061),(.56,.052)],oak,40)
    m.turned(Y*0,Y,[(.56,.052),(.565,.066),(.573,.067),(.581,.058),(.594,.056),
                     (.611,.068),(.62,.085),(.63,.112),(.638,.147),(.642,.163),
                     (.651,.166),(.659,.163)],cast,48)
    for h,r,t in [(.032,.212,.003),(.153,.078,.0028),(.17,.062,.003),(.56,.054,.003),(.643,.163,.0024)]:
        torus(m,h*Y,Y,r,t,patina,48,7)
    for a in np.arange(6)*TAU/6:
        u=X*np.cos(a)+Z*np.sin(a)
        m.pin(.039*Y+.197*u,Y,.008,patina,6)
        m.rod(.631*Y+.136*u,.657*Y+.136*u,.007,patina,6)
    m.turned(0*Y,Y,[(.659,.232),(.663,.262),(.672,.28),(.687,.284),(.695,.294),
                    (.697,.325),(.7,.335),(.706,.341),(.719,.341),(.727,.338),
                    (.732,.331)],oak,80)
    for h,r in [(.715,.341),(.732,.307)]:
        torus(m,h*Y,Y,r,.0017,patina,80,6)
    # A porcelain demitasse, its foot seated inside the shallow well of the saucer.
    c=point(.092,.732,.064)
    m.turned(c,Y,[(0,.046),(.003,.048),(.005,.065),(.012,.083),(.015,.085),
                  (.017,.084),(.016,.078),(.009,.055),(.007,.044)],CREAM,48)
    torus(m,c+.0166*Y,Y,.081,.0014,BRASS)
    torus(m,c+.010*Y,Y,.058,.0016,JADE)
    m.turned(c,Y,[(.007,.030),(.011,.031),(.015,.03),(.021,.039),(.034,.046),
                  (.055,.051),(.077,.053),(.085,.054),(.086,.052),(.084,.05),(.059,.048)],CREAM,48)
    m.turned(c,Y,[(.059,.0519),(.073,.0529)],JADE,48,caps=False)
    for h,r in [(.012,.031),(.058,.052),(.074,.053),(.085,.053)]:
        torus(m,c+h*Y,Y,r,.0014,GILT,48,6)
    for j in range(12):
        n=X*np.cos(j*TAU/12)+Z*np.sin(j*TAU/12)
        compass(m,c+.066*Y+n*.0527,n,.005)
    u=unit(X+.19*Z)
    handle=cubic(c+.05*u+.071*Y,c+.101*u+.092*Y,c+.091*u+.032*Y,c+.045*u+.032*Y,18)
    m.sweep(handle,np.cross(Y,u),.010,.012,CREAM,True,10)
    m.sweep(handle[2:-2]+np.cross(Y,u)*.0059,np.cross(Y,u),.0014,.0014,BRASS,True)
    art.disc('cup',c+Y*.078,.0508)
    # Small brass teaspoon resting across the saucer lip.
    q=c+.066*Z-.026*X+.015*Y
    m.turned(q,Y,[(-.002,.006),(-.0004,.011),(.001,.01)],BRASS,20)
    m.beam(q+.005*X,q+.105*X+.006*Y,.005,.002,GILT,Z,.0008)
    m.rod(q+.104*X+.005*Y,q+.104*X+.008*Y,.005,BRASS,12)
    mail(m,art,'back',point(-.091,.732,-.097),.19,.232)
    mail(m,art,'gilt',point(-.13,.735,-.018),-.42)
    mail(m,art,'rose',point(-.134,.7333,.057),.24)
    kit.place(kit.template('Cafe',m),p)
    art.save(kit,'Porcelain',p)
    return p+c+Y*.078


def umbrella(kit):
    m=Mesh()
    # A cane hook resting against the right edge of the 32.12 m guide pillar.
    foot=point(32.581,DECK+.004,-3.493)
    n=unit(point(-.298,.924,-.383))
    u=unit(np.cross(n,unit(.8*Z-.32*X)))
    v=np.cross(n,u)
    m.turned(0*Y,n,[(0,.007),(.016,.009),(.122,.012),(.784,.011)],BRONZE,14)
    m.rod(.754*n,.975*n,.016,HONEY,16)
    for h,r in [(.015,.01),(.115,.015),(.142,.02),(.785,.019),(.959,.0175)]:
        m.rod(n*h,n*(h+.009),r,GILT,16)
    curve=[.97*n+.062*(n*np.sin(a)+u*(1-np.cos(a))) for a in np.linspace(0,np.pi,23)]
    curve.append(.93*n+.124*u)
    m.sweep(curve,v,.032,.032,HONEY,True,14)
    m.turned(.124*u,n,[(.916,.009),(.921,.014),(.93,.017),(.934,.017)],BRASS,14)
    # Eight pleats, each with an underfold, scalloped hem, tip and a stitched edge.
    fabric=[('831d33',.031,.68),('a52734',.031,.66),('56172b',.031,.72)]
    profiles=[(.126,.012),(.195,.031),(.331,.047),(.536,.067),(.606,.058),
              (.633,.059),(.726,.079),(.774,.081)]
    rings=[]
    for h,r in profiles:
        ring=[]
        for j in range(8):
            for k,f in enumerate([1.,.96,.76,.61,.86]):
                a=TAU*(j+k/5)/8+.65*h
                rho=r*(1+(f-1)*(.19 if .58<h<.65 else 1))
                length=h-(.042*np.sin(k*np.pi/5) if h>.76 else 0.)
                ring.append(n*length+rho*(u*np.cos(a)+v*np.sin(a)))
        rings.append(ring)
    for j in range(40):
        k=(j+1)%40
        for low,high in zip(rings,rings[1:]):
            m.add([low[j],low[k],high[k],high[j]],[(0,1,2),(0,2,3)],fabric[[1,0,2,2,0][j%5]])
        m.add([rings[-1][j],n*.705,rings[-1][k]],[(0,1,2)],fabric[2])
        m.rod(rings[-1][j],rings[-1][k],.0017,('e6a255',.09,.51),6)
        if j%5==0:
            m.rod(rings[-1][j]-.014*n,rings[-1][j]+.006*n,.0038,BRASS,8)
    m.turned(0*Y,n,[(.594,.061),(.612,.060),(.638,.061)],ROSE,32)
    for h in [.598,.633]:
        torus(m,n*h,n,.061,.0014,GILT,32,6)
    m.pin(.617*n+.06*v,v,.011,GILT)
    kit.place(kit.template('Parasol',m),foot)


# Lacquered steel in the same family as the clock housings.
SLATE = ('304964',.33,.48)
LAPIS = ('233952',.34,.47)
SHADOW = ('17283b',.25,.57)
OLD_GOLD = ('bd9054',.56,.39)
LINING = ('98704e',.011,.56)
OILED = ('75452d',.011,.48)
DARK_WALNUT = ('552d22',.011,.53)
MAPLE = ('bb8856',.011,.57)
OPAL = ('f6d5a2',.065,.30)
OXBLOOD = ('612821',.21,.33)


def panel(m,p,u,w,h,body=LAPIS):
    n=np.cross(u,Y)
    slab(m,p,u,Y,w,h,.011,.023,SHADOW)
    slab(m,p+.010*n,u,Y,w-.03,h-.033,.014,.019,body)
    trim(m,p+.024*n,u,Y,w-.047,h-.052,.017,.005,OLD_GOLD)


def booth_shell(m,art):
    # Clear span between the four uprights is 1.78 m. Rails butt against
    # the stiles; no full-width counter or moulding goes through a door.
    for y,w,h,d,c in [(0,2.153,.071,1.538,SHADOW),(.071,2.126,.051,1.503,SLATE),
                      (.122,2.103,.014,1.481,OLD_GOLD),(.136,2.083,.034,1.463,LAPIS),
                      (2.157,2.092,.053,1.493,LAPIS),(2.21,2.127,.015,1.53,OLD_GOLD),
                      (2.225,2.168,.058,1.569,SLATE),(2.283,2.249,.052,1.634,SHADOW),
                      (2.335,2.279,.019,1.657,OLD_GOLD)]:
        slab(m,y*Y,X,-Z,w,d,h,.047,c,.004)
    box(m,point(0,.568,.611),1.78,.796,.114,LAPIS)
    box(m,point(0,1.1635,-.616),1.78,1.987,.104,LAPIS)
    for sign in (-1,1):
        for i in [-1,0,1]:
            w=.716 if not i else .434
            x=.608*i
            panel(m,point(x,.559,.669*sign),X*sign,w,.632,SLATE)
        for x in [-.878,.878]:
            box(m,point(x,.556,.673*sign),.023,.754,.039,SLATE,.005)
        for h in [.205,.907]:
            box(m,point(0,h,.679*sign),1.78,.033,.035,SLATE,.005)
        for s in (-1,1):
            foot=point(s*.964,0,sign*.643)
            m.beam(foot+.17*Y,foot+2.157*Y,.148,.15,SLATE,X,.016)
            for h,t,w,col in [(.17,.126,.164,LAPIS),(.296,.018,.168,OLD_GOLD),
                               (.929,.044,.156,SHADOW),(.973,.015,.16,OLD_GOLD),
                               (2.021,.016,.16,OLD_GOLD),(2.037,.12,.166,LAPIS)]:
                m.beam(foot+h*Y,foot+(h+t)*Y,w,w,col,X,.011)
            for axis in [s*X,sign*Z]:
                for dx in [-.035,0,.035]:
                    ofs=axis*.075+np.cross(axis,Y)*dx
                    m.rod(foot+1.025*Y+ofs,foot+1.981*Y+ofs,.006,SHADOW,8)
                compass(m,foot+axis*.083+2.098*Y,axis,.038)
    for i in [-1,1]:
        panel(m,point(i*.415,1.514,-.669),-X,.795,1.045)
    # Recessed access door on the east side. Knob clear of adjacent mouldings.
    for s in (-1,1):
        n=s*X
        u=-s*Z
        box(m,.957*n+1.1635*Y,.112,1.987,1.136,LAPIS,.01)
        if s>0:
            panel(m,1.014*n+1.164*Y,u,1.02,1.921,SLATE)
            panel(m,1.039*n+.619*Y,u,.825,.58)
            panel(m,1.039*n+1.57*Y,u,.825,.932)
            for j in range(11):
                box(m,1.071*n+Y*(1.188+.075*j),.024,.041,.726,SLATE,.007)
            h=1.039*n+1.015*Y-.338*Z
            slab(m,h,u,Y,.064,.139,.009,.013,BRONZE)
            m.turned(h,n,[(.009,.011),(.034,.011),(.049,.026),(.067,.027),(.079,.014)],OLD_GOLD,18)
            for y in [.38,1.14,1.91]:
                m.rod(1.044*n+y*Y+.49*Z,1.044*n+(y+.118)*Y+.49*Z,.011,BRONZE)
        else:
            panel(m,1.014*n+.557*Y,u,.999,.642,SLATE)
            slab(m,1.014*n+1.513*Y,u,Y,.793,1.123,.026,.023,SHADOW)
            trim(m,1.041*n+1.513*Y,u,Y,.753,1.082,.014,.009,OLD_GOLD)
            art.rect('poster',1.042*n+1.513*Y,.724*u,1.049*Y)
    # A shallow barrel vault repeats the station roof. Continuous rolled
    # edging and longitudinal standing seams wrap onto the eaves.
    def arc(scale=1.,width=1.14):
        return [point(width*np.sin(t),2.354+scale*.496*np.cos(t),0)
                for t in np.linspace(np.pi/2,-np.pi/2,61)]
    rim=np.array(arc())
    m.loft([rim-.813*Z,rim+.813*Z],SLATE)
    for i in range(5,60,5):
        a=rim[i]
        b=a+.009*unit(point(.4*a[0],(a[1]-2.354)*2,0))
        m.rod(b-.822*Z,b+.822*Z,.013,SHADOW,10)
    for s in [-1,1]:
        m.sweep(rim+s*.82*Z,Z,.078,.054,SHADOW,True,10)
        m.sweep(rim+s*.845*Z,Z,.022,.016,OLD_GOLD,True,8)
        m.rod(1.143*s*X+2.36*Y-.814*Z,1.143*s*X+2.36*Y+.814*Z,.026,LAPIS,16)
        # One opal sign following the arch, and a plain back gable.
        if s==1:
            q=point(0,2.547,.814)
            slab(m,q,X,Y,1.503,.314,.032,.092,SHADOW)
            trim(m,q+.033*Z,X,Y,1.435,.266,.068,.009,OLD_GOLD)
            art.rect('head',q+.034*Z,1.289*X,.215*Y)
        else:
            compass(m,point(0,2.564,-.816),-Z,.119)
    m.rod(point(0,2.852,-.815),point(0,2.852,.815),.026,LAPIS,20)


def window(m,art):
    # Counter, rebated jambs and an open central hatch under a glazed fanlight.
    c=point(0,.966,.571)
    slab(m,c,X,-Z,1.778,.702,.053,.029,OILED,.006)
    trim(m,c+.024*Y,X,-Z,1.778,.702,.029,.007,OLD_GOLD)
    for s in (-1,1):
        a=point(s*.71,.965,.669)
        m.sweep(cubic(a-.207*Y,a-.107*Y+.016*Z,a+.143*Z-.061*Y,a+.197*Z),X,.036,.035,SLATE,True,10)
        for x in [.853,.492]:
            b=point(s*x,1.019,.613)
            m.beam(b,b+1.138*Y,.071,.098,OILED,X,.006)
            for h in [0,.816]:
                m.beam(b+h*Y,b+(h+.059)*Y,.082,.114,BRONZE,X,.005)
        # Fluted opal lights replace the blue filler on both sides of the hatch.
        box(m,point(s*.671,1.43,.55),.288,.822,.023,OPAL)
        # The fan and rosette echo the ironwork under the platform roof.
        for k in (-1,1):
            p=point(s*.671+k*.10,1.019,.601)
            m.rod(p,p+.698*Y,.005,BRONZE,10)
        for y in [1.16,1.713]:
            box(m,point(s*.671,y,.608),.29,.016,.017,BRONZE,.004)
        spring=point(s*.671,1.713,.602)
        arch=[spring+.100*np.cos(t)*X+.114*np.sin(t)*Y for t in np.linspace(0,np.pi,28)]
        m.sweep(arch,Z,.011,.012,OLD_GOLD,True)
        for t in np.linspace(.0,np.pi,7)[1:-1]:
            m.rod(spring,spring+.10*np.cos(t)*X+.114*np.sin(t)*Y,.0028,OLD_GOLD,7)
        m.pin(spring+.009*Z,Z,.023,BRONZE,16)
        compass(m,spring+.023*Z,Z,.016)
        for t in np.linspace(0,np.pi*2,4,endpoint=False):
            q=point(s*.671,1.089,.599)+.032*(np.cos(t)*X+np.sin(t)*Y)
            torus(m,q,Z,.028,.0028,OLD_GOLD,20,5)
        m.rod(point(s*.671,1.019,.594),point(s*.671,1.161,.594),.003,BRONZE,6)
    for y in [1.876,2.122]:
        box(m,point(0,y,.614),1.697,.069,.102,OILED,.007)
    box(m,point(0,1.998,.561),1.658,.183,.03,('ffe1a4',0,.089))
    for x,w in [(-.671,.293),(-.301,.30),(0,.30),(.301,.30),(.671,.293)]:
        o=point(x,1.927,.591)
        path=[o+.49*w*np.cos(a)*X+.132*np.sin(a)*Y for a in np.linspace(0,np.pi,25)]
        m.sweep(path,Z,.013,.014,BRONZE,True)
        for a in np.linspace(.0,np.pi,6)[1:-1]:
            m.rod(o,o+.49*w*np.cos(a)*X+.132*np.sin(a)*Y,.0036,BRONZE,6)
        for s in [-1,1]:
            m.rod(o+.49*w*s*X-.018*Y,o+.49*w*s*X,.006,BRONZE,8)
        m.turned(o,Z,[(0,.029),(.012,.028),(.016,.024)],OLD_GOLD,20)
        compass(m,o+.017*Z,Z,.018)
    # Deep jambs and a curved return above the open counter.
    for s in [-1,1]:
        curve=cubic(point(.457*s,1.55,.618),point(.457*s,1.758,.618),
                    point(.35*s,1.831,.618),point(.142*s,1.831,.618),24)
        m.sweep(curve,Z,.031,.05,OILED)
        m.sweep(curve+.025*Z,Z,.008,.009,OLD_GOLD,True)
    box(m,point(0,1.833,.618),.284,.031,.050,OILED)
    m.rod(point(-.142,1.831,.643),point(.142,1.831,.643),.0044,OLD_GOLD,10)
    q=point(.669,1.427,.627)
    slab(m,q,X,Y,.246,.348,.016,.013,OLD_GOLD)
    art.rect('fare',q+.017*Z,.226*X,.328*Y)
    # Writing pad, bell, two unclaimed tickets.
    slab(m,point(0,1.019,.712),X,-Z,.651,.32,.004,.024,('533029',.021,.58))
    trim(m,point(0,1.023,.712),X,-Z,.622,.292,.021,.002,OLD_GOLD)
    mail(m,art,'gilt',point(-.089,1.023,.723),.19)
    mail(m,art,'aqua',point(-.042,1.0246,.748),-.22)
    p=point(.39,1.019,.775)
    m.turned(p,Y,[(0,.062),(.009,.064),(.014,.061),(.018,.054),(.027,.047)],ROSE,32)
    m.turned(p,Y,[(.027,.059),(.038,.058),(.054,.049),(.067,.034),(.074,.022),(.076,.009)],BRASS,32)
    m.turned(p,Y,[(.076,.005),(.092,.005),(.093,.016),(.099,.016),(.102,.007)],GILT,20)


def ticket_press(m,art,p):
    # Countertop dating press. Cast cheeks carry the roller and side handwheel.
    enamel=OXBLOOD
    slab(m,p,X,-Z,.198,.221,.017,.021,DARK_WALNUT)
    slab(m,p+.017*Y,X,-Z,.188,.215,.008,.017,BRONZE)
    slab(m,p+.025*Y,X,-Z,.181,.204,.033,.019,enamel)
    for s in [-1,1]:
        a=p+s*.076*X
        m.sweep(cubic(a+.054*Y-.061*Z,a+.109*Y-.095*Z,
                      a+.202*Y-.06*Z,a+.197*Y+.04*Z),X,.043,.021,enamel)
        m.rod(a+.057*Y+.037*Z,a+.18*Y+.037*Z,.009,BRASS,14)
        for h in [.06,.145]:
            m.rod(a+h*Y+.037*Z,a+(h+.012)*Y+.037*Z,.013,BRONZE,12)
    q=p+.17*Y+.022*Z
    m.rod(q-.094*X,q+.094*X,.043,('36241e',.45,.38),28)
    for i in range(-3,4):
        a=q+i*.018*X
        m.rod(a-.007*X,a+.007*X,.044,BRASS if i%2 else OLD_GOLD,24)
        # Engraved calendar type, three exposed rows on the cylindrical dies.
        for j,angle in enumerate([-.405,0.,.405]):
            axis=Z*np.cos(angle)+Y*np.sin(angle)
            along=Y*np.cos(angle)-Z*np.sin(angle)
            digit=str((int('0180626'[i+3])+j-1)%10)
            number(m,a+axis*.0446,digit,X,along,.011,SHADOW)
    for s in [-1,1]:
        m.turned(q+.094*s*X,s*X,[(0,.026),(.004,.026),(.006,.019)],BRONZE,24)
        m.pin(q+.1*s*X,s*X,.01,GILT,14)
        for t in [-1,1]:
            m.pin(p+.058*Y+.076*s*X+t*.083*Z,Y,.0047,OLD_GOLD)
    box(m,p+.11*Y+.023*Z,.121,.036,.067,enamel,.006)
    box(m,p+.086*Y+.029*Z,.107,.016,.056,BRASS)
    slab(m,p+.058*Y+.051*Z,X,-Z,.13,.168,.006,.006,BRONZE)
    mail(m,art,'rose',p+.064*Y+.104*Z,0,.105)
    hub=q+.112*X
    m.rod(q+.093*X,hub+.016*X,.014,OLD_GOLD,16)
    torus(m,hub,X,.077,.006,BRASS,36,8)
    for j in range(5):
        d=Y*np.cos(j*TAU/5)+Z*np.sin(j*TAU/5)
        m.rod(hub,hub+.076*d,.0038,OLD_GOLD,8)
    grip=hub+Y*.077
    m.rod(grip,grip+.052*X,.006,BRONZE,10)
    m.turned(grip,X,[(.01,.008),(.019,.012),(.045,.011),(.053,.007)],ROSE,14)
    b=q-.092*X
    a=b+.134*Y-.059*Z
    m.rod(b,a,.007,OLD_GOLD,12)
    m.rod(a-.013*Y,a+.013*Y,.012,BRONZE,14)
    m.turned(a,Y,[(.009,.011),(.015,.019),(.026,.022),(.04,.018),(.046,.008)],ROSE,20)


def office_prints(m,art):
    # Ticket stock slots, printed and cut to the width of the destination.
    for j in range(5):
        a=point(.105+.15*j,1.7485,-.438)
        box(m,a+.036*Y,.146,.072,.11,OILED,.008)
        for k in range(3):
            q=a+Y*(.080+k*.016)+Z*(k*.009)
            box(m,q,.112,.016,.071,[PAPER,EDGE,('94b8a9',.02,.72)][(j+k)%3])
        face=a+.048*Y+.057*Z
        art.rect(['gilt','aqua','rose'][j%3],face,.111*X,.045*Y)
    # Route map and timber lining. Lettering is part of the mesh, not UI.
    p=point(-.337,1.675,-.528)
    slab(m,p,X,Y,.475,.697,.027,.016,WALNUT)
    trim(m,p+.029*Z,X,Y,.445,.665,.009,.007,OLD_GOLD)
    art.rect('route',p+.029*Z,.405*X,.631*Y)
    # Open register, pen, ticket press and green-shaded reading lamp.
    a=point(.0,1.019,.277)
    slab(m,a,X,-Z,.332,.236,.007,.009,ROSE)
    for s in [-1,1]:
        box(m,a+.0795*s*X+.012*Y,.159,.01,.218,PAPER)
    art.grid('ledger',[[a+point(x,.018+.016*(1.-np.exp(-abs(63*x)))-abs(.086*x),z)
                         for x in np.linspace(-.159,.159,33)] for z in [-.109,.109]])
    for s in [-1,1]:
        section=[]
        for r in np.linspace(.0,.159,21):
            top=.018+.016*(1.-np.exp(-63*r))-.086*r
            section.append([a+point(r*s,h,z) for h,z in
                [(.016,-.109),(.016,.109),(top-.0006,.109),(top-.0006,-.109)][::-s]])
        m.loft(section,('e1c796',.02,.72))
    nib=a+.084*X+.034*Y+.07*Z
    axis=unit(-.34*X-Z)
    m.turned(nib,axis,[(0,.0006),(.014,.004),(.024,.0048),(.138,.005),(.145,.003)],NIGHT,10)
    for h in [.012,.103,.134]:
        m.rod(nib+axis*h,nib+axis*(h+.005),.0054,GILT,10)
    ticket_press(m,art,point(.286,1.019,.323))
    # Chain hung opening sign on the fixed left light.
    q=point(-.671,1.357,.637)
    for sign in [-1,1]:
        m.rod(q+.101*sign*X+.04*Y,q+.073*sign*X+.355*Y-.021*Z,.0024,BRONZE,7)
    slab(m,q,X,Y,.259,.088,.012,.008,BRONZE)
    art.rect('open',q+.013*Z,.242*X,.073*Y)
    # The small maker's plate sits in the centre of the bottom panel.
    q=point(0,.583,.694)
    slab(m,q,X,Y,.476,.112,.012,.019,BRONZE)
    art.rect('serial',q+.014*Z,.461*X,.092*Y)
    for s in [-1,1]:
        m.pin(q+s*.217*X+.014*Z,Z,.005,GILT)
    compass(m,point(0,.733,.695),Z,.067)
    for s in [-1,1]:
        for j in range(3):
            a=point(.073*s,.714+j*.015,.696)
            m.beam(a,a+point((.052+.031*j)*s,.015,0),.007,.005,OLD_GOLD,Y)


def clerk(m,art):
    office_prints(m,art)
    # Recess the pigeonholes. Leave the centre quiet behind the opening.
    # A continuous walnut dado, panelled returns and brass picture rail hide
    # the back of the outside enamel shell, even from an oblique position.
    box(m,point(0,1.601,-.552),1.78,1.112,.024,LINING)
    box(m,point(0,.606,-.552),1.78,.878,.024,DARK_WALNUT)
    for x in np.linspace(-.84,.84,13):
        slab(m,point(x,.604,-.54),X,Y,.135,.825,.009,.007,OILED,.002)
    for y,h,c in [(1.039,.064,DARK_WALNUT),(1.072,.007,OLD_GOLD),(2.104,.088,DARK_WALNUT)]:
        box(m,point(0,y,-.529),1.763,h,.034,c,.003)
    for s in [-1,1]:
        box(m,point(s*.892,1.163,0),.018,1.987,1.136,LINING)
        box(m,point(s*.878,.615,0),.014,.884,1.117,DARK_WALNUT)
        for j in [-1,1]:
            a=point(s*.883,1.53,.236*j)
            slab(m,a,s*Z,Y,.441,.866,.011,.025,WALNUT)
            slab(m,a-s*X*.011,s*Z,Y,.41,.834,.005,.02,MAPLE)
            trim(m,a-s*X*.016,s*Z,Y,.38,.796,.019,.004,OLD_GOLD)
        box(m,point(s*.866,1.089,0),.04,.018,1.06,BRONZE,.004)
        box(m,point(s*.872,1.993,0),.033,.029,1.06,WALNUT,.004)
    for k in range(-5,6):
        box(m,point(k*.151,1.573,-.537),.006,1.055,.006,OILED)
    for i in range(4):
        for j in range(3):
            p=point(.113+.198*i,1.262+.181*j,-.444)
            box(m,p,.195,.180,.174,WALNUT,.004)
            box(m,p+.091*Z,.178,.158,.012,OILED,.008)
            box(m,p+.10*Z,.082,.044,.009,BRONZE,.004)
            art.rect('label'+str(i+4*(2-j)),p+.106*Z,.071*X,.029*Y)
            for s in [-1,1]:
                m.rod(p+.102*Z-.042*Y+.035*s*X,p+.126*Z-.042*Y+.035*s*X,.0046,BRONZE,8)
            m.rod(p+.126*Z-.042*Y-.039*X,p+.126*Z-.042*Y+.039*X,.005,OLD_GOLD,10)
    for h in [1.157,1.732]:
        box(m,point(.409,h,-.424),.854,.033,.268,WALNUT,.008)
    box(m,point(0,.99,.125),1.778,.058,.190,OILED)
    p=point(-.287,1.019,.147)
    m.turned(p,Y,[(0,.092),(.008,.094),(.018,.084),(.026,.046),(.053,.016),(.32,.011)],BRONZE,24)
    for s in [-1,1]:
        m.sweep(cubic(p+.235*Y,p+.307*Y+.16*s*X,p+.26*Y+.149*s*X,p+.368*Y+.149*s*X),
                Z,.012,.012,OLD_GOLD,True)
        m.pin(p+.368*Y+.15*s*X,s*X,.015,GILT)
    m.turned(p+.368*Y,X,[(-.143,.031),(-.136,.059),(-.124,.075),(.124,.075),(.136,.059),(.143,.031)],
             ('30603b',.05,.094),38)
    for side in [-1,1]:
        torus(m,p+.368*Y+side*.135*X,X,.061,.0029,OLD_GOLD,26,6)
    for h,r in [(.009,.093),(.029,.045),(.062,.016),(.22,.015)]:
        torus(m,p+h*Y,Y,r,.0024,OLD_GOLD,26,6)
    m.rod(p+.323*Y-.107*X,p+.323*Y+.107*X,.043,LAMP,20)
    for i in range(2):
        q=point(-.602,1.019+.042*i,.162)
        box(m,q+Y*.021,.263,.042,.195,[WALNUT,OXBLOOD][i],.003)
        box(m,q+Y*.02+.008*Z,.254,.029,.19,PAPER)
    # Leather seat tucked into the recess, with a steam-bent timber back.
    chair=point(-.236,.675,-.259)
    slab(m,chair,X,-Z,.376,.377,.047,.043,WALNUT)
    slab(m,chair+.047*Y,X,-Z,.367,.366,.041,.052,('673c2d',.021,.54))
    for s in [-1,1]:
        for t in [-1,1]:
            m.beam(chair+s*.161*X+t*.151*Z,chair-.505*Y+s*.178*X+t*.165*Z,.032,.036,WALNUT,X,.005)
        m.beam(chair+.171*s*X-.167*Z,chair+.437*Y+.169*s*X-.199*Z,.028,.032,WALNUT,X,.004)
    for k in [-1,0,1]:
        m.beam(chair+.077*k*X-.159*Z+.085*Y,chair+.075*k*X-.21*Z+.43*Y,.036,.013,OILED,X,.004)
    back=[chair+x*X+(.466-.038*(x/.18)**2)*Y+(-.213+.016*(x/.18)**2)*Z for x in np.linspace(-.184,.184,22)]
    m.sweep(back,Z,.073,.031,WALNUT)
    m.sweep(np.array(back)+.017*Z+.024*Y,Z,.004,.003,OLD_GOLD,True)
    for s in [-1,1]:
        m.pin(back[1 if s<0 else -2]+.016*Z,Z,.006,GILT)
    # Inner panelling closes the reveals, with runners below the desk and the cornice.
    for s in [-1,1]:
        for y in [1.042,2.024]:
            box(m,point(s*.873,y,.02),.055,.06,1.119,OILED,.006)
        for z in [-.498,.49]:
            box(m,point(.873*s,1.527,z),.055,.928,.056,OILED,.006)
    m.turned(point(0,2.157,-.08),Y,[(-.095,.086),(-.062,.129),(-.029,.145),(0,.144)],LAMP,28)


def main():
    bake()
    kit=Kit()
    origin=point(43.659,DECK,-3.659)
    m,art=Mesh(),Prints()
    booth_shell(m,art)
    kit.place(kit.template('Kiosk',m),origin)
    m=Mesh()
    window(m,art)
    kit.place(kit.template('Counter',m),origin)
    m=Mesh()
    clerk(m,art)
    art.save(kit,'EnamelSigns',origin)
    kit.place(kit.template('Office',m),origin)
    book(kit)
    newspaper(kit)
    umbrella(kit)
    steam=table(kit)
    # One ring of soft particles per wisp. UV carries the start phase and strand.
    m=Mesh()
    for j in range(3):
        for i in range(22):
            y=.263*i/22
            verts=[point(x*.045,y+dy*.045,0) for x,dy in [(-1,-1),(1,-1),(1,1),(-1,1)]]
            m.add(verts,[(0,1,2),(0,2,3)],('ffffff',y,j/3))
    kit.place(kit.template('Steam',m),steam)
    kit.save('platform-life')


if __name__=='__main__':
    main()
