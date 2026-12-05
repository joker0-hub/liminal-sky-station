"""修复 station-v048.glb 中的两类核心几何瑕疵：
1. 桥拱侧墙（穿孔连续腹板）与桥墩拱脚承座等大平面的法线畸变拉扯（消除放射状斜条纹黑斑）。
2. 北侧拱窗窗花（M 形双小弧铁条、拱顶水滴吊坠、小拱/大拱压边钢细框、横窗棂压边条）
   的 Z 轴悬空错位与双弧左右端头短缺断口，使其与铸铁拱框、窗间立柱严丝合缝连接。

运行方式：
    python tools/fix_station_geometry.py
"""

from __future__ import annotations

from collections import deque
import json
import math
from pathlib import Path
import struct
import numpy as np


ROOT = Path(__file__).resolve().parents[1]
STATION_GLB = ROOT / "assets" / "v048" / "station-v048.glb"


def _read_glb(path: Path) -> tuple[dict, bytearray]:
    raw = path.read_bytes()
    if raw[:4] != b"glTF":
        raise ValueError(f"Not a GLB file: {path}")
    json_len, json_type = struct.unpack_from("<II", raw, 12)
    if json_type != 0x4E4F534A:
        raise ValueError("Invalid GLB JSON chunk")
    gltf = json.loads(raw[20 : 20 + json_len].decode("utf-8"))
    bin_off = 20 + json_len
    bin_len, bin_type = struct.unpack_from("<II", raw, bin_off)
    if bin_type != 0x004E4942:
        raise ValueError("Invalid GLB BIN chunk")
    bin_data = bytearray(raw[bin_off + 8 : bin_off + 8 + bin_len])
    return gltf, bin_data


def _write_glb(path: Path, gltf: dict, bin_data: bytearray) -> None:
    gltf["buffers"][0]["byteLength"] = len(bin_data)
    json_bytes = json.dumps(gltf, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    jpad = (-len(json_bytes)) % 4
    if jpad:
        json_bytes += b" " * jpad
    bpad = (-len(bin_data)) % 4
    if bpad:
        bin_data += b"\x00" * bpad
    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_data)
    out = bytearray()
    out += struct.pack("<III", 0x46546C67, 2, total_len)
    out += struct.pack("<II", len(json_bytes), 0x4E4F534A)
    out += json_bytes
    out += struct.pack("<II", len(bin_data), 0x004E4942)
    out += bin_data
    path.write_bytes(out)


def _accessor_view(gltf: dict, bin_data: bytearray, acc_idx: int) -> np.ndarray:
    acc = gltf["accessors"][acc_idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    cnt = acc["count"]
    dt = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}[acc["componentType"]]
    nc = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
    arr = np.frombuffer(bin_data, dtype=dt, count=cnt * nc, offset=off)
    return arr.reshape(cnt, nc) if nc > 1 else arr


def _append_accessor(gltf: dict, bin_data: bytearray, arr: np.ndarray, acc_type: str,
                     comp_type: int, target: int | None = None, calc_minmax: bool = False) -> int:
    # 4 字节对齐
    pad = (-len(bin_data)) % 4
    if pad:
        bin_data.extend(b"\x00" * pad)
    byte_offset = len(bin_data)
    raw_bytes = np.ascontiguousarray(arr).tobytes()
    bin_data.extend(raw_bytes)
    bv = {"buffer": 0, "byteOffset": byte_offset, "byteLength": len(raw_bytes)}
    if target is not None:
        bv["target"] = target
    bv_idx = len(gltf["bufferViews"])
    gltf["bufferViews"].append(bv)

    acc = {
        "bufferView": bv_idx,
        "componentType": comp_type,
        "count": int(arr.shape[0]),
        "type": acc_type,
    }
    if calc_minmax and len(arr) > 0:
        acc["min"] = [float(x) for x in arr.min(axis=0)]
        acc["max"] = [float(x) for x in arr.max(axis=0)]
    acc_idx = len(gltf["accessors"])
    gltf["accessors"].append(acc)
    return acc_idx


def _rebuild_planar_normals(gltf: dict, bin_data: bytearray, prim: dict,
                            angle_deg: float = 28.0, force_z_plane: bool = False,
                            y_limit: float | None = None) -> int:
    """对存在明显法线偏斜的平坦面片拆边并赋予精准几何面法线，同时保留曲面平滑过渡。"""
    if "NORMAL" not in prim["attributes"] or "indices" not in prim:
        return 0

    pos = _accessor_view(gltf, bin_data, prim["attributes"]["POSITION"]).copy()
    nrm = _accessor_view(gltf, bin_data, prim["attributes"]["NORMAL"]).copy()
    idx = _accessor_view(gltf, bin_data, prim["indices"]).ravel().astype(np.int64)
    has_uv = "TEXCOORD_0" in prim["attributes"]
    uv = _accessor_view(gltf, bin_data, prim["attributes"]["TEXCOORD_0"]).copy() if has_uv else None
    has_tan = "TANGENT" in prim["attributes"]
    tan = _accessor_view(gltf, bin_data, prim["attributes"]["TANGENT"]).copy() if has_tan else None

    t0, t1, t2 = idx[0::3], idx[1::3], idx[2::3]
    p0, p1, p2 = pos[t0], pos[t1], pos[t2]
    fn = np.cross(p1 - p0, p2 - p0)
    fl = np.linalg.norm(fn, axis=1)
    area = 0.5 * fl
    fn_u = fn / np.maximum(fl[:, None], 1e-8)

    vn0, vn1, vn2 = nrm[t0], nrm[t1], nrm[t2]
    d0 = np.sum(vn0 * fn_u, axis=1)
    d1 = np.sum(vn1 * fn_u, axis=1)
    d2 = np.sum(vn2 * fn_u, axis=1)
    min_dot = np.minimum(np.minimum(d0, d1), d2)

    cos_thresh = math.cos(math.radians(angle_deg))
    # 需要平坦化的三角形：
    # 1) 如果开启 force_z_plane，则所有朝向 +-Z 的平坦墙面三角形一律使用精准面法线
    # 2) 或者任何面积较大的平坦三角形（>0.0012 m^2），其顶点法线偏离面法线超过阈值
    # 3) 或者面法线几乎完全垂直于某个主轴（轴对齐平面）且法线被倒角拉偏
    axis_aligned = (np.max(np.abs(fn_u), axis=1) > 0.992) & (area > 0.0002) & (min_dot < 0.985)
    skewed_large = (area > 0.0012) & (min_dot < cos_thresh)
    flat_mask = axis_aligned | skewed_large
    if force_z_plane:
        flat_mask |= (np.abs(fn_u[:, 2]) > 0.96) & (area > 1e-6)
    if y_limit is not None:
        tri_y = (p0[:, 1] + p1[:, 1] + p2[:, 1]) / 3.0
        flat_mask &= (tri_y < y_limit)

    fix_tris = np.where(flat_mask)[0]
    if len(fix_tris) == 0:
        return 0

    # 为需要重置法线的三角形复制独立顶点，绝不污染相邻圆弧/倒角顶点的平滑法线
    extra_pos = []
    extra_nrm = []
    extra_uv = []
    extra_tan = []
    new_idx = idx.copy()
    cursor = len(pos)

    for ti in fix_tris:
        fvec = fn_u[ti].astype(np.float32)
        # 如果是几乎纯 +-Z 的墙面，直接锁死到精确 (0, 0, +-1) 消除微浮点抖动
        if abs(fvec[2]) > 0.995:
            fvec = np.array([0.0, 0.0, 1.0 if fvec[2] > 0 else -1.0], dtype=np.float32)
        for corner in range(3):
            vi = int(idx[ti * 3 + corner])
            extra_pos.append(pos[vi])
            extra_nrm.append(fvec)
            if has_uv:
                extra_uv.append(uv[vi])
            if has_tan:
                extra_tan.append(tan[vi])
            new_idx[ti * 3 + corner] = cursor
            cursor += 1

    out_pos = np.vstack([pos, np.asarray(extra_pos, dtype=np.float32)])
    out_nrm = np.vstack([nrm, np.asarray(extra_nrm, dtype=np.float32)])
    prim["attributes"]["POSITION"] = _append_accessor(gltf, bin_data, out_pos, "VEC3", 5126, 34962, calc_minmax=True)
    prim["attributes"]["NORMAL"] = _append_accessor(gltf, bin_data, out_nrm, "VEC3", 5126, 34962)
    if has_uv:
        out_uv = np.vstack([uv, np.asarray(extra_uv, dtype=np.float32)])
        prim["attributes"]["TEXCOORD_0"] = _append_accessor(gltf, bin_data, out_uv, "VEC2", 5126, 34962)
    if has_tan:
        out_tan = np.vstack([tan, np.asarray(extra_tan, dtype=np.float32)])
        prim["attributes"]["TANGENT"] = _append_accessor(gltf, bin_data, out_tan, "VEC4", 5126, 34962)
    prim["indices"] = _append_accessor(gltf, bin_data, new_idx.astype(np.uint32), "SCALAR", 5125, 34963)
    return int(len(fix_tris))


def fix_bridge_and_pier_normals(gltf: dict, bin_data: bytearray) -> tuple[int, int]:
    """修复所有桥拱穿孔连续腹板、桥墩拱脚承座、桥体底部钢构与桥墩切石的法线拉扯。"""
    mats = [m.get("name", "") for m in gltf.get("materials", [])]
    fixed_meshes = 0
    fixed_tris = 0
    visited_meshes: set[int] = set()

    for nd in gltf["nodes"]:
        mi = nd.get("mesh")
        if mi is None or mi in visited_meshes:
            continue
        name = nd.get("name", "")
        is_spandrel = "穿孔连续腹板" in name
        is_pier_seat = ("拱脚承座" in name) or ("通长方柱" in name) or ("双翼缘与铆钉" in name)
        is_section1 = (name == "StationSection1")
        if not (is_spandrel or is_pier_seat or is_section1):
            continue
        visited_meshes.add(mi)

        mesh_touched = False
        for pr in gltf["meshes"][mi]["primitives"]:
            mn = mats[pr["material"]] if "material" in pr else ""
            if is_spandrel:
                c = _rebuild_planar_normals(gltf, bin_data, pr, angle_deg=18.0, force_z_plane=True)
            elif is_pier_seat and any(k in mn for k in ("桥体", "钢构凸缘", "桥墩", "铸铁内槽")):
                c = _rebuild_planar_normals(gltf, bin_data, pr, angle_deg=24.0, force_z_plane=True)
            elif is_section1 and any(k in mn for k in ("桥体", "钢构凸缘", "桥墩", "黄铜 · 接合暗边")):
                c = _rebuild_planar_normals(gltf, bin_data, pr, angle_deg=24.0, force_z_plane=False, y_limit=10.45)
            else:
                c = 0
            if c > 0:
                fixed_tris += c
                mesh_touched = True
        if mesh_touched:
            fixed_meshes += 1

    return fixed_meshes, fixed_tris


def fix_window_filigree_alignment(gltf: dict, bin_data: bytearray) -> dict[str, int]:
    """修复全站台北侧拱窗窗花、水滴吊坠与压边钢细框的 Z 轴悬空错位及双弧端头脱节。"""
    mats = [m.get("name", "") for m in gltf.get("materials", [])]
    stats = {"M_arc": 0, "drop": 0, "subarch_trim": 0, "bigarch_trim": 0, "hbar": 0, "vbar": 0, "ball_cap": 0}

    for nd in gltf["nodes"]:
        nm = nd.get("name", "")
        if not nm.startswith("StationSection"):
            continue
        mi = nd.get("mesh")
        if mi is None:
            continue

        for pr in gltf["meshes"][mi]["primitives"]:
            mn = mats[pr["material"]] if "material" in pr else ""
            if mn not in ("定稿｜压边钢 · 云青蓝", "定稿｜拱肋铸铁 · 深海蓝烤漆"):
                continue

            pos_view = _accessor_view(gltf, bin_data, pr["attributes"]["POSITION"])
            pos = pos_view.copy()
            idx = _accessor_view(gltf, bin_data, pr["indices"]).ravel()

            # 仅锁定北侧拱窗区域（x in [-14.25, 37.80], y in [10.50, 13.19], z in [-4.12, -3.96]）
            m = (
                (pos[:, 0] >= -14.25) & (pos[:, 0] <= 37.80)
                & (pos[:, 1] >= 10.50) & (pos[:, 1] <= 13.19)
                & (pos[:, 2] >= -4.115) & (pos[:, 2] <= -3.960)
            )
            if int(m.sum()) < 8:
                continue

            t0, t1, t2 = idx[0::3], idx[1::3], idx[2::3]
            tris = np.where(m[t0] & m[t1] & m[t2])[0]
            if len(tris) == 0:
                continue

            used = np.unique(np.concatenate([t0[tris], t1[tris], t2[tris]]))
            q = np.round(pos[used] * 300.0).astype(np.int64)
            km: dict[tuple[int, int, int], int] = {}
            v2g: dict[int, int] = {}
            for vi, kv in zip(used, map(tuple, q)):
                if kv not in km:
                    km[kv] = len(km)
                v2g[int(vi)] = km[kv]

            adj: list[list[int]] = [[] for _ in range(len(km))]
            for ti in tris:
                a, b, c = v2g[int(t0[ti])], v2g[int(t1[ti])], v2g[int(t2[ti])]
                adj[a].extend([b, c])
                adj[b].extend([a, c])
                adj[c].extend([a, b])

            g_verts: list[list[int]] = [[] for _ in range(len(km))]
            for vi, g in v2g.items():
                g_verts[g].append(vi)

            vis = [False] * len(km)
            modified = False

            for i in range(len(km)):
                if vis[i] or not adj[i]:
                    continue
                dq = deque([i])
                vis[i] = True
                comp_v: list[int] = []
                while dq:
                    u = dq.popleft()
                    comp_v.extend(g_verts[u])
                    for w in adj[u]:
                        if not vis[w]:
                            vis[w] = True
                            dq.append(w)

                v_idx = np.asarray(comp_v, dtype=np.int64)
                pts = pos[v_idx]
                lo, hi = pts.min(axis=0), pts.max(axis=0)
                w, h, d = float(hi[0] - lo[0]), float(hi[1] - lo[1]), float(hi[2] - lo[2])
                zc = float(0.5 * (lo[2] + hi[2]))

                if mn == "定稿｜压边钢 · 云青蓝":
                    # 1) M 形双小弧细铁条 + 中间底球（主厅 y~12.06~12.24，西段 y~11.51~11.69）
                    if 0.45 < w < 0.62 and 0.14 < h < 0.22 and d < 0.06 and zc > -4.08:
                        cx = float(0.5 * (lo[0] + hi[0]))
                        # 沿自身中心轻微展宽 6.5% 使双弧左右端头稳稳插入小拱框与窗间竖柱
                        pos[v_idx, 0] = cx + (pos[v_idx, 0] - cx) * 1.065
                        # 沿 Z 轴推进 7.8cm 精准镶嵌进小拱框 [-4.164, -4.104] 中心 (-4.126)
                        pos[v_idx, 2] -= 0.078
                        stats["M_arc"] += 1
                        modified = True
                    # 2) 小拱顶部水滴/菱形吊坠（主厅 y~12.35~12.48，西段 y~11.78~11.91）
                    elif 0.04 < w < 0.085 and 0.10 < h < 0.16 and zc > -4.05:
                        # 沿 Z 轴推进 10.0cm 牢固嵌入小拱框顶部正中，消除斜视角悬空
                        pos[v_idx, 2] -= 0.100
                        # 轻微上提 6mm 让顶部尖端稳稳咬合进小拱框顶沿
                        pos[v_idx, 1] += 0.006
                        stats["drop"] += 1
                        modified = True
                    # 3) 小拱三连弧外圈压边细框（主厅 y~12.18~12.48，西段 y~11.62~11.92）
                    elif w > 0.50 and 0.24 < h < 0.34 and d < 0.03 and zc > -4.08:
                        pos[v_idx, 2] -= 0.050
                        stats["subarch_trim"] += 1
                        modified = True
                    # 4) 水平横窗棂压边细条（y~11.41, 11.80 等）
                    elif h < 0.03 and w > 0.40 and d < 0.03 and zc > -4.105:
                        pos[v_idx, 2] -= 0.022
                        stats["hbar"] += 1
                        modified = True
                    # 5) 垂直细窗棂竖杆（支撑在 M 弧底球下方，原本在 z~-4.082，同步推进至 z~-4.124 与底球同轴）
                    elif w < 0.035 and h > 0.35 and d < 0.03 and zc > -4.095:
                        pos[v_idx, 2] -= 0.042
                        stats["vbar"] += 1
                        modified = True
                    # 6) 大拱弧圈、四叶草、放射细条等上层压边钢装饰（贴紧大拱框前表面 z=-4.100）
                    elif d < 0.045 and zc > -4.088 and lo[1] >= 11.88:
                        dz = zc - (-4.102)
                        if dz > 0.005:
                            pos[v_idx, 2] -= min(dz, 0.045)
                            stats["bigarch_trim"] += 1
                            modified = True
                    # 7) M 弧底球小帽点缀（随竖杆/底球同步推进至 z~-4.124）
                    elif w < 0.035 and h < 0.035 and zc > -4.095 and (11.48 < lo[1] < 11.56 or 12.04 < lo[1] < 12.11):
                        pos[v_idx, 2] -= 0.042
                        stats["ball_cap"] += 1
                        modified = True
                else:
                    # 同步推进拱肋铸铁中紧附在 M 弧底球上的极小饰帽（避免单独悬留在 z=-4.05）
                    if w < 0.03 and h < 0.02 and zc > -4.08 and (11.49 < lo[1] < 11.56 or 12.05 < lo[1] < 12.11):
                        pos[v_idx, 2] -= 0.078
                        stats["ball_cap"] += 1
                        modified = True

            if modified:
                # 直接回写 POSITION 缓冲区并更新 accessor min/max
                pos_view[:] = pos
                acc = gltf["accessors"][pr["attributes"]["POSITION"]]
                acc["min"] = [float(x) for x in pos.min(axis=0)]
                acc["max"] = [float(x) for x in pos.max(axis=0)]

    return stats


def main() -> None:
    gltf, bin_data = _read_glb(STATION_GLB)
    fixed_meshes, fixed_tris = fix_bridge_and_pier_normals(gltf, bin_data)
    win_stats = fix_window_filigree_alignment(gltf, bin_data)
    _write_glb(STATION_GLB, gltf, bin_data)
    print(f"Fixed bridge/pier planar normals: {fixed_meshes} meshes, {fixed_tris} triangles")
    print(f"Fixed north window filigree alignment: {win_stats}")
    print(f"Updated {STATION_GLB} ({STATION_GLB.stat().st_size / 1048576:.2f} MB)")


if __name__ == "__main__":
    main()
