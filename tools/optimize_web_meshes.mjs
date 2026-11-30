import { NodeIO, Primitive, VertexLayout } from '@gltf-transform/core';
import { KHRONOS_EXTENSIONS } from '@gltf-transform/extensions';
import { compactPrimitive, simplifyPrimitive } from '@gltf-transform/functions';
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

const filigreeMaterials = new Set([
    '定稿｜压边钢 · 云青蓝',
    '定稿｜精磨暖黄铜',
    '定稿｜氧化黄铜 · 接缝',
]);

for (const path of process.argv.slice(2)) {
    const document = await io.read(path);
    const clipped = trimPavingCorners(document);
    const removed = removeOriginalRailings(document);
    let original = 0;
    let simplified = 0;
    for (const mesh of document.getRoot().listMeshes()) {
        for (const primitive of mesh.listPrimitives()) {
            const count = primitive.getIndices()?.getCount() ?? 0;
            if (primitive.getMode() !== Primitive.Mode.TRIANGLES || count < 6000) continue;
            if (primitive.getMaterial()?.getAlphaMode() === 'BLEND') continue;
            const matName = primitive.getMaterial()?.getName() ?? '';
            const isFiligree = filigreeMaterials.has(matName);
            simplifyPrimitive(primitive, {
                simplifier: MeshoptSimplifier,
                // 纤细铁艺窗花（如四叶草花饰与细框）收紧误差上限，防止被过度塌缩吞噬
                ratio: isFiligree ? 0.65 : 0.38,
                error: isFiligree ? 0.00045 : 0.003,
                lockBorder: true,
            });
            original += count;
            simplified += primitive.getIndices().getCount();
        }
    }
    await io.write(path, document);
    console.log(`${path}: ${original / 3} → ${simplified / 3} triangles in simplified surfaces; ${removed} old railing triangles removed, ${clipped} corner paving triangles trimmed`);
}
