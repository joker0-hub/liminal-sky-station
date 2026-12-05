import path from 'node:path';
import { NodeIO, Primitive, VertexLayout } from '@gltf-transform/core';
import { KHRONOS_EXTENSIONS } from '@gltf-transform/extensions';
import { compactPrimitive, dedup, prune, simplifyPrimitive, weld } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';

const io = new NodeIO()
    .registerExtensions(KHRONOS_EXTENSIONS)
    .setVertexLayout(VertexLayout.SEPARATE);
await MeshoptSimplifier.ready;

const railingMaterials = new Set([
    '定稿｜拱肋铸铁 · 深海蓝烤漆',
    '定稿｜压边钢 · 云青蓝',
    '定稿｜沟槽铸铁 · 深靛灰',
    '定稿｜精磨暖黄铜',
]);

function trimPavingCorners(document) {
    const floor = document.getRoot().listNodes().find(node => node.getName().startsWith('01_站台错缝石铺面'));
    if (!floor?.getMesh()) return 0;
    // This is the top edge of the chamfered stone fascia below the paving, inset 3 mm.
    const slope = (59.855 - 59.02097) / (5.183 - 4.30522);
    const limit = 59.02097 + slope * 5.183 - 0.003;
    let clipped = 0;
    for (const primitive of floor.getMesh().listPrimitives()) {
        const indexAccessor = primitive.getIndices();
        if (!indexAccessor || primitive.getMode() !== Primitive.Mode.TRIANGLES) continue;
        const streams = primitive.listSemantics().map(semantic => {
            const accessor = primitive.getAttribute(semantic);
            return { semantic, accessor, stride: accessor.getElementSize(), values: Array.from(accessor.getArray()) };
        });
        const positions = streams.find(stream => stream.semantic === 'POSITION').values;
        let indices = indexAccessor.getArray();
        let changed = false;
        for (const end of [-1, 1]) {
            const distance = new Float64Array(positions.length / 3);
            for (let i = 0; i < distance.length; i++) {
                distance[i] = end * positions[i * 3] - slope * positions[i * 3 + 2] - limit;
            }
            const next = [];
            const cutEdges = new Map();
            for (let triangle = 0; triangle < indices.length; triangle += 3) {
                const face = [indices[triangle], indices[triangle + 1], indices[triangle + 2]];
                if (face.every(index => distance[index] <= 0)) {
                    next.push(...face);
                    continue;
                }
                changed = true;
                clipped++;
                const polygon = [];
                for (let edge = 0; edge < 3; edge++) {
                    const a = face[edge];
                    const b = face[(edge + 1) % 3];
                    const inside = distance[a] <= 0;
                    if (inside) polygon.push(a);
                    if (inside !== (distance[b] <= 0)) {
                        const key = a < b ? `${a}:${b}` : `${b}:${a}`;
                        if (!cutEdges.has(key)) {
                            const weight = distance[a] / (distance[a] - distance[b]);
                            cutEdges.set(key, positions.length / 3);
                            for (const { semantic, stride, values } of streams) {
                                const first = values.length;
                                for (let channel = 0; channel < stride; channel++) {
                                    const start = values[a * stride + channel];
                                    values.push(start + (values[b * stride + channel] - start) * weight);
                                }
                                if (semantic === 'NORMAL') {
                                    const length = Math.hypot(...values.slice(first));
                                    for (let channel = first; channel < values.length; channel++) values[channel] /= length || 1;
                                }
                            }
                        }
                        polygon.push(cutEdges.get(key));
                    }
                }
                for (let i = 1; i + 1 < polygon.length; i++) next.push(polygon[0], polygon[i], polygon[i + 1]);
            }
            indices = next;
        }
        if (!changed) continue;
        for (const { semantic, accessor, values } of streams) {
            const ArrayType = accessor.getArray().constructor;
            primitive.setAttribute(semantic, document.createAccessor().setType(accessor.getType()).setArray(new ArrayType(values)));
            if (accessor.listParents().length === 1) accessor.dispose();
        }
        primitive.setIndices(document.createAccessor().setArray(new Uint32Array(indices)));
        if (indexAccessor.listParents().length === 1) indexAccessor.dispose();
        compactPrimitive(primitive);
    }
    return clipped;
}

function removeOriginalRailings(document) {
    let removed = 0;
    for (const section of document.getRoot().listNodes()) {
        const mesh = section.getMesh();
        if (!mesh || !section.getName().startsWith('StationSection')) continue;
        const matrix = section.getWorldMatrix();
        for (const primitive of mesh.listPrimitives()) {
            if (primitive.getMode() !== Primitive.Mode.TRIANGLES
                || !railingMaterials.has(primitive.getMaterial()?.getName())) continue;
            const accessor = primitive.getIndices();
            if (!accessor) continue;
            const positions = primitive.getAttribute('POSITION');
            const vertices = positions.getArray();
            const inRailing = new Uint8Array(positions.getCount());
            for (let i = 0, offset = 0; i < inRailing.length; i++, offset += 3) {
                const x = vertices[offset];
                const y = vertices[offset + 1];
                const z = vertices[offset + 2];
                const height = matrix[1] * x + matrix[5] * y + matrix[9] * z + matrix[13];
                if (height < 10.49 || height > 11.73) continue;
                const depth = matrix[2] * x + matrix[6] * y + matrix[10] * z + matrix[14];
                const alongPlatform = matrix[0] * x + matrix[4] * y + matrix[8] * z + matrix[12];
                // The baked mesh combines the cloud-side railing, both returns and unrelated station trim.
                inRailing[i] = depth >= -5.07 && (depth <= -4.76 || (Math.abs(alongPlatform) >= 59.31 && depth <= 3.23));
            }

            const indices = accessor.getArray();
            const kept = [];
            for (let i = 0; i < indices.length; i += 3) {
                const a = indices[i];
                const b = indices[i + 1];
                const c = indices[i + 2];
                if (!(inRailing[a] && inRailing[b] && inRailing[c])) kept.push(a, b, c);
            }
            if (kept.length === indices.length) continue;
            removed += (indices.length - kept.length) / 3;
            if (kept.length) {
                primitive.setIndices(document.createAccessor().setArray(new Uint32Array(kept)));
                compactPrimitive(primitive);
            } else {
                primitive.dispose();
            }
            if (accessor.listParents().length === 1) accessor.dispose();
        }
    }
    return removed;
}

/**
 * 合并几何完全等价（容差 1e-4，兼容 Blender 导出 UV 浮点微差）的重复 Mesh，
 * 零画质损失恢复实例化共享（如 16 根长方柱、10 根窗间柱、12 块穹顶玻璃、路牌等）。
 */
function deduplicateEquivalentMeshes(document, tolerance = 1e-4) {
    const meshes = document.getRoot().listMeshes();
    const groups = new Map();
    for (const mesh of meshes) {
        const prims = mesh.listPrimitives();
        const sig = prims.map(p => {
            const mat = p.getMaterial()?.getName() ?? '';
            const idxCount = p.getIndices()?.getCount() ?? 0;
            const vtxCount = p.getAttribute('POSITION')?.getCount() ?? 0;
            const sems = p.listSemantics().slice().sort().join(',');
            return `${p.getMode()}|${mat}|${idxCount}|${vtxCount}|${sems}`;
        }).join(';');
        if (!groups.has(sig)) groups.set(sig, []);
        groups.get(sig).push(mesh);
    }

    function arraysClose(a, b, eps) {
        if (a.length !== b.length) return false;
        for (let i = 0; i < a.length; i++) {
            if (Math.abs(a[i] - b[i]) > eps) return false;
        }
        return true;
    }

    function meshesEquivalent(a, b) {
        const pa = a.listPrimitives();
        const pb = b.listPrimitives();
        if (pa.length !== pb.length) return false;
        for (let i = 0; i < pa.length; i++) {
            if (pa[i].getMaterial() !== pb[i].getMaterial()) return false;
            const ia = pa[i].getIndices()?.getArray();
            const ib = pb[i].getIndices()?.getArray();
            if (Boolean(ia) !== Boolean(ib)) return false;
            if (ia) {
                if (ia.length !== ib.length) return false;
                for (let j = 0; j < ia.length; j++) {
                    if (ia[j] !== ib[j]) return false;
                }
            }
            for (const sem of pa[i].listSemantics()) {
                const aa = pa[i].getAttribute(sem)?.getArray();
                const ab = pb[i].getAttribute(sem)?.getArray();
                if (!aa || !ab || !arraysClose(aa, ab, tolerance)) return false;
            }
        }
        return true;
    }

    const replacements = new Map();
    let dedupedMeshes = 0;
    let savedTris = 0;
    for (const bucket of groups.values()) {
        if (bucket.length < 2) continue;
        const canonical = [];
        for (const mesh of bucket) {
            let matched = null;
            for (const rep of canonical) {
                if (meshesEquivalent(rep, mesh)) {
                    matched = rep;
                    break;
                }
            }
            if (matched) {
                replacements.set(mesh, matched);
                dedupedMeshes++;
                for (const p of mesh.listPrimitives()) {
                    savedTris += (p.getIndices()?.getCount() ?? 0) / 3;
                }
            } else {
                canonical.push(mesh);
            }
        }
    }

    if (replacements.size > 0) {
        for (const node of document.getRoot().listNodes()) {
            const mesh = node.getMesh();
            if (mesh && replacements.has(mesh)) {
                node.setMesh(replacements.get(mesh));
            }
        }
        for (const dup of replacements.keys()) {
            dup.dispose();
        }
    }
    return { dedupedMeshes, savedTris };
}

/**
 * 将 StationSection2 中 26.6 万三角形的旧硬边道砟底床重建为贴合原起伏高度的轻量连续高度场。
 * 表面已由 track_ballast.gd 的 13,000+ 块 3D 玄武岩 MultiMesh 碎石完全覆盖，底床仅承托缝隙暗部。
 */
function rebuildBallastUnderbed(document) {
    let savedTris = 0;
    for (const node of document.getRoot().listNodes()) {
        if (node.getName() !== 'StationSection2' || !node.getMesh()) continue;
        for (const primitive of node.getMesh().listPrimitives()) {
            const matName = primitive.getMaterial()?.getName() ?? '';
            if (!matName.startsWith('精修｜道砟')) continue;
            const posAcc = primitive.getAttribute('POSITION');
            const idxAcc = primitive.getIndices();
            if (!posAcc || !idxAcc) continue;
            const oldTris = idxAcc.getCount() / 3;
            if (oldTris < 20000) continue;

            const verts = posAcc.getArray();
            const vCount = posAcc.getCount();
            let minX = Infinity, maxX = -Infinity;
            let minY = Infinity, maxY = -Infinity;
            let minZ = Infinity, maxZ = -Infinity;
            for (let i = 0; i < verts.length; i += 3) {
                const x = verts[i], y = verts[i + 1], z = verts[i + 2];
                if (x < minX) minX = x; if (x > maxX) maxX = x;
                if (y < minY) minY = y; if (y > maxY) maxY = y;
                if (z < minZ) minZ = z; if (z > maxZ) maxZ = z;
            }

            const nx = 220;
            const nz = 10;
            const cols = nx + 1;
            const rows = nz + 1;
            const sumY = new Float64Array(cols * rows);
            const cntY = new Uint32Array(cols * rows);
            const spanX = Math.max(maxX - minX, 1e-4);
            const spanZ = Math.max(maxZ - minZ, 1e-4);

            for (let i = 0; i < vCount; i++) {
                const x = verts[i * 3], y = verts[i * 3 + 1], z = verts[i * 3 + 2];
                const ix = Math.min(nx, Math.max(0, Math.round(((x - minX) / spanX) * nx)));
                const iz = Math.min(nz, Math.max(0, Math.round(((z - minZ) / spanZ) * nz)));
                const cell = iz * cols + ix;
                sumY[cell] += y;
                cntY[cell] += 1;
            }

            const heights = new Float32Array(cols * rows);
            const fallbackY = minY + (maxY - minY) * 0.45;
            for (let iz = 0; iz < rows; iz++) {
                const edgeT = Math.min(iz, nz - iz) / 2.2;
                const defaultRowY = minY + (maxY - minY) * Math.min(1, Math.max(0, edgeT)) * 0.58;
                for (let ix = 0; ix < cols; ix++) {
                    const cell = iz * cols + ix;
                    heights[cell] = cntY[cell] > 0 ? sumY[cell] / cntY[cell] : (defaultRowY || fallbackY);
                }
            }
            // 边缘压回 minY 以防与轨床边缘悬空漏缝
            for (let ix = 0; ix < cols; ix++) {
                heights[ix] = minY;
                heights[nz * cols + ix] = minY;
            }
            for (let iz = 0; iz < rows; iz++) {
                heights[iz * cols] = minY;
                heights[iz * cols + nx] = minY;
            }

            const positions = new Float32Array(cols * rows * 3);
            const normals = new Float32Array(cols * rows * 3);
            const uvs = new Float32Array(cols * rows * 2);
            const dx = spanX / nx;
            const dz = spanZ / nz;
            for (let iz = 0; iz < rows; iz++) {
                const v = iz / nz;
                const z = minZ + v * spanZ;
                for (let ix = 0; ix < cols; ix++) {
                    const u = ix / nx;
                    const x = minX + u * spanX;
                    const cell = iz * cols + ix;
                    const y = heights[cell];
                    positions[cell * 3] = x;
                    positions[cell * 3 + 1] = y;
                    positions[cell * 3 + 2] = z;
                    const yL = heights[iz * cols + Math.max(0, ix - 1)];
                    const yR = heights[iz * cols + Math.min(nx, ix + 1)];
                    const yD = heights[Math.max(0, iz - 1) * cols + ix];
                    const yU = heights[Math.min(nz, iz + 1) * cols + ix];
                    const nxv = (yL - yR) / (2 * dx);
                    const nzv = (yD - yU) / (2 * dz);
                    const len = Math.hypot(nxv, 1, nzv) || 1;
                    normals[cell * 3] = nxv / len;
                    normals[cell * 3 + 1] = 1 / len;
                    normals[cell * 3 + 2] = nzv / len;
                    uvs[cell * 2] = u;
                    uvs[cell * 2 + 1] = v;
                }
            }

            const indices = new Uint32Array(nx * nz * 6);
            let cursor = 0;
            for (let iz = 0; iz < nz; iz++) {
                for (let ix = 0; ix < nx; ix++) {
                    const a = iz * cols + ix;
                    const b = a + 1;
                    const c = a + cols;
                    const d = c + 1;
                    indices[cursor++] = a;
                    indices[cursor++] = c;
                    indices[cursor++] = b;
                    indices[cursor++] = b;
                    indices[cursor++] = c;
                    indices[cursor++] = d;
                }
            }

            const oldPos = primitive.getAttribute('POSITION');
            const oldNrm = primitive.getAttribute('NORMAL');
            const oldUv = primitive.getAttribute('TEXCOORD_0');
            primitive.setAttribute('POSITION', document.createAccessor().setType('VEC3').setArray(positions));
            primitive.setAttribute('NORMAL', document.createAccessor().setType('VEC3').setArray(normals));
            if (oldUv) {
                primitive.setAttribute('TEXCOORD_0', document.createAccessor().setType('VEC2').setArray(uvs));
            }
            primitive.setIndices(document.createAccessor().setArray(indices));
            for (const acc of [oldPos, oldNrm, oldUv, idxAcc]) {
                if (acc && acc.listParents().length === 0) acc.dispose();
            }
            savedTris += oldTris - indices.length / 3;
        }
    }
    return savedTris;
}

/**
 * 预先裁剪壁灯网格中会被 wall_lanterns.gd 运行时剔除的旧灯罩三角面，减小包体并加速初始化。
 */
function trimReplacedLanternShades(document, isTrain) {
    let removed = 0;
    const frontPlane = isTrain ? 0.082 : 0.36;
    const shadeBottom = isTrain ? -0.35 : 0.150;
    const shadeTop = isTrain ? 0.096 : 0.384;
    const visitedMeshes = new Set();

    for (const node of document.getRoot().listNodes()) {
        const name = node.getName();
        const matched = isTrain
            ? (name.includes('侧壁灯') && name.endsWith('v048'))
            : (name.startsWith('壁灯_') && name.includes('复古灯笼 GLB v048'));
        if (!matched) continue;
        const mesh = node.getMesh();
        if (!mesh || visitedMeshes.has(mesh)) continue;
        visitedMeshes.add(mesh);

        const primitive = mesh.listPrimitives()[0];
        if (!primitive || primitive.getMode() !== Primitive.Mode.TRIANGLES) continue;
        const posAcc = primitive.getAttribute('POSITION');
        const idxAcc = primitive.getIndices();
        if (!posAcc || !idxAcc) continue;
        const verts = posAcc.getArray();
        const indices = idxAcc.getArray();
        const kept = [];
        for (let i = 0; i < indices.length; i += 3) {
            const a = indices[i], b = indices[i + 1], c = indices[i + 2];
            const cy = (verts[a * 3 + 1] + verts[b * 3 + 1] + verts[c * 3 + 1]) / 3;
            const cz = (verts[a * 3 + 2] + verts[b * 3 + 2] + verts[c * 3 + 2]) / 3;
            if (cz > frontPlane && cy > shadeBottom && cy < shadeTop) continue;
            kept.push(a, b, c);
        }
        if (kept.length > 0 && kept.length < indices.length) {
            removed += (indices.length - kept.length) / 3;
            primitive.setIndices(document.createAccessor().setArray(new Uint32Array(kept)));
            if (idxAcc.listParents().length === 0) idxAcc.dispose();
            compactPrimitive(primitive);
        }
    }
    return removed;
}

const filigreeMaterials = new Set([
    '定稿｜压边钢 · 云青蓝',
    '定稿｜精磨暖黄铜',
    '定稿｜氧化黄铜 · 接缝',
]);

// 列车外壳与内饰弧面保持极高精度，避免近景漫步出现折角
const trainProtectedMaterials = new Set([
    '精修｜车侧 ｜深蓝与象牙窗带、钣金和铆钉',
    '精修｜车头 ｜深蓝与象牙窗带、钣金和铆钉',
    '精修｜车顶 ｜深蓝弧面、板缝和铆钉',
    '精修｜车体 ｜蓝漆钢与卷边',
    '定稿｜车厢 · 暖米漆板',
    '定稿｜车厢 · 蓝纹亚光护板',
    '精修｜钢轮 ｜抛亮踏面与车削纹',
]);

// 独立实体高面数道具，安全简化至 ~8k-12k 三角形仍保持细腻曲线
const propMaterials = new Set([
    '旗帜｜GLB 材质',
    '灯｜GLB 材质',
    '长条椅｜GLB 材质',
    '行李箱｜GLB 材质',
    '花盆｜GLB 材质',
    '右侧座椅｜GLB 材质',
    '左侧座椅｜GLB 材质',
    '车厢壁灯｜蜂蜜琥珀磨砂灯罩',
]);

for (const filePath of process.argv.slice(2)) {
    const baseName = path.basename(filePath).toLowerCase();
    const isTrain = baseName.includes('train');
    const isStation = baseName.includes('station');
    const document = await io.read(filePath);

    const clipped = isStation ? trimPavingCorners(document) : 0;
    const removedRailings = isStation ? removeOriginalRailings(document) : 0;
    const rebuiltBallast = isStation ? rebuildBallastUnderbed(document) : 0;
    const trimmedLanterns = (isStation || isTrain) ? trimReplacedLanternShades(document, isTrain) : 0;
    const { dedupedMeshes, savedTris: dedupTris } = deduplicateEquivalentMeshes(document);

    // 焊接所有属性完全一致的冗余顶点，不破坏硬边法线或 UV 接缝
    await document.transform(weld({ tolerance: 0.0001 }));

    // 保护桥拱穿孔连续腹板与桥墩拱脚承座（已去重共享且修复平坦法线，防止简化撕裂表面纹理与反射）
    const protectedBridgeMeshes = new Set();
    if (isStation) {
        for (const node of document.getRoot().listNodes()) {
            const n = node.getName();
            if (n.includes('穿孔连续腹板') || n.includes('拱脚承座')) {
                const m = node.getMesh();
                if (m) protectedBridgeMeshes.add(m);
            }
        }
    }

    let original = 0;
    let simplified = 0;
    for (const mesh of document.getRoot().listMeshes()) {
        if (protectedBridgeMeshes.has(mesh)) continue;
        for (const primitive of mesh.listPrimitives()) {
            const count = primitive.getIndices()?.getCount() ?? 0;
            if (primitive.getMode() !== Primitive.Mode.TRIANGLES || count < 6000) continue;
            if (primitive.getMaterial()?.getAlphaMode() === 'BLEND') continue;
            const matName = primitive.getMaterial()?.getName() ?? '';
            if (matName.startsWith('精修｜道砟') || matName.startsWith('站台｜净蓝灰')) continue;

            let ratio = 0.35;
            let error = 0.003;
            let lockBorder = true;

            if (isTrain) {
                if (trainProtectedMaterials.has(matName)) {
                    // 保护车厢外漆与内顶曲线，跳过或仅做极轻度无感优化
                    continue;
                } else if (propMaterials.has(matName)) {
                    // 座椅、车厢壁灯、车内皮箱：从 3 万面优化至 ~9 千面，兼顾圆润与轻量化
                    ratio = 0.32;
                    error = 0.004;
                    lockBorder = false;
                } else if (matName.startsWith('精修｜底盘') || matName.startsWith('精修｜风挡') || matName.startsWith('精修｜列车紧固件')) {
                    ratio = 0.32;
                    error = 0.0045;
                } else if (filigreeMaterials.has(matName) || matName.startsWith('精修｜列车包边')) {
                    ratio = 0.58;
                    error = 0.0008;
                } else {
                    ratio = 0.45;
                    error = 0.0025;
                }
            } else {
                if (filigreeMaterials.has(matName)) {
                    // 纤细铁艺窗花（如四叶草花饰与细框）收紧误差上限，防止被过度塌缩吞噬
                    ratio = 0.62;
                    error = 0.00045;
                } else if (propMaterials.has(matName)) {
                    ratio = 0.30;
                    error = 0.004;
                    lockBorder = false;
                } else if (matName.startsWith('精修｜底盘') || matName.startsWith('精修｜列车紧固件') || matName.startsWith('精修｜盲道')) {
                    // 轨道扣件与盲道凸点，在保持轮廓下压缩高密碎面
                    ratio = 0.30;
                    error = 0.0045;
                }
            }

            simplifyPrimitive(primitive, {
                simplifier: MeshoptSimplifier,
                ratio,
                error,
                lockBorder,
            });
            original += count;
            simplified += primitive.getIndices().getCount();
        }
    }

    await document.transform(dedup(), prune());
    await io.write(filePath, document);
    console.log(
        `${baseName}: simplified ${Math.round(original / 3)} → ${Math.round(simplified / 3)} tris | `
        + `deduped ${dedupedMeshes} meshes (-${Math.round(dedupTris)} tris) | `
        + `ballast -${Math.round(rebuiltBallast)} tris | railings -${Math.round(removedRailings)} tris | `
        + `lantern shades -${Math.round(trimmedLanterns)} tris | paving clipped ${clipped}`
    );
}

