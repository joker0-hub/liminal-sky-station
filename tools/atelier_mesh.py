"""Small offline mesh builder for v048 attachments. Metres, Y up, glTF 2.0.
UV0 stores surface parameters. COLOR_0 is linear base colour. Each template
has one indexed surface and is shared between nodes in the exported scene.
"""
from pathlib import Path
import json
import struct
import numpy as np

X, Y, Z = np.eye(3)
ROOT = Path(__file__).resolve().parents[1]
# sRGB, metalness, roughness
INK = ("172434", .32, .54)
BLUE = ("304765", .52, .43)
STEEL = ("506681", .63, .36)
BRONZE = ("986134", .66, .41)
BRASS = ("d59952", .69, .32)
GILT = ("ebbd70", .66, .29)
RUBBER = ("241E21", .06, .75)


def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)


def plane(axis, hint=None):
    z = unit(np.array(axis))
    if hint is None:
        hint = X if abs(z[0]) < .96 else Z
    v = unit(np.cross(z, hint))
    return np.cross(v, z), v


def cubic(a, b, c, d, steps=12):
    t = np.linspace(0, 1, steps + 1)[:, None]
    return (1-t)**3*a + 3*t*(1-t)**2*b + 3*t*t*(1-t)*c + t**3*d


class Mesh:
    def __init__(self):
        self.parts = []

    def add(self, points, indices, finish, normals=None):
        v = np.reshape(points, (-1, 3))
        idx = np.reshape(indices, (-1, 3))
        if normals is None:
            v = v[idx].reshape(-1, 3)
            idx = np.arange(len(v)).reshape(-1, 3)
            normals = np.repeat(unit(np.cross(v[1::3]-v[::3], v[2::3]-v[::3])), 3, axis=0)
        self.parts.append((v, np.reshape(normals, (-1, 3)), idx, finish))

    def loft(self, rings, finish, smooth=False, caps=True, normals=None):
        rings = np.asarray(rings)
        rows, k, _ = rings.shape
        a = np.arange((rows-1)*k)
        b = a + 1 - (a % k == k-1)*k
        idx = np.stack([a, b, a+k, b, b+k, a+k], 1).reshape(-1, 3)
        if smooth and normals is None:
            tangent = np.roll(rings, -1, 1) - np.roll(rings, 1, 1)
            normals = unit(np.cross(tangent, np.gradient(rings, axis=0)))
        self.add(rings, idx, finish, normals)
        if caps:
            fan = np.array([(0, i, i+1) for i in range(1, k-1)])
            self.add(rings[0], fan[:, ::-1], finish)
            self.add(rings[-1], fan, finish)

    def turned(self, origin, axis, profile, finish, sides=12, smooth=True, caps=True):
        u, v = plane(axis)
        phi = np.arange(sides) * (2*np.pi/sides) + np.pi/sides
        radial = np.cos(phi[:, None])*u + np.sin(phi[:, None])*v
        rings = [origin + h*axis + r*radial for h, r in profile]
        if not smooth:
            self.loft(rings, finish, caps=caps)
            return
        # Keep machined shoulders sharp while smoothing around the circumference.
        for i, (p, q) in enumerate(zip(rings, rings[1:])):
            dh, dr = np.subtract(profile[i+1], profile[i])
            n = unit(dh*radial - dr*axis)
            self.loft([p, q], finish, caps=False, normals=np.stack([n, n]))
        if caps:
            fan = np.array([(0, i, i+1) for i in range(1, sides-1)])
            self.add(rings[0], fan[:, ::-1], finish)
            self.add(rings[-1], fan, finish)

    def pin(self, pos, axis, radius, finish=BRASS, sides=10):
        self.turned(pos, axis, [(-.12*radius,radius),(.25*radius,.97*radius),
                                (.55*radius,.66*radius),(.64*radius,.32*radius)], finish, sides, caps=False)
        u,v = plane(axis)
        self.add([pos+.64*radius*axis+.32*radius*(u*np.cos(t)+v*np.sin(t))
                  for t in (np.arange(sides)+.5)*np.pi*2/sides],
                 [(0,j,j+1) for j in range(1,sides-1)],finish)

    def rod(self, a, b, r, finish, sides=10):
        self.turned(a, unit(b-a), [(0, r), (np.linalg.norm(b-a), r)], finish, sides)

    def beam(self, a, b, width, height, finish, hint=None, bevel=0):
        u, v = plane(b-a, hint)
        w, h = width/2, height/2
        c = min(bevel, .8*w, .8*h)
        corners = [(-w,-h),(w,-h),(w,h),(-w,h)] if c <= 0 else [
            (-w+c,-h),(w-c,-h),(w,-h+c),(w,h-c),(w-c,h),(-w+c,h),(-w,h-c),(-w,-h+c)]
        contour = np.array([i*u+j*v for i,j in corners])
        self.loft([a+contour, b+contour], finish)

    def sweep(self, points, normal, width, depth, finish, round_section=False, sides=8):
        path = np.array(points)
        right = unit(np.cross(normal, np.gradient(path, axis=0)))
        if round_section:
            a = np.arange(sides) * (np.pi*2/sides)
            section = np.array([np.cos(a), np.sin(a)]).T
        else:
            section = np.array([(-1,-1),(1,-1),(1,1),(-1,1)])
        w = np.broadcast_to(width, (len(path),))[:,None,None]
        rings = path[:,None,:] + .5*w*section[None,:,0:1]*right[:,None,:] + .5*depth*section[None,:,1:]*normal
        self.loft(rings, finish, smooth=round_section)


class Kit:
    def __init__(self):
        self.data = bytearray()
        self.doc = {"asset":{"version":"2.0","generator":"LIMINAL v048 atelier"},
                    "scene":0, "scenes":[{"nodes":[]}], "nodes":[], "meshes":[],
                    "bufferViews":[], "accessors":[]}

    def accessor(self, data, indices=False):
        data = np.ascontiguousarray(data.astype('<u4' if indices else '<f4'))
        self.doc["bufferViews"].append(dict(buffer=0, byteOffset=len(self.data), byteLength=data.nbytes))
        self.data.extend(data.tobytes())
        a = dict(bufferView=len(self.doc["bufferViews"])-1, componentType=5125 if indices else 5126,
                 count=len(data), type="SCALAR" if indices else f"VEC{data.shape[1]}")
        if not indices:
            a.update(min=data.min(0).tolist(), max=data.max(0).tolist())
        self.doc["accessors"].append(a)
        return len(self.doc["accessors"])-1

    def template(self, name, mesh):
        offsets = np.cumsum([0]+[len(v) for v, *_ in mesh.parts])
        pos, normals, faces, finish = zip(*mesh.parts)
        ids = np.concatenate([f+o for f,o in zip(faces,offsets)])
        rgb = np.array([list(bytes.fromhex(c)) for c,_,_ in finish])/255.
        rgb = np.where(rgb <= .04045, rgb/12.92, ((rgb+.055)/1.055)**2.4)
        properties = np.array([(m,r) for _,m,r in finish])
        packed = np.column_stack([np.vstack(pos),np.vstack(normals),
                                  np.repeat(np.c_[rgb,properties], np.diff(offsets), axis=0)])
        assert np.isfinite(packed).all()
        data, lut = np.unique(packed.round(6).astype('<f4'),axis=0,return_inverse=True)
        ids = lut.ravel()[ids]
        a,b,c = data[ids,:3].transpose(1,0,2)
        ids = ids[np.linalg.norm(np.cross(b-a,c-a),axis=1)>1e-10]
        attrs = {key:self.accessor(block) for key,block in (
            ("POSITION",data[:,:3]),("NORMAL",data[:,3:6]),("COLOR_0",data[:,6:9]),("TEXCOORD_0",data[:,9:11]))}
        self.doc["meshes"].append(dict(name=name,primitives=[dict(attributes=attrs,indices=self.accessor(ids.ravel(),True))]))
        print(f'{name}: {len(ids)} triangles')
        return len(self.doc["meshes"])-1

    def place(self, mesh, location, yaw=0, scale=None):
        nodes = self.doc["nodes"]
        self.doc["scenes"][0]["nodes"].append(len(nodes))
        nodes.append(dict(name=self.doc["meshes"][mesh]["name"]+f"_{len(nodes):03d}", mesh=mesh,
                          translation=list(location), rotation=[0.,np.sin(yaw/2),0.,np.cos(yaw/2)]))

        if scale is not None:
            nodes[-1]["scale"] = list(scale)

    def save(self, name):
        self.doc["buffers"] = [{"byteLength":len(self.data)}]
        header = json.dumps(self.doc,separators=(',',':')).encode()
        header += b' '*(-len(header)%4)
        path = ROOT/'assets'/'detail'/f"{name}.glb"
        path.parent.mkdir(exist_ok=True)
        with path.open("wb") as f:
            f.write(struct.pack("<4sIII4s", b"glTF", 2, 28+len(header)+len(self.data), len(header), b"JSON"))
            f.write(header)
            f.write(struct.pack("<I4s",len(self.data),b"BIN\0"))
            f.write(self.data)
        print(path.name, path.stat().st_size, 'bytes,', len(self.doc["nodes"]), 'instances')


# Single-stroke face for the small painted numerals on the dials and row signs.
DIGITS = {
    "0": [(3,0),(1,0),(0,1),(0,5),(1,6),(3,6),(4,5),(4,1),(3,0)],
    "1": [(1,5),(2,6),(2,0)],
    "2": [(0,5),(1,6),(3,6),(4,5),(4,4),(0,0),(4,0)],
    "3": [(0,6),(4,6),(2,3),(3,3),(4,2),(4,1),(3,0),(0,0)],
    "4": [(3,0),(3,6),(0,2),(4,2)],
    "5": [(4,6),(0,6),(0,3),(3,3),(4,2),(4,1),(3,0),(0,0)],
    "6": [(4,6),(2,6),(0,4),(0,1),(1,0),(3,0),(4,1),(4,2),(3,3),(0,3)],
    "7": [(0,6),(4,6),(1,0)],
    "8": [(1,3),(0,4),(0,5),(1,6),(3,6),(4,5),(4,4),(3,3),(1,3),(0,2),
          (0,1),(1,0),(3,0),(4,1),(4,2),(3,3)],
    "9": [(0,0),(2,0),(4,2),(4,5),(3,6),(1,6),(0,5),(0,4),(1,3),(4,3)],
}


def number(m, p, value, right, up, height, finish):
    n = np.cross(right, up)
    for i,char in enumerate(value):
        centre = p + right*height*(i-(len(value)-1)/2)
        curve = [centre + (right*(x-2)+up*(y-3))*height/6 for x,y in DIGITS[char]]
        for a,b in zip(curve, curve[1:]):
            along = unit(b-a)
            w = np.cross(n,along)*height*.086
            a = a-along*height*.042
            b = b+along*height*.042
            m.add([a-w,b-w,b+w,a+w],[(0,1,2),(0,2,3)],finish)
