"""Machined fittings for the original v048 motor car, in train-local metres.
The sightline through both windscreens stays free above the instrument crown.
"""
from atelier_mesh import (np, X, Y, Z, BLUE, INK, STEEL, BRONZE, BRASS, GILT, RUBBER,
                          Mesh, Kit, unit, cubic, plane)
from cab_typeset import REGIONS, SIZE

O = np.array([16.885,12.356,5.57])
N, U = unit(-X+.52*Y), unit(.52*X+Y)
D = X*.048 + Y*.170
W = .186*X+.75*Y
VALVE = -.070*X-.523*Z
GATE = -.044*X+.533*Z
WALNUT, BURL = ('683625',.011,.48), ('8c4d2e',.011,.42)
TOP = ('79402a',.041,.47)
HIDE, WELT = ('833c2b',.021,.54), ('b66438',.021,.44)
JADE, FOREST = ('277069',.24,.32), ('163839',.33,.41)
COAL, NICKEL = ('152225',.46,.40), ('bcc1bc',.74,.33)
BONE, PAPER, THREAD = ('ffe5b0',.04,.42), ('dcc28f',.04,.77), ('e2b572',.0,.71)
RED, RUBY = ('ad2e20',.16,.31), ('77231c',.18,.33)
BULB, GREEN, AMBER = ('ffdf8b',.0,.04), ('61dd99',.0,.06), ('ff9625',.0,.08)
PI = np.pi


class Print:
    """One opaque surface for all the printed inserts. Real UV0, local +v points down."""
    def __init__(self):
        self.vertices, self.tris = [], []
        self.glass, self.facets = [], []

    def insert(self, key, p, right, up, circle=False):
        x,y,w,h = REGIONS[key]
        unit_n = unit(np.cross(right,up))
        points = [(np.cos(a), np.sin(a)) for a in np.arange(80)*PI/40] if circle else [
            (-1,-1),(1,-1),(1,1),(-1,1)]
        base = len(self.vertices)
        for a,b in [(0,0)] + points:
            uv = ((x+(1+a)*w*.5)/SIZE,(y+(1-b)*h*.5)/SIZE)
            self.vertices.append([*(p+right*a*.5+up*b*.5),*unit_n,*uv])
        self.tris.extend([(base,base+1+i,base+1+(i+1)%len(points)) for i in range(len(points))])

    def crystal(self,p,r,n,up):
        base=len(self.glass)
        self.glass.append([*(p+n*.044),*n,.5,.5])
        count=64
        for i,rho in enumerate([.26,.55,.76,.87,.94,.98,1.]):
            ring=base+1+i*count
            for j in range(count):
                a=2*PI*j/count
                dx,dy=rho*np.cos(a),rho*np.sin(a)
                radial=dx*Z+dy*up
                point=p+n*(.044-.009*rho*rho)+r*radial
                self.glass.append([*point,*unit(n+radial*.018/r),.5+.5*dx,.5+.5*dy])
                x=ring+j
                y=ring+(j+1)%count
                if i: self.facets.extend([(x-count,x,y),(x-count,y,y-count)])
                else: self.facets.append((base,x,y))

    def export(self,kit):
        self.surface(kit,'Print',self.vertices,self.tris)
        self.surface(kit,'Crystal',self.glass,self.facets)

    def surface(self, kit, name, vertices, faces):
        v = np.array(vertices)
        attrs = {k:kit.accessor(a) for k,a in [('POSITION',v[:,:3]),('NORMAL',v[:,3:6]),('TEXCOORD_0',v[:,6:])]}
        indices = kit.accessor(np.array(faces).ravel(),True)
        kit.doc['meshes'].append(dict(name=name,primitives=[dict(attributes=attrs,indices=indices)]))
        kit.place(len(kit.doc['meshes'])-1,O)


def rounded(u,v,w,h,r,k=4):
    r = min(w*.49,h*.49,r)
    return np.array([(i*(w*.5-r)+r*np.cos(a))*u+(j*(h*.5-r)+r*np.sin(a))*v
                     for q,(i,j) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)])
                     for a in np.linspace(q*PI/2,(q+1)*PI/2,k)])


def slab(m,p,u,v,w,h,d,r,finish,b=.0018):
    n=np.cross(u,v)
    b=min(b,d*.4,r*.55)
    a=rounded(u,v,w-2*b,h-2*b,r-b)
    c=rounded(u,v,w,h,r)
    m.loft([p+a,p+c+b*n,p+c+(d-b)*n,p+a+d*n],finish)


def trim(m,p,u,v,w,h,r,thick,finish=BRASS):
    a=rounded(u,v,w,h,r,6)
    m.sweep(p+np.vstack([a,a[:1]]),np.cross(u,v),thick,thick,finish,True,6)


def screw(m,p,n,r=.004,finish=GILT):
    u,v=plane(n)
    a=23*p.sum()
    d=np.cos(a)*u+np.sin(a)*v
    m.turned(p,n,[(-.001,r),(.0006,r),(.0013,.78*r)],finish,12)
    m.beam(p+.00132*n-.66*r*d,p+.00132*n+.66*r*d,r*.22,.00019,COAL,np.cross(n,d))


def torus(m,p,n,r,t,finish,count=52,k=10):
    u,v=plane(n)
    path=[p+r*(np.cos(a)*u+np.sin(a)*v) for a in np.linspace(0,2*PI,count+1)]
    m.sweep(path,n,2*t,2*t,finish,True,k)


def dial(m,art,p,r,key,n=N,up=U):
    def turn(prof,mat,caps=False):
        m.turned(p,n,[(h,r*k) for h,k in prof],mat,72,caps=caps)
    turn([(-.012,1.13),(.003,1.13),(.008,1.08)],COAL,True)
    turn([(.007,1.085),(.012,1.097),(.015,1.066),(.031,1.052)],BRONZE)
    turn([(.014,1.068),(.018,1.10),(.021,1.077),(.024,1.072),(.029,1.10),
          (.033,1.086),(.036,1.034),(.036,.988),(.032,.967)],BRASS)
    turn([(.032,.97),(.022,.937),(.017,.936)],COAL)
    turn([(.018,.941),(.020,.918),(.020,.890),(.018,.883)],GILT)
    turn([(.009,.965),(.016,.965)],INK,True)
    # Dial scale radius is .89r, beneath all three needle heights.
    art.insert(key,p+n*.017,Z*r*1.805,up*r*1.805,True)
    art.crystal(p,r*.99,n,up)
    m.turned(p,n,[(.016,.094*r),(.022,.094*r),(.024,.073*r),(.033,.063*r)],BRONZE,22)
    screw(m,p+.033*n,n,r*.058)
    for a in (-2.43,2.43):
        screw(m,p+.0171*n+.535*r*(np.sin(a)*Z+np.cos(a)*up),n,.029*r,BRONZE)
    for i in range(4):
        a=(i+.5)*PI*.5
        screw(m,p+.036*n+1.012*r*(np.sin(a)*Z+np.cos(a)*up),n,.026*r,BRONZE)


def hand(r,finish,up=U,long=.78):
    m=Mesh()
    n=np.cross(Z,up)
    path=[up*r*y for y in (-.255,-.22,-.117,.09,.60*long,long)]
    m.sweep(path,n,r*np.array([.046,.087,.033,.055,.031,.009]),.0016,finish)
    m.rod(-n*.001,n*.001,r*.083,finish,20)
    return m

def instruments(m,art):
    # Crown flanked by two lower, shouldered enamel cheeks.
    base=D-.039*U
    slab(m,X*.096+.008*Y,Z,X,.889,.215,.045,.044,WALNUT,.006)
    slab(m,X*.096+.052*Y,Z,X,.863,.196,.009,.039,BRASS)
    slab(m,.152*X+.056*Y,Z,X,.807,.116,.128,.024,FOREST)
    slab(m,base-.110*N,Z,U,.862,.214,.111,.060,BURL,.008)
    slab(m,base,Z,U,.840,.197,.007,.055,BRONZE)
    slab(m,base+.006*N,Z,U,.828,.186,.006,.051,FOREST)
    trim(m,base+.012*N,Z,U,.812,.170,.047,.0026,GILT)
    for s in [-1,1]:
        centre=D+.221*Z*s-.023*U
        m.turned(centre,N,[(-.091,.106),(.006,.106),(.013,.100)],WALNUT,52)
        m.turned(centre,N,[(.012,.100),(.016,.099),(.019,.096)],BRASS,56)
        dial(m,art,centre+.018*N,.083,'air' if s<0 else 'amps')
        # Recessed annunciators with optical rims and louvres.
        rail=base+.350*Z*s+.0122*N
        slab(m,rail,Z,U,.062,.152,.005,.024,COAL)
        trim(m,rail+.005*N,Z,U,.057,.147,.021,.002,BRONZE)
        for i,mat in enumerate([GREEN if s<0 else JADE, AMBER, RUBY]):
            p=rail+.005*N+(i-1)*.045*U
            m.turned(p,N,[(0,.020),(.005,.020),(.008,.018),(.012,.019),(.014,.016)],BRASS,24)
            m.turned(p,N,[(.014,.015),(.016,.015),(.017,.013)],COAL,24)
            m.turned(p,N,[(.016,.0128),(.022,.012),(.025,.010),(.027,.006)],mat,24)
        for i in [-1,1]:
            screw(m,base+s*.387*Z+i*.046*U+.012*N,N,.005)
        for i in range(4):
            p=D+.021*N+s*Z*(.17+i*.024)-U*.110
            m.rod(p,p+.004*N,.003,BRONZE)
    m.turned(D,N,[(-.110,.141),(.010,.141),(.018,.136)],WALNUT,80)
    m.turned(D,N,[(.017,.137),(.021,.137),(.024,.134),(.027,.131)],BRASS,80)
    m.turned(D,N,[(.026,.132),(.032,.131),(.034,.124)],FOREST,80)
    dial(m,art,D+.034*N,.111,'speed')
    # Enamel maker's plate on the plinth.
    p=.008*X+.028*Y
    slab(m,p,Z,Y,.196,.033,.005,.006,BRASS)
    art.insert('plate',p-.0055*X,.178*Z,.027*Y)
    for s in [-1,1]: screw(m,p-.005*X+s*.092*Z,-X,.002)
    # Six ivory toggles and two push buttons in a stepped switch well.
    p=-.115*X+.008*Y
    slab(m,p,Z,X,.640,.151,.013,.033,BRONZE)
    slab(m,p+.012*Y,Z,X,.629,.142,.007,.030,FOREST)
    trim(m,p+.019*Y,Z,X,.617,.130,.026,.002,GILT)
    art.insert('switches',p+.0196*Y+.036*X,.461*Z,.037*X)
    for i in range(6):
        q=p+Y*.019+Z*(i-2.5)*.077-.017*X
        m.turned(q,Y,[(0,.023),(.004,.023),(.006,.020)],COAL,24)
        m.turned(q,Y,[(.006,.018),(.014,.018),(.016,.016)],BRASS,6,False)
        m.pin(q+Y*.016,Y,.013,NICKEL,16)
        d=unit(Y+X*(.42 if i in (1,4) else -.42))
        m.rod(q+.019*Y,q+.019*Y+.033*d,.004,NICKEL)
        m.turned(q+.019*Y,d,[(.025,.008),(.029,.009),(.046,.010),(.049,.008)],BONE,18)
    for s in (-1,1):
        q=p+.264*s*Z+.019*Y
        m.turned(q,Y,[(0,.030),(.006,.030),(.010,.027),(.014,.026)],BRASS,30)
        m.rod(q+.014*Y,q+.017*Y,.023,COAL,24)
        m.turned(q,Y,[(.017,.019),(.029,.019),(.032,.016)],RED if s<0 else BONE,24)
        for a in [-1,1]: screw(m,p+.288*s*Z+.019*Y+.048*X*a,Y)


def brake(m,art):
    p=VALVE+.007*Y
    m.turned(p,Y,[(0,.115),(.010,.115),(.016,.110),(.021,.104),(.026,.1)],COAL,48)
    m.turned(p,Y,[(.024,.102),(.030,.104),(.034,.094),(.035,.078)],BRASS,48)
    m.turned(p,Y,[(.034,.081),(.049,.078),(.055,.064),(.080,.049),(.086,.043)],FOREST,44)
    for i in range(12):
        a=i*PI/6
        d=np.cos(a)*X+np.sin(a)*Z
        screw(m,p+.035*Y+.089*d,Y,.0055,BRONZE)
        m.rod(p+.045*Y+.075*d,p+.081*Y+.049*d,.0032,BRONZE)
    m.turned(p,Y,[(.077,.050),(.083,.052),(.091,.046),(.094,.043)],BRASS,36)
    m.rod(p+.093*Y,p+.144*Y,.021,NICKEL,22)
    name=p-.130*X
    slab(m,name,Z,X,.129,.043,.004,.007,BRASS)
    art.insert('left',name+.0046*Y,.115*Z,.036*X)
    wheel=Mesh()
    torus(wheel,Y*.007,Y,.116,.014,RUBY,72,14)
    torus(wheel,Y*.013,Y,.104,.002,BRASS,72,6)
    for i in range(5):
        a=i*2*PI/5
        d=np.cos(a)*X+np.sin(a)*Z
        b=np.cross(Y,d)
        curve=cubic(.023*d,.06*d-.015*Y+.018*b,.09*d-.004*Y+.018*b,.114*d+.008*Y,8)
        wheel.sweep(curve,Y,np.linspace(.026,.014,9),.012,BRASS,True,10)
        wheel.turned(.100*d+.006*Y,d,[(-.012,.010),(0,.013),(.007,.013)],BRONZE,14)
    wheel.turned(np.zeros(3),Y,[(-.021,.024),(-.015,.035),(.011,.035),(.017,.029)],BRASS,36)
    wheel.rod(Y*.016,Y*.025,.021,FOREST,28)
    wheel.turned(np.zeros(3),Y,[(.025,.014),(.033,.014),(.035,.011)],GILT,6,False)
    wheel.pin(Y*.035,Y,.007,NICKEL)
    q=Z*.111
    wheel.rod(q-.006*Y,q+.043*Y,.011,BRASS,18)
    wheel.turned(q,Y,[(.031,.015),(.037,.019),(.051,.019),(.073,.015),(.093,.020),
                      (.103,.020),(.112,.015),(.116,.010)],WALNUT,24)
    wheel.pin(q+.116*Y,Y,.010,GILT,18)
    return wheel

def throttle(m,art):
    p=GATE+.007*Y
    slab(m,p,Z,X,.166,.285,.016,.037,COAL)
    slab(m,p+.015*Y,Z,X,.160,.272,.011,.033,BRASS)
    slab(m,p+.025*Y,Z,X,.143,.258,.013,.026,FOREST)
    t=p+.045*Y
    arc=np.linspace(-.97,.97,40)
    path=np.outer(np.cos(arc),Y)+np.outer(np.sin(arc),X)
    m.sweep(t+.108*path,Z,.055,.128,COAL)
    for s in [-1,1]:
        q=t+s*.057*Z
        m.sweep(q+.094*path,Z,.091,.018,FOREST)
        m.sweep(q+.140*path,Z,.007,.024,BRASS,True,10)
        m.sweep(q+.145*path,Z,.004,.015,NICKEL)
        m.sweep(t+s*.031*Z+.136*path,Z,.006,.036,BRONZE)
        m.sweep(t+s*.018*Z+.141*path,Z,.007,.007,GILT,True,8)
        for i,a in enumerate(np.linspace(-.87,.87,11)):
            d=Y*np.cos(a)+X*np.sin(a)
            r=q+.149*d
            m.beam(r-Z*.010,r+Z*.010,.006 if i%5==0 else .003,.004,RED if i==10 else COAL,np.cross(Z,d))
            m.beam(q+.115*d,q+.141*d,.008,.011,BRASS,np.cross(Z,d),.001)
        for i in (-1,1): screw(m,t+s*.066*Z+i*X*.103-.019*Y,Y,.006)
        # Cast cheek and radial ribs bridge the curved gate to the mounting plate.
        slab(m,t+s*.049*Z,X*s,Y,.196,.065,.019,.016,FOREST)
        for a in np.linspace(-.86,.86,5):
            d=Y*np.cos(a)+X*np.sin(a)
            m.beam(q+s*.008*Z+.037*d,q+s*.008*Z+.117*d,.011,.009,BRONZE,np.cross(Z,d),.003)
            screw(m,q+s*.010*Z+.120*d,s*Z,.0045)
        m.sweep(q+s*.009*Z+.121*path,Z,.003,.004,GILT,True,6)
        m.turned(t,s*Z,[(.051,.038),(.070,.035),(.074,.030),(.076,.026)],BRASS,24)
        m.rod(t+s*.075*Z,t+s*.081*Z,.020,INK,20)
        screw(m,t+s*.081*Z,s*Z,.011)
    name=p-.159*X
    slab(m,name,Z,X,.135,.040,.004,.007,BRASS)
    art.insert('right',name+.0046*Y,.119*Z,.034*X)
    lever=Mesh()
    lever.beam(.095*Y,.251*Y,.026,.018,NICKEL,X,.004)
    lever.beam(.142*Y,.243*Y,.027,.007,BRONZE,X,.001)
    lever.rod(.161*Y-X*.016,.234*Y-X*.016,.004,GILT)
    lever.turned(.228*Y,Y,[(-.014,.016),(.006,.020),(.018,.027)],BRASS,24)
    q=.249*Y
    lever.rod(q-.095*Z,q+.095*Z,.017,BRONZE,22)
    for s in [-1,1]:
        lever.turned(q,s*Z,[(.010,.022),(.018,.026),(.028,.027),(.061,.024),
                           (.081,.029),(.088,.028),(.094,.023)],HIDE,24)
        for j in [.019,.083]:
            torus(lever,q+s*j*Z,Z,.027,.0017,GILT,24,6)
        lever.turned(q,s*Z,[(.092,.024),(.096,.025),(.101,.020)],BRASS,24)
        screw(lever,q+s*.101*Z,s*Z,.010)
    return lever


def worklight(m):
    p=.117*X-.796*Z+.008*Y
    m.turned(p,Y,[(0,.069),(.009,.071),(.016,.069),(.023,.055),(.034,.048),
                  (.041,.021),(.057,.017)],BRONZE,36)
    for h,r in [(.015,.067),(.033,.045),(.056,.017),(.112,.015),(.185,.016)]:
        torus(m,p+Y*h,Y,r,.003,GILT,28,6)
    m.rod(p+.049*Y,p+.22*Y,.013,BRASS,20)
    top=p+.24*Y
    m.turned(top,Y,[(-.046,.016),(-.021,.022),(.007,.020),(.019,.011)],BRONZE,28)
    # Opaline banker's shade supported by matching yokes.
    q=top+.073*Y-.113*X
    for s in [-1,1]:
        a=top+s*.14*Z
        m.rod(top,a,.009,BRASS,18)
        m.sweep(cubic(a,.084*Y+a,q+s*.14*Z+.058*X,q+s*.14*Z,12),Z,.016,.016,BRASS,True,10)
        m.turned(q,s*Z,[(.110,.017),(.131,.022),(.146,.020),(.151,.016)],BRONZE,20)
        screw(m,q+s*.151*Z,s*Z,.010)
    axis=unit(-Y-.29*X)
    back=np.cross(axis,Z)
    rings=[q+h*axis+rounded(Z,back,w,d,r,8) for h,w,d,r in [
        (-.052,.205,.043,.021),(-.048,.224,.072,.028),(-.037,.237,.103,.029),
        (-.016,.246,.131,.031),(.012,.256,.149,.030),(.041,.266,.161,.028)]]
    m.loft(rings,('18715a',.15,.24),smooth=True)
    slab(m,q+.040*axis,Z,back,.271,.165,.009,.028,BRASS)
    slab(m,q+.048*axis,Z,back,.254,.151,.003,.024,BULB)
    trim(m,q+.033*axis,Z,back,.264,.159,.03,.0028,GILT)
    trim(m,q+.050*axis,Z,back,.247,.143,.028,.003,BONE)
    for s in [-1,1]:
        m.rod(q+.049*axis+s*.085*Z,q+.057*axis+s*.085*Z,.013,BRASS)
    pull=q-.115*Z+.040*axis
    m.rod(pull,pull-.105*Y,.0016,BRONZE)
    for h in np.arange(.012,.104,.009): m.pin(pull-h*Y,Y,.0035,BRASS,8)
    m.turned(pull-.105*Y,-Y,[(-.006,.004),(.012,.009),(.022,.007),(.027,.003)],GILT,14)


def paperwork(m,art):
    a=.054
    right=Z*np.cos(a)+X*np.sin(a)
    up=np.cross(Y,right)
    p=-.061*X+.008*Y+.760*Z
    slab(m,p,right,up,.242,.310,.008,.011,FOREST)
    for i in range(3):
        slab(m,p+.002*up*i+Y*(.008+.001*i),right,up,.220,.287,.001,.003,PAPER)
    art.insert('orders',p+.004*up+.0115*Y,right*.218,up*.285)
    q=p+.143*up+.011*Y
    slab(m,q,right,up,.102,.031,.005,.007,BRASS)
    m.rod(q-.053*right+.008*Y,q+.053*right+.008*Y,.007,BRONZE,16)
    for s in [-1,1]:
        screw(m,q+s*.038*right-.010*up+.005*Y,Y)
    m.sweep([q-.030*right+.008*Y,q-.023*up-.030*right+.003*Y,
             q-.023*up+.030*right+.003*Y,q+.030*right+.008*Y],Y,.004,.004,GILT,True)
    # A sharpened hexagonal pencil along the binding.
    c=p+.130*right+.006*Y-.13*up
    m.turned(c,up,[(0,.0005),(.003,.0016)],COAL,8)
    m.turned(c,up,[(.003,.0016),(.021,.0058)],BONE,8)
    m.turned(c,up,[(.021,.0058),(.225,.0058)],RED,6,False)
    m.rod(c+.221*up,c+.235*up,.006,BRASS)
    for distance in (.055,.175):
        m.sweep([c+up*distance+Y*j+right*k for j,k in [(-.003,-.013),(.008,-.009),(.008,.009),(-.006,.012)]],up,.002,.010,BRASS)
    m.rod(c+.235*up,c+.244*up,.0056,WELT)
    p=-.082*X+.008*Y-.772*Z
    for i in range(3):
        slab(m,p+.002*i*X+.001*i*Y,Z,X,.268,.185,.001,.002,PAPER)
    art.insert('chart',p+.004*X+.0035*Y,.267*Z,.181*X)
    q=p-.091*Z-.045*X+.004*Y
    right=unit(Z-.31*X)
    up=np.cross(Y,right)
    slab(m,q,right,up,.054,.133,.001,.003,PAPER)
    art.insert('ticket',q+.0015*Y,.053*right,.132*up)
    for i in range(3): m.rod(q+up*(.025+.012*i)+.018*right,q+up*(.025+.012*i)+.018*right+.002*Y,.003,WALNUT,10)

def cabinetry(m):
    # Radiused bullnose, bookmatched veneer, brass banding and a leather wrist roll.
    for y,w,d,h,r,mat in [(-.078,1.826,.403,.040,.052,WALNUT),
                          (-.043,1.888,.435,.019,.054,BURL),
                          (-.026,1.894,.44,.008,.055,BRASS),
                          (-.019,1.906,.448,.021,.056,BURL),
                          (.001,1.895,.44,.006,.054,TOP)]:
        slab(m,-.020*X+y*Y,Z,X,w,d,h,r,mat,.005)
    trim(m,-.020*X+.007*Y,Z,X,1.851,.413,.04,.0028,BRASS)
    trim(m,-.020*X+.007*Y,Z,X,1.831,.396,.036,.0014,BRONZE)
    p=-.233*X-.007*Y
    m.rod(p-.341*Z,p+.341*Z,.020,HIDE,28)
    for s in [-1,1]:
        m.turned(p,s*Z,[(.326,.021),(.333,.023),(.342,.023),(.347,.020)],BRASS,28)
        for i in [-1,1]:
            m.rod(p+s*.328*Z-Y*.019+i*.008*X,p+s*.328*Z-Y*.023+i*.008*X,.003,BRONZE)
        # Curved cupboard pulls and perforated toe kick.
        c=X*.005+s*.659*Z
        slab(m,c-.582*Y,Z,X,.447,.346,.513,.036,INK,.006)
        slab(m,c-.581*Y,Z,X,.468,.368,.045,.040,COAL,.008)
        slab(m,c-.544*Y,Z,X,.464,.363,.009,.038,BRASS)
        for z in [-.20,.20]:
            m.rod(c+z*Z-.166*X-.525*Y,c+z*Z-.166*X-.078*Y,.013,BRONZE,14)
        for i,h in enumerate([-.145,-.286,-.452]):
            q=c+Y*h-.168*X
            height=.130 if i!=2 else .166
            slab(m,q,Z,Y,.368,height,.018,.012,WALNUT,.004)
            trim(m,q-.019*X,Z,Y,.348,height-.023,.012,.0035,BRONZE)
            if i==2:
                for j in range(6):
                    slat=q-.021*X+(.049-.019*j)*Y
                    slab(m,slat,Z,Y,.286,.016,.009,.007,COAL)
                    m.rod(slat-.011*X+.006*Y-.143*Z,slat-.011*X+.006*Y+.143*Z,.004,STEEL)
            else:
                slab(m,q-.018*X,Z,Y,.191,.054,.004,.020,BRONZE)
                for k in [-1,1]:
                    knob=q-.02*X+k*.065*Z
                    m.turned(knob,-X,[(0,.021),(.009,.019),(.015,.010)],BRASS,18)
                    m.pin(knob-.015*X,-X,.009,GILT,14)
                m.sweep(cubic(q-X*.032-Z*.066,q-X*.057-Z*.066-Y*.053,
                              q-X*.057+Z*.066-Y*.053,q-X*.032+Z*.066,18),unit(X-.45*Y),
                              .012,.012,BRASS,True,10)
        # Service pipes behind the pedals with ferrules and recessed tread bars.
        for j in range(2):
            a=.133*X+s*(.28+.057*j)*Z-.542*Y
            m.rod(a,a+Y*.476,.013,BRONZE if j else STEEL,14)
            for y in [.08,.36,.40]:
                m.rod(a+Y*y,a+Y*(y+.022),.019,BRASS)
        foot=.011*X-.522*Y+s*.160*Z
        m.beam(foot-.058*Y,foot,.071,.070,COAL,X,.008)
        tilt=unit(X+.46*Y)
        n=np.cross(Z,tilt)
        slab(m,foot,Z,tilt,.132,.201,.017,.020,STEEL)
        for k in range(-4,5):
            q=foot+n*.018+k*.02*tilt
            m.rod(q-Z*.055,q+Z*.055,.006,RUBBER)
    slab(m,X*.172-.33*Y,Z,Y,.82,.491,.015,.035,COAL)
    for i in range(15):
        q=.154*X-.334*Y+Z*(i-7)*.028
        m.rod(q-.149*Y,q+.149*Y,.009,STEEL)


def chair():
    m=Mesh()
    # Low sprung jump seat ahead of the original gangway.
    c=-.402*X-.584*Y
    m.turned(c,Y,[(0,.123),(.012,.127),(.025,.105),(.037,.078),(.159,.064)],COAL,36)
    m.turned(c,Y,[(.155,.069),(.170,.069),(.177,.05)],BRASS,32)
    m.rod(c+.176*Y,c+.281*Y,.045,NICKEL,24)
    for h in np.arange(.184,.262,.013):
        torus(m,c+Y*h,Y,.05,.006,INK,24,6)
    p=c+.265*Y
    slab(m,p,Z,X,.383,.257,.039,.06,WALNUT,.008)
    def pillow(center,u,v,w,h,thick):
        n=np.cross(u,v)
        rings=[center+n*(t*thick)+rounded(u,v,w*k,h*k,.070*k,9)
               for t,k in [(0,.876),(.11,.969),(.31,1),(.66,.995),(.89,.947),(1,.81),(1.04,.53)]]
        m.loft(rings,HIDE,smooth=True)
        trim(m,center+n*.76*thick,u,v,w*.984,h*.984,.068,.006,WELT)
        trim(m,center+n*.18*thick,u,v,w*.987,h*.987,.068,.005,BURL)
        for j in range(-13,14):
            pos=center+n*.846*thick+u*(j*.011)-v*(h*.479)
            m.rod(pos-u*.003,pos+u*.003,.0009,THREAD,5)
    pillow(p+.036*Y,Z,X,.412,.267,.095)
    rear=p-.120*X+.285*Y
    tilt=unit(Y-.064*X)
    slab(m,rear,Z,tilt,.387,.212,.019,.065,WALNUT,.005)
    pillow(rear+.003*X,Z,-tilt,.385,.207,.062)
    for s in (-1,1):
        q=p-.14*X+s*.129*Z
        m.beam(q,q+.335*Y,.025,.015,BRONZE,Z,.005)
        m.rod(q+s*.055*Z,q-s*.027*Z,.023,COAL,16)
        screw(m,q+s*.055*Z,s*Z,.011)
        for h in [.237,.324]: screw(m,q+h*Y-.008*X,-X,.008)
    trim(m,rear-.025*X,Z,Y,.349,.17,.054,.004,BRASS)
    return m

def window(m,art):
    # A narrow central raceway behind the clock and short textile sun blinds.
    slab(m,.219*X+Y*.768,Z,Y,.111,1.211,.021,.025,FOREST)
    for s in [-1,1]:
        p=.194*X+Z*s*.049
        m.rod(p+.224*Y,p+1.369*Y,.006,BRASS,12)
        for h in [.351,.536,.986,1.22,1.339]:
            screw(m,p+h*Y-.006*X,-X,.005)
        q=.137*X+1.291*Y+s*.379*Z
        m.rod(q-.322*Z,q+.322*Z,.031,('987047',.0,.81),32)
        slab(m,q+.009*X-.068*Y,Z,Y,.589,.086,.007,.003,('af8a5c',.0,.85))
        for j in [-1,1]:
            t=q+j*.31*Z
            slab(m,t-.016*Z,Z,X,.036,.086,.053,.009,BRONZE)
            m.rod(t-Z*.022,t+Z*.022,.036,BRASS,24)
            screw(m,t+j*Z*.022,j*Z,.011)
        for h,mat,r in [(-.111,BRASS,.009),(-.096,FOREST,.0025)]:
            m.rod(q+h*Y-.302*Z,q+h*Y+.302*Z,r,mat,18)
        pull=q-.111*Y+s*.214*Z
        m.rod(pull,pull-.086*Y,.002,THREAD)
        m.turned(pull-.087*Y,-Y,[(-.01,.005),(0,.007),(.012,.011),(.018,.008)],BRASS,14)
        # Hinges and kneebraces sit on the blue jambs outside the sightline.
        c=.132*X+s*.692*Z+.007*Y
        m.turned(c,Y,[(0,.036),(.006,.036),(.012,.029),(.023,.024),(.026,.017)],BRASS,26)
        m.rod(c,c+1.316*Y,.014,BRONZE,16)
        for h in [.153,.367,.738,1.11,1.225]:
            t=c+Y*h
            m.rod(t,t+Y*.033,.020,BRASS,16)
            m.beam(t+.015*Y,t+.015*Y+.091*X,.026,.033,FOREST,Z,.004)
        # Throat gasket seals the original seam under the lower glazing bead.
        frame=.176*X+s*.377*Z+.780*Y
        trim(m,frame,Z,Y,.650,.974,.097,.023,COAL)
        trim(m,frame-X*.004,Z,Y,.669,.998,.105,.009,BRONZE)
    m.turned(W,-X,[(-.030,.081),(.001,.082),(.004,.078)],BRONZE,64)
    dial(m,art,W+.003*(-X),.065,'watch',-X,Y)
    for sign in [-1,1]:
        q=W+sign*.095*Y
        m.pin(q,-X,.009,BRASS,16)
    p=.112*X+1.423*Y
    slab(m,p,Z,Y,1.348,.141,.036,.043,WALNUT)
    trim(m,p-.037*X,Z,Y,1.312,.119,.032,.004,GILT)
    art.insert('crest',p-.0376*X,.471*Z,.099*Y)
    for s in [-1,1]:
        for j in range(4):
            q=p+s*.441*Z+(j-1.5)*.022*Y-.038*X
            slab(m,q,Z,Y,.297,.017,.005,.007,COAL)
            m.rod(q-Z*.143-.006*X,q+Z*.143-.006*X,.004,BRONZE)

    # Recessed brass equipment grille and crew badge flanking the original door.
    for s in [-1,1]:
        c=-.611*X+s*.793*Z+.478*Y
        slab(m,c,Z,Y,.466,.525,.014,.039,BRONZE)
        slab(m,c-.014*X,Z,Y,.450,.509,.008,.036,FOREST)
        trim(m,c-.023*X,Z,Y,.429,.486,.034,.003,GILT)
        if s>0:
            art.insert('badge',c-.023*X,.372*Z,.116*Y)
            for j in [-1,1]:
                for k in range(3):
                    p=c-.024*X+j*(.118+.030*k)*Y
                    m.rod(p-.145*Z,p+.145*Z,.004,BRONZE)
        else:
            for i in range(-5,6):
                p=c-.024*X+i*.036*Y
                slab(m,p,Z,Y,.356,.026,.005,.010,COAL)
                m.rod(p-.174*Z-.010*X+.009*Y,p+.174*Z-.010*X+.009*Y,.007,BRONZE)
        for z in [-1,1]:
            for h in [-1,1]:
                screw(m,c-.023*X+z*.19*Z+h*.22*Y,-X,.009)


def main():
    kit=Kit()
    art=Print()
    def put(name,m,point=np.zeros(3)):
        kit.place(kit.template(name,m),O+point)
    body=Mesh()
    cabinetry(body)
    instruments(body,art)
    paperwork(body,art)
    worklight(body)
    wheel=brake(body,art)
    lever=throttle(body,art)
    put('Desk',body)
    upper=Mesh()
    window(upper,art)
    put('Trim',upper)
    put('Seat',chair())
    put('Valve',wheel,VALVE+.151*Y)
    put('Throttle',lever,GATE+.052*Y)
    for name,offset,material in [('Air',-1,RED),('Amps',1,AMBER)]:
        put(name,hand(.083,material),D+offset*.221*Z-.023*U+.045*N)
    put('Speed',hand(.111,RED),D+.061*N)
    for name,h,length,material in [('Hour',.024,.49,INK),('Minute',.027,.72,COAL),('Tick',.030,.78,RED)]:
        put(name,hand(.065,material,Y,length),W-(h+.003)*X)
    art.export(kit)
    kit.save('cab')


if __name__ == '__main__':
    main()
