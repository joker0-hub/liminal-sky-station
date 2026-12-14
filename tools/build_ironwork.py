"""Generate the v048 station's removable castings, bridge fittings and glazing bars.
The attachment coordinates correspond to the unmodified station-v048.glb in metres.
"""
from atelier_mesh import (np, X, Y, Z, BLUE, INK, STEEL, BRONZE, BRASS, GILT, RUBBER,
                          Mesh, Kit, unit, plane, cubic)


def compass(mesh, centre, front, r):
    """Eight pointed relief, repeating the existing station and train emblem."""
    u,v = plane(front)
    ring = []
    for i in range(16):
        angle = i*np.pi/8
        scale = .23 if i%2 else (.58 if i%4 else 1.)
        ring.append(centre + r*scale*(np.cos(angle)*u + np.sin(angle)*v))
    for i, a in enumerate(ring):
        mesh.add([a,ring[(i+1)%16],centre+front*r*.19],[(0,1,2)],GILT if i%2 else BRONZE)
    mesh.pin(centre+front*r*.15,front,r*.135,BRASS)


def foot():
    m = Mesh()
    base = np.zeros(3)
    # Small chamfered anchor plate just above the seam at 10.512.
    for y0,y1,x,z,finish in [(.001,.013,.487,.514,INK),(.013,.039,.478,.505,STEEL),
                              (.039,.045,.462,.489,BLUE),(.046,.069,.401,.431,INK),
                              (.072,.084,.388,.418,BRONZE)]:
        m.beam(base+Y*y0,base+Y*y1,x,z,finish,X,.023)
    for sx in [-1,1]:
        for sz in [-1,1]:
            p = sx*X*.201+sz*Z*.216+.044*Y
            m.turned(p,Y,[(0,.028),(.008,.028),(.010,.025)],BRONZE,16)
            m.turned(p,Y,[(.009,.019),(.012,.022),(.031,.022),(.035,.018)],STEEL,6,False)
            m.turned(p,Y,[(.034,.012),(.042,.012),(.044,.010)],BRASS,12)
    for direction in [X,-X,Z,-Z]:
        z = .1475 if direction[0] else .1625
        u = np.cross(Y,direction)
        centre = .221*Y + (z-.002)*direction
        m.beam(centre,centre+.009*direction,.226,.068,INK,u,.013)
        m.beam(centre+.009*direction,centre+.012*direction,.207,.053,STEEL,u,.012)
        m.beam(centre+.012*direction,centre+.013*direction,.199,.043,BLUE,u,.010)
        for sign in [-1,1]:
            m.pin(centre+sign*.085*u+.013*direction,direction,.0075,BRASS)
            m.beam(centre+sign*.022*u+.014*direction,centre+sign*.062*u+.014*direction,
                   .003,.003,BRONZE,Y)
        compass(m,centre+.0135*direction,direction,.018)
    return m


def capital():
    m = Mesh()
    # Local origin is the top of the pillar. Fit both sides of the existing cantilever.
    for sign in [-1,1]:
        x = X*sign
        p = lambda a,b: a*x + b*Y
        path = cubic(p(.109,-.586),p(.194,-.29),p(.417,-.128),p(.618,-.048),18)
        m.sweep(path,Z,.043,.071,BLUE)
        m.sweep(path,Z,.016,.075,BRONZE)
        for front in [-Z,Z]:
            m.sweep(path+front*.0385,Z,.006,.004,BRASS)
        m.beam(p(.105,-.593),p(.146,-.593),.159,.156,STEEL,Z,.012)
        m.beam(p(.145,-.593),p(.151,-.593),.135,.146,BLUE,Z,.012)
        for dz in [-.051,.051]:
            m.pin(p(.151,-.625)+Z*dz,x,.011)
        m.beam(p(.204,-.071),p(.621,-.071),.133,.045,BLUE,Z,.006)
        for r in (.248,.382,.559):
            for dz in [-.048,.048]:
                m.pin(p(r,-.093)+Z*dz,-Y,.012,BRONZE)
        # Rolled scroll terminates in a turned, pinned boss.
        spiral = cubic(p(.337,-.214),p(.535,-.093),p(.29,-.077),p(.274,-.134),12)
        curl = cubic(spiral[-1],p(.25,-.217),p(.351,-.215),p(.341,-.16),10)
        m.sweep(np.vstack([spiral,curl[1:]]),Z,.019,.046,BRONZE)
        for side in [-Z,Z]:
            m.pin(curl[-1]+side*.02,side,.013,BRASS)
        m.rod(curl[-1]-.024*Z,curl[-1]+.024*Z,.017,STEEL)
        # Connect the upright and the curved brace where the old leaf flares out.
        m.sweep(cubic(p(.15,-.55),p(.26,-.438),p(.106,-.422),p(.158,-.302)),Z,.024,.046,BLUE)
        for t in [0,1]:
            m.pin(path[4+9*t]+.037*Z,Z,.01,BRASS)
            m.pin(path[4+9*t]-.037*Z,-Z,.01,BRASS)
    for front in [Z,-Z]:
        # Slim fluted fan embossed above the existing brass belt.
        origin = front*.156 - .703*Y
        m.turned(origin,front,[(0,.067),(.007,.065),(.010,.061)],BRONZE,32)
        m.turned(origin,front,[(.010,.058),(.014,.054)],INK,32)
        compass(m,origin+.014*front,front,.046)
        for sy in [-1,1]:
            for sx in [-1,1]:
                d = sx*X
                pts = cubic(origin+sy*.064*Y,origin+d*.063+sy*.086*Y,
                            origin+d*.041+sy*.121*Y,origin+sy*.15*Y,10)
                m.sweep(pts+front*.003,Z,.007,.008,BRONZE,True,6)
            m.pin(origin+sy*.15*Y,front,.007,GILT)
        m.beam(front*.205-.082*Y,front*.212-.082*Y,.376,.045,BLUE,X,.008)
        for dx in [-.158,.158]:
            m.pin(front*.212-.082*Y+X*dx,front,.011,BRASS)
    return m


def splice():
    """Diagonal straps, central clevis and turnbuckles under the deck."""
    m = Mesh()
    for sign in [-1,1]:
        start = -X*1.740588 - Z*1.345*sign
        end = -start
        axis = unit(end-start)
        for direction in [-1,1]:
            d = axis*direction
            m.rod(d*.08,d*2.164,.024,STEEL,10)
            m.turned(d*.58,d,[(0,.035),(.033,.052),(.068,.052),(.078,.038),(.30,.038),
                             (.31,.052),(.345,.052),(.377,.035)],('695143',.63,.44),8,False)
            m.rod(d*.078,d*.236,.042,BLUE)
            m.beam(d*1.797,d*2.2,.11,.059,BLUE,Y,.012)
            m.pin(d*2.009-.052*Y,-Y,.027,BRASS)
    m.turned(-Y*.065,Y,[(0,.111),(.031,.127),(.096,.127),(.12,.109)],BLUE,8,False)
    m.turned(-Y*.066,-Y,[(0,.092),(.012,.086)],BRONZE,16)
    m.turned(-Y*.078,-Y,[(0,.047),(.036,.047),(.043,.04)],STEEL,6,False)
    return m


def bearing():
    m = Mesh()
    m.beam(-Y*.123,Y*.003,.49,.41,BLUE,X,.046)
    m.beam(-Y*.147,-Y*.119,.47,.39,STEEL,X,.04)
    for dx in [-.17,.17]:
        for dz in [-.123,.123]:
            m.pin(X*dx+Z*dz-Y*.147,-Y,.029,BRONZE)
    return m


def pier():
    m = Mesh()
    for sign in [-1,1]:
        x = sign*X
        # A layered, tapered gusset follows the shaft, under the springing of the arch.
        path = [x*.175-Y*1.48,x*.175-Y*.26,x*.236-Y*.072]
        m.sweep(path,Z,.055,.040,STEEL)
        for dz in np.linspace(.28,1.39,7):
            m.pin(x*.175-Y*dz+Z*.021,Z,.023,BRONZE,8)
        branch = cubic(x*.175-Y*1.37,x*.218-Y*.78,x*.516-Y*.415,x*.94-Y*.34,14)
        m.sweep(branch,Z,.061,.05,BLUE)
        m.sweep(branch+.025*Z,Z,.014,.009,BRONZE)
        m.pin(branch[-1]+Z*.027,Z,.034,BRASS)
    m.beam(Y*-.22+Z*.001,Y*-.22+Z*.061,.54,.20,BLUE,X,.025)
    m.beam(Y*-.22+Z*.061,Y*-.22+Z*.078,.491,.166,STEEL,X,.022)
    m.turned(-.61*Y-Z*.03,Z,[(0,.179),(.070,.18),(.091,.164)],BRONZE,32)
    m.turned(-.61*Y+.06*Z,Z,[(0,.152),(.016,.147)],INK,32)
    compass(m,-.61*Y+.077*Z,Z,.131)
    for sx in [-.188,.188]:
        m.pin(sx*X-Y*.22+Z*.079,Z,.031,BRASS)
    return m



def suspended_walk(length):
    """One narrow inspection walk behind the wall-side arch, below the tie plates."""
    m = Mesh()
    left, right = -X*length/2, X*length/2
    for side in [-1,1]:
        edge = side*Z*.407
        a, b = left+edge, right+edge
        m.beam(a-Y*.072,b-Y*.072,.067,.125,BLUE,Z,.007)
        m.beam(a-Y*.131,b-Y*.131,.084,.015,STEEL,Z)
        m.rod(a+Y*.54,b+Y*.54,.014,INK,6)
        m.rod(a+Y*1.022,b+Y*1.022,.021,STEEL,8)
        m.rod(edge-Y*.08,edge+Y*1.027,.021,BLUE,8)
        for dx in [-.82,.82]:
            m.beam(edge+X*dx-Y*.08,edge+X*dx+Y*1.023,.026,.025,BLUE)
        # Slung from two neighbouring transverse girders. Each end fits within its web.
        for p in [a+X*.072,b-X*.072]:
            m.beam(p-Y*.125,p+Y*2.053,.037,.055,BLUE,X,.004)
            m.beam(p+Y*1.99,p+Y*2.06,.125,.13,STEEL,X,.01)
            m.pin(p+side*Z*.027-Y*.073,side*Z,.023,BRONZE,8)
            m.rod(p+Y*1.64,p+Y*2.03+side*Z*.318,.019,STEEL,8)
    for i in range(24):
        dx = left+X*length*(i+.5)/24
        m.beam(dx-.425*Z,dx+.425*Z,.115,.044,STEEL if i%3 else BLUE,X)
    return m


def conduit(length):
    m = Mesh()
    for z,r in [(0,.061),(.181,.038)]:
        a,b = Z*z-X*length/2,Z*z+X*length/2
        m.rod(a,b,r,STEEL,12)
        m.rod(a+X*.09,a+X*.178,r+.013,INK,12)
        m.rod(a+X*.126,a+X*.144,r+.016,BRONZE,12)
    here = -X*(length/2-.134)
    m.beam(here-.118*Z-.079*Y,here+.254*Z-.079*Y,.058,.03,BLUE,X,.005)
    for z in [-.094,.244]:
        p = here+Z*z
        m.rod(p-.10*Y,p+.36*Y,.015,BLUE,8)
        m.pin(p-.098*Y,-Y,.019,BRONZE,6)
    return m


def glazing_bar(width, rise, longitudinal):
    """Seal the 50 mm butt joints between original glass panels on the ellipse."""
    m = Mesh()
    angle = np.linspace(0,np.pi,65)[:,None]
    span = Z if longitudinal else X
    normal = X if longitudinal else Z
    path = width*np.cos(angle)*span + rise*np.sin(angle)*Y
    out = unit(np.cos(angle)*span/width + np.sin(angle)*Y/rise)
    m.sweep(path,normal,.027,.068,INK)
    m.sweep(path+out*.019,normal,.021,.061,STEEL)
    m.sweep(path-out*.019,normal,.019,.059,BLUE)
    m.sweep(path-out*.030,normal,.006,.014,BRONZE)
    for k in range(4,64,8):
        m.beam(path[k]-.034*out[k],path[k]+.037*out[k],.088,.117,BRONZE,normal,.008)
        m.pin(path[k]-.034*out[k],-out[k],.012,BRASS,8)
        m.pin(path[k]+.037*out[k],out[k],.012,BRASS,8)
    return m


def gutter(length):
    m = Mesh()
    # Half-round eaves channel with folded lip, clamped to the rail on both sides.
    a = np.linspace(np.pi,2*np.pi,15)[:,None]
    ring = .097*(Z*np.cos(a)+Y*np.sin(a))
    m.sweep(ring,X,.011,length,BLUE)
    for z in [-.097,.097]:
        m.rod(Z*z-X*(length*.5),Z*z+X*(length*.5),.013,BRASS,10)
    for x in np.linspace(-length*.5+.11,length*.5-.11,round(length/1.2)+1):
        m.sweep(ring*1.10+X*x,X,.012,.037,BRONZE)
        m.beam(X*x-Z*.171-.045*Y,X*x-Z*.09-.045*Y,.04,.085,BLUE,X,.005)
    return m


def drain(height):
    m = Mesh()
    # Rain leader on the exterior of the station wall, clear of benches and lamps.
    m.rod(Y*.064,Y*(height-.139),.047,STEEL,16)
    m.turned(Y*height,-Y,[(0,.082),(.025,.089),(.050,.089),(.14,.055),(.17,.055)],BRONZE,18)
    m.turned(np.zeros(3),Y,[(0,.105),(.048,.105),(.057,.080),(.19,.066),(.23,.052)],BLUE,14)
    for h in [.20,.95,height-.49]:
        m.turned(Y*h,Y,[(-.031,.05),(-.027,.064),(.023,.064),(.031,.051)],BRONZE,16)
        m.beam(Y*h+Z*.042,Y*h+Z*.342,.054,.044,BLUE,X,.004)
        m.rod(Y*h+Z*.33,Y*h+Z*.376,.082,STEEL,14)
    return m


def skylight(length, rise):
    """Raised copper-soffit louvres above a pair of existing upper roof panes."""
    m = Mesh()
    # Locate the side rails directly on the ellipse, below the crest.
    for sign in [-1,1]:
        z = sign*.382
        foot_y = rise*(np.sqrt(1-(z/3.60)**2)-1)
        m.beam(-X*length/2+Z*z+Y*foot_y,X*length/2+Z*z+Y*foot_y,.057,.081,BLUE,Y,.005)
        for j in range(3):
            y = .033+.043*j
            m.beam(-X*length/2+Z*z+Y*y,X*length/2+Z*z+Y*y,.064,.016,STEEL,
                   unit(sign*Z-.48*Y),.004)
        for x in [-length/2,0,length/2]:
            m.beam(X*x+Z*z+Y*foot_y,X*x+Z*z+Y*.163,.042,.074,BRONZE,X,.008)
        pitch = unit(sign*Z-.22*Y)
        m.beam(-X*(length/2+.05)+Y*.194+Z*z*.59,X*(length/2+.05)+Y*.194+Z*z*.59,
               .484,.032,BLUE,pitch,.007)
        m.rod(-X*(length/2+.05)+Y*.144+Z*sign*.46,X*(length/2+.05)+Y*.144+Z*sign*.46,.012,BRASS)
    for sign in [-1,1]:
        x = sign*length/2
        m.beam(X*x-.016*Y,X*x+.146*Y,.04,.78,BLUE,X)
        m.add([X*x+Y*.14-Z*.42,X*x+Y*.14+Z*.42,X*x+Y*.244],
              [(0,1,2),(0,2,1)],BLUE)
        compass(m,X*(x+.021*sign)+Y*.10,sign*X,.069)
    m.rod(-X*(length/2+.05)+Y*.242,X*(length/2+.05)+Y*.242,.022,BRONZE,12)
    return m


def main():
    kit = Kit()
    base = kit.template("Shoe",foot())
    cap = kit.template("Corbel",capital())
    for x in [-14,-8.5,-3,.85,4.7,8.55,12.4,24.6,28.36,32.12,34,37.5]:
        for z in [2.4,-4.15]:
            if z < 0 and x in [12.4,24.6]:
                continue  # Original clock hall compound columns have a different section.
            kit.place(base,[x,10.512,z])
            if x not in [-14,37.5]:
                kit.place(cap,[x,12.495 if x < -3 else 13.095,z])
    # Build identical fittings only once for each set of repeated rib profiles.
    ribs = {}
    for i,(x0,x1,bays,spring,rise) in enumerate([
        (-14,-3,12,12.65,1.05), (-3,12.4,16,13.25,2.65),
        (24.6,34,10,13.25,2.65), (34,37.5,4,12.92,1.35)
    ]):
        if rise not in ribs:
            ribs[rise] = kit.template("Glazing"+str(i),glazing_bar(3.60,rise,True))
        for x in np.linspace(x0,x1,bays+1)[1::2]:
            kit.place(ribs[rise],[x,spring,-.875])
        channel = kit.template("Gutter"+str(i),gutter(x1-x0))
        centre = (x0+x1)*.5
        kit.place(channel,[centre,spring+.046,2.931])
        kit.place(channel,[centre,spring+.046,-4.681],np.pi)
        if i in [0,1,2]:
            vent = kit.template("Vent"+str(i),skylight((x1-x0)/bays*1.34,rise))
            for k in ([1,5,9] if i==0 else [3,7,11,15] if i==1 else [1,5,9]):
                kit.place(vent,[x0+(x1-x0)*k/bays,spring+rise,-.875])
    for i,(height,positions) in enumerate([(12.65,[-8.5]),(13.25,[.85,8.55,28.36,32.12])]):
        pipe = kit.template("Downpipe"+str(i),drain(height-10.512-.04))
        for x in positions:
            kit.place(pipe,[x,10.512,-4.681])
    dome = kit.template("Crown",glazing_bar(6.11,6.11,False))
    for z in [-3.679,-2.944,-2.117,-1.382,-.555,.18,1.007,1.742,2.569]:
        kit.place(dome,[18.5,13.28,z])
    plate = kit.template("Bearing",bearing())
    brace = kit.template("Tie",splice())
    shoe = kit.template("Pier",pier())
    centres = np.linspace(-59.18,59.18,35)
    walk = kit.template("Walk",suspended_walk(centres[1]-centres[0]))
    run = kit.template("Leader",conduit(centres[1]-centres[0]))
    for i,x in enumerate(centres):
        for z in [-4.83,-2.14,.55,3.24,5.93]:
            kit.place(plate,[x,9.47,z])
        if i%2==0:
            kit.place(shoe,[x,9.46,6.16])
            kit.place(shoe,[x,9.46,-5.06],np.pi)
        if i < len(centres)-1:
            mid = (x+centres[i+1])*.5
            kit.place(walk,[mid,7.427,-2.14])
            kit.place(run,[mid,9.139,3.75])
            for z in [-3.485,-.795,1.895,4.585]:
                kit.place(brace,[(x+centres[i+1])*.5,9.385,z])
    kit.save("ironwork")


if __name__ == "__main__":
    main()
