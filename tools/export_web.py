"""Build the Godot Web export with browser-sized assets and resilient chunked delivery."""

import argparse
import gzip
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
from tempfile import TemporaryDirectory


PROJECT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = PROJECT.parent / "liminal-godot-web"
MANIFEST_PLACEHOLDER = "/*__LIMINAL_MANIFEST__*/null"
WASM_CHUNK_BYTES = 4 * 1024 * 1024  # 4 MiB 原始块，经 GitHub Pages gzip 传输约 1.0 MiB
PCK_CHUNK_BYTES = 3 * 1024 * 1024   # 3 MiB 原始块，经 GitHub Pages gzip 传输约 2.5 MiB


def _find_default_godot() -> Path:
    if "LOCALAPPDATA" in os.environ:
        local = Path(os.environ["LOCALAPPDATA"])
        candidates = (
            local / "LiminalSkyStation/Godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe",
            local / "Programs/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe",
        )
        for candidate in candidates:
            if candidate.is_file():
                return candidate
        return candidates[0]
    return Path(shutil.which("godot") or "godot")


DEFAULT_GODOT = _find_default_godot()


def _set_import_param(settings: str, key: str, value: str) -> str:
    pattern = rf"(?m)^{re.escape(key)}=.*$"
    replacement = f"{key}={value}"
    if re.search(pattern, settings):
        return re.sub(pattern, replacement, settings)
    return settings


def limit_textures(staged_project: Path) -> None:
    """为临时 Web 导出工程按用途分级压缩纹理并设置浏览器适配分辨率上限。"""
    v048_dir = staged_project / "assets/v048"
    for metadata in v048_dir.glob("*.import"):
        name = metadata.name.removesuffix(".import")
        if name.endswith(".glb"):
            continue
        settings = metadata.read_text(encoding="utf-8")
        if name.endswith("_basecolor.jpg"):
            limit = 1536 if "行李箱" in name else 1024
            quality = "0.86" if "行李箱" in name else "0.84"
            settings = _set_import_param(settings, "process/size_limit", str(limit))
            settings = _set_import_param(settings, "compress/mode", "1")
            settings = _set_import_param(settings, "compress/lossy_quality", quality)
        elif name.startswith("sky-cards-") and name.endswith(".png"):
            settings = _set_import_param(settings, "process/size_limit", "1600")
            settings = _set_import_param(settings, "compress/mode", "1")
            settings = _set_import_param(settings, "compress/lossy_quality", "0.86")
        elif name.endswith("-BC.jpg"):
            settings = _set_import_param(settings, "compress/mode", "1")
            settings = _set_import_param(settings, "compress/lossy_quality", "0.85")
        elif name.endswith(("-N.png", "-RM.png")) or "钣金" in name:
            settings = _set_import_param(settings, "compress/mode", "1")
            settings = _set_import_param(settings, "compress/lossy_quality", "0.90")
        metadata.write_text(settings, encoding="utf-8")

    tex_dir = staged_project / "assets/textures"
    for metadata in tex_dir.glob("*.import"):
        name = metadata.name.removesuffix(".import")
        settings = metadata.read_text(encoding="utf-8")
        if name.endswith(".exr"):
            # 玻璃反射采样模糊天空；石板光照与湿度粗糙度为低频遮罩，保留 16-bit EXR 零色带同时缩减浏览器下载量
            limit = {
                "sky-glass-v048.exr": 512,
                "sky-v048.exr": 768,
                "stone-light.exr": 768,
                "stone-surface.exr": 768,
            }.get(name, 768)
            settings = _set_import_param(settings, "process/size_limit", str(limit))
        elif name == "stone-color.png":
            settings = _set_import_param(settings, "process/size_limit", "4096")
            settings = _set_import_param(settings, "compress/mode", "1")
            settings = _set_import_param(settings, "compress/lossy_quality", "0.86")
        elif name.startswith("train-wheel-"):
            settings = _set_import_param(settings, "process/size_limit", "768")
            settings = _set_import_param(settings, "compress/mode", "1")
            settings = _set_import_param(settings, "compress/lossy_quality", "0.88")
        elif name in ("wood_table_001_diff_1k.jpg", "wood_table_001_rough_1k.jpg", "blue_metal_plate_rough_1k.jpg"):
            # Compress the photographic maps only. Preserve fine ticket type
            # and the linear irradiance / contact channels losslessly.
            settings = _set_import_param(settings, "compress/mode", "1")
            settings = _set_import_param(settings, "compress/lossy_quality", "0.88")
        elif name in ("station-hall-radiance.webp", "station-satin-gold.png"):
            settings = _set_import_param(settings, "compress/mode", "1")
            settings = _set_import_param(settings, "compress/lossy_quality", "0.88")
        if name.startswith("stone-"):
            settings = _set_import_param(settings, "mipmaps/generate", "true")
        metadata.write_text(settings, encoding="utf-8")


def tune_scene_imports(staged_project: Path) -> None:
    """保留车站和列车的距离分级，近景窗花和车体细节由运行时 lod_bias 保护。"""
    for metadata in (staged_project / "assets/v048").glob("*.glb.import"):
        settings = metadata.read_text(encoding="utf-8")
        settings = _set_import_param(settings, "meshes/create_shadow_meshes", "false")
        settings = _set_import_param(settings, "meshes/generate_lods", "false" if metadata.name.startswith("sky-cards") else "true")
        metadata.write_text(settings, encoding="utf-8")


def deduplicate_glb_textures(staged_project: Path) -> None:
    """将多个 GLB 中逐字节相同的内嵌贴图改为指向首份外部贴图 URI，避免打入重复的 .ctex。"""
    v048_dir = staged_project / "assets/v048"
    canonical_by_hash: dict[str, str] = {}
    removed_files: set[str] = set()

    # 优先将 station-v048 的外置贴图登记为规范来源
    for path in sorted(v048_dir.iterdir(), key=lambda p: (not p.name.startswith("station-"), p.name)):
        if not path.is_file() or path.suffix.lower() not in (".jpg", ".jpeg", ".png", ".webp"):
            continue
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        if digest not in canonical_by_hash:
            canonical_by_hash[digest] = path.name
        else:
            removed_files.add(path.name)

    if not removed_files:
        return

    repointed = 0
    for glb_path in sorted(v048_dir.glob("*.glb")):
        raw = glb_path.read_bytes()
        if len(raw) < 20 or raw[:4] != b"glTF":
            continue
        json_len, json_type = struct.unpack_from("<II", raw, 12)
        if json_type != 0x4E4F534A:
            continue
        gltf = json.loads(raw[20 : 20 + json_len].decode("utf-8"))
        bin_header_off = 20 + json_len
        if bin_header_off + 8 > len(raw):
            continue
        bin_len, bin_type = struct.unpack_from("<II", raw, bin_header_off)
        if bin_type != 0x004E4942:
            continue
        bin_start = bin_header_off + 8
        bin_bytes = raw[bin_start : bin_start + bin_len]

        images = gltf.get("images", [])
        buffer_views = gltf.get("bufferViews", [])
        changed = False
        stem = glb_path.stem
        for img in images:
            bv_idx = img.get("bufferView")
            if bv_idx is None:
                continue
            bv = buffer_views[bv_idx]
            offset = bv.get("byteOffset", 0)
            length = bv["byteLength"]
            digest = hashlib.sha256(bin_bytes[offset : offset + length]).hexdigest()
            canonical_name = canonical_by_hash.get(digest)
            if not canonical_name:
                continue
            # 若该图片本应提取为重复文件，则改用外部相对 URI 直接引用规范文件
            ext = ".jpg" if img.get("mimeType") == "image/jpeg" else ".png"
            expected_extracted = f"{stem}_{img.get('name', '')}{ext}"
            if expected_extracted in removed_files or (canonical_name != expected_extracted and canonical_name.startswith("station-")):
                img.pop("bufferView", None)
                img.pop("mimeType", None)
                img["uri"] = canonical_name
                changed = True
                repointed += 1

        if changed:
            json_bytes = json.dumps(gltf, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
            pad = (-len(json_bytes)) % 4
            if pad:
                json_bytes += b" " * pad
            bin_pad = (-len(bin_bytes)) % 4
            padded_bin = bin_bytes + (b"\x00" * bin_pad if bin_pad else b"")
            total_len = 12 + 8 + len(json_bytes) + 8 + len(padded_bin)
            out = bytearray()
            out += struct.pack("<III", 0x46546C67, 2, total_len)
            out += struct.pack("<II", len(json_bytes), 0x4E4F534A)
            out += json_bytes
            out += struct.pack("<II", len(padded_bin), 0x004E4942)
            out += padded_bin
            glb_path.write_bytes(out)

    for dup_name in sorted(removed_files):
        for suffix in ("", ".import"):
            target = v048_dir / f"{dup_name}{suffix}"
            if target.exists():
                target.unlink()
    print(f"Deduplicated {len(removed_files)} texture files and repointed {repointed} GLB image references.")


def optimize_geometry(scratch: Path, staged_project: Path) -> None:
    npm = shutil.which("npm.cmd" if os.name == "nt" else "npm")
    node = shutil.which("node")
    if not npm or not node:
        raise SystemExit("Node.js and npm are required to optimize the Web meshes.")
    tool = scratch / "optimize_web_meshes.mjs"
    shutil.copy2(PROJECT / "tools" / tool.name, tool)
    subprocess.run(
        [
            npm, "install", "--prefix", str(scratch), "--no-save", "--no-package-lock",
            "--no-audit", "--no-fund", "--ignore-scripts", "@gltf-transform/core@4.5.1",
            "@gltf-transform/extensions@4.5.1", "@gltf-transform/functions@4.5.1", "meshoptimizer@1.3.0",
        ],
        check=True,
    )
    station = staged_project / "assets/v048/station-v048.glb"
    train = staged_project / "assets/v048/train-v048.glb"
    subprocess.run([node, str(tool), str(station), str(train)], check=True)


def _split_into_chunks(source: Path, chunks_dir: Path, prefix: str, suffix: str, chunk_size: int) -> dict:
    """将大体积二进制文件按固定大小切分为内容寻址分片，并统计近似 gzip 网络传输量。"""
    data = source.read_bytes()
    parts = []
    total_wire = 0
    for index, offset in enumerate(range(0, len(data), chunk_size)):
        piece = data[offset : offset + chunk_size]
        digest = hashlib.sha256(piece).hexdigest()[:12]
        filename = f"{prefix}-{index:02d}-{digest}{suffix}"
        (chunks_dir / filename).write_bytes(piece)
        wire = len(gzip.compress(piece, compresslevel=6))
        total_wire += wire
        parts.append({"u": f"chunks/{filename}", "s": len(piece), "w": wire})
    return {
        "size": len(data),
        "wire": total_wire,
        "sha": hashlib.sha256(data).hexdigest()[:16],
        "parts": parts,
    }


def package_chunked_assets(output: Path) -> dict:
    """将 index.wasm 与 index.pck 切分为支持并发拉取、断点续传与内容寻址缓存的分片，并内联清单至 index.html。"""
    wasm_path = output / "index.wasm"
    pck_path = output / "index.pck"
    html_path = output / "index.html"
    if not wasm_path.is_file() or not pck_path.is_file() or not html_path.is_file():
        raise SystemExit("Web 导出缺少核心产物（index.wasm / index.pck / index.html）。")

    chunks_dir = output / "chunks"
    chunks_dir.mkdir(exist_ok=True)
    wasm_meta = _split_into_chunks(wasm_path, chunks_dir, "wasm", ".wasm", WASM_CHUNK_BYTES)
    pck_meta = _split_into_chunks(pck_path, chunks_dir, "pck", ".pck", PCK_CHUNK_BYTES)

    version = hashlib.sha256(f"{wasm_meta['sha']}:{pck_meta['sha']}".encode("ascii")).hexdigest()[:12]
    manifest = {
        "v": version,
        "wasm": wasm_meta,
        "pck": pck_meta,
    }
    manifest_json = json.dumps(manifest, ensure_ascii=False, separators=(",", ":"))
    (output / "chunks/manifest.json").write_text(manifest_json, encoding="utf-8")

    html = html_path.read_text(encoding="utf-8")
    if MANIFEST_PLACEHOLDER not in html:
        raise SystemExit(f"index.html 中未找到清单占位符 {MANIFEST_PLACEHOLDER}。")
    html_path.write_text(html.replace(MANIFEST_PLACEHOLDER, manifest_json, 1), encoding="utf-8")

    # 移除未分片的整包文件，避免部署产物重复翻倍与误触发单连接下载
    wasm_path.unlink()
    pck_path.unlink()

    print(
        f"Packaged chunked build v={version}: "
        f"wasm {wasm_meta['size'] / 1048576:.2f} MB (wire ~{wasm_meta['wire'] / 1048576:.2f} MB, {len(wasm_meta['parts'])} parts) | "
        f"pck {pck_meta['size'] / 1048576:.2f} MB (wire ~{pck_meta['wire'] / 1048576:.2f} MB, {len(pck_meta['parts'])} parts)"
    )
    return manifest


def sync_output(output: Path, destination: Path) -> None:
    """将构建产物原子同步至目标目录，并清理过期的整包文件与历史分片。"""
    destination.mkdir(parents=True, exist_ok=True)

    # 先同步分片目录（新分片就位后再更新 index.html，避免切换瞬间缺片）
    src_chunks = output / "chunks"
    dst_chunks = destination / "chunks"
    if src_chunks.is_dir():
        dst_chunks.mkdir(parents=True, exist_ok=True)
        expected_chunks = {p.name for p in src_chunks.iterdir() if p.is_file()}
        for piece in sorted(src_chunks.iterdir()):
            if not piece.is_file():
                continue
            target = dst_chunks / piece.name
            # The manifest keeps its name across versions, and even different
            # builds can have the same byte count. Also repair corrupt cached chunks.
            if not target.is_file() or target.read_bytes() != piece.read_bytes():
                tmp = dst_chunks / (piece.name + ".tmp")
                shutil.copy2(piece, tmp)
                tmp.replace(target)

    for file in sorted((p for p in output.iterdir() if p.is_file()), key=lambda path: path.name == "index.html"):
        replacement = destination / (file.name + ".tmp")
        shutil.copy2(file, replacement)
        replacement.replace(destination / file.name)

    if src_chunks.is_dir():
        for stale in list(dst_chunks.iterdir()):
            if stale.is_file() and stale.name not in expected_chunks:
                stale.unlink()

    # 清理旧版本遗留的超大单文件，避免混淆与占用仓库/部署空间
    for obsolete in ("index.wasm", "index.pck"):
        obsolete_path = destination / obsolete
        if obsolete_path.is_file():
            obsolete_path.unlink()


def export(godot: Path, destination: Path) -> None:
    with TemporaryDirectory(prefix="liminal-godot-web-") as working:
        scratch = Path(working).resolve()
        staged_project = scratch / "project"
        staged_project.mkdir()
        for folder in ("assets", "scripts", "shaders", "web"):
            # The Web preset excludes the retired TTF. Avoid importing it
            # into the temporary project alongside the two active OTF faces.
            ignore = shutil.ignore_patterns("liminal-sans.ttf", "liminal-sans.ttf.import")
            shutil.copytree(PROJECT / folder, staged_project / folder, ignore=ignore)
        for name in ("project.godot", "station.tscn", "export_presets.cfg"):
            shutil.copy2(PROJECT / name, staged_project / name)
        # Store the original Ogg once in the Web pack. Both browser playback and
        # the Godot fallback can decode these bytes, with no second network fetch.
        piano = staged_project / "assets/audio/cabin_bgm_loop.ogg"
        piano.rename(piano.with_suffix(".bin"))
        piano.with_suffix(".ogg.import").unlink(missing_ok=True)
        optimize_geometry(scratch, staged_project)
        deduplicate_glb_textures(staged_project)
        tune_scene_imports(staged_project)
        limit_textures(staged_project)

        output = scratch / "output"
        output.mkdir()
        subprocess.run(
            [str(godot), "--headless", "--path", str(staged_project), "--export-release", "Web", str(output / "index.html")],
            check=True,
        )
        for license_file in (PROJECT / "assets/fonts").glob("*-OFL.txt"):
            shutil.copy2(license_file, output)
        shutil.copy2(PROJECT / "assets/fonts/liminal-opening-serif.ttf", output)
        shutil.copy2(PROJECT / "web/station-opening.webp", output)
        package_chunked_assets(output)
        sync_output(output, destination)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, default=os.environ.get("LIMINAL_GODOT_EXE", DEFAULT_GODOT))
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()
    export(args.godot.resolve(strict=True), args.output.resolve())
