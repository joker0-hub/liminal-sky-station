"""为 LIMINAL 天空车站合成与精修极致柔和、无刺耳高频的电影级治愈空间声景。

设计准则：
- 暖色温声学哲学：核心能量聚焦 60Hz ~ 900Hz 温润舒适区，严格滚降 1.8kHz 以上易引起听觉疲劳的尖锐频段。
- BGM 采用公有领域真人演奏原声钢琴（Erik Satie - Gymnopédie No.1），经毛毡温润均衡与云端大厅尾音精修。
- 高空风声、车厢底噪、铁轨低鸣与所有机械/钟声事件统一采用丝绒柔化塑形与等功率无缝循环。

运行方式：
    python tools/generate_soundscape.py
"""

from __future__ import annotations

import json
import math
import subprocess
from pathlib import Path

import imageio_ffmpeg
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, filtfilt, iirnotch, lfilter, resample_poly

ROOT = Path(__file__).resolve().parents[1]
SRC_DIR = ROOT / "assets" / "audio_sources"
REF_DIR = ROOT / "assets" / "reference"
OUT_DIR = ROOT / "assets" / "audio"

SR_SFX = 24000
SR_CHIME = 32000
SR_MUSIC = 32000


# ==============================================================================
# 基础 DSP 与真实音频素材加载工具
# ==============================================================================

def _ensure_stereo(sig: np.ndarray) -> np.ndarray:
    if sig.ndim == 1:
        return np.stack([sig, sig], axis=1)
    return sig


def _lowpass(sig: np.ndarray, cutoff: float, sr: int, order: int = 2) -> np.ndarray:
    nyq = sr * 0.5
    wn = np.clip(cutoff / nyq, 1e-4, 0.98)
    b, a = butter(order, wn, btype="low")
    if sig.ndim == 1:
        return lfilter(b, a, sig)
    return np.stack([lfilter(b, a, sig[:, 0]), lfilter(b, a, sig[:, 1])], axis=1)


def _zero_phase_lp(sig: np.ndarray, cutoff: float, sr: int, order: int = 3) -> np.ndarray:
    nyq = sr * 0.5
    wn = np.clip(cutoff / nyq, 1e-4, 0.98)
    b, a = butter(order, wn, btype="low")
    if sig.ndim == 1:
        return filtfilt(b, a, sig)
    return np.stack([filtfilt(b, a, sig[:, 0]), filtfilt(b, a, sig[:, 1])], axis=1)


def _highpass(sig: np.ndarray, cutoff: float, sr: int, order: int = 2) -> np.ndarray:
    nyq = sr * 0.5
    wn = np.clip(cutoff / nyq, 1e-4, 0.98)
    b, a = butter(order, wn, btype="high")
    if sig.ndim == 1:
        return lfilter(b, a, sig)
    return np.stack([lfilter(b, a, sig[:, 0]), lfilter(b, a, sig[:, 1])], axis=1)


def _zero_phase_hp(sig: np.ndarray, cutoff: float, sr: int, order: int = 3) -> np.ndarray:
    nyq = sr * 0.5
    wn = np.clip(cutoff / nyq, 1e-4, 0.98)
    b, a = butter(order, wn, btype="high")
    if sig.ndim == 1:
        return filtfilt(b, a, sig)
    return np.stack([filtfilt(b, a, sig[:, 0]), filtfilt(b, a, sig[:, 1])], axis=1)


def _bandpass(sig: np.ndarray, low: float, high: float, sr: int, order: int = 2) -> np.ndarray:
    nyq = sr * 0.5
    wl = np.clip(low / nyq, 1e-4, 0.96)
    wh = np.clip(high / nyq, wl + 1e-4, 0.98)
    b, a = butter(order, [wl, wh], btype="band")
    if sig.ndim == 1:
        return lfilter(b, a, sig)
    return np.stack([lfilter(b, a, sig[:, 0]), lfilter(b, a, sig[:, 1])], axis=1)


def _notch(sig: np.ndarray, freq: float, q: float, sr: int) -> np.ndarray:
    w0 = np.clip(freq / (sr * 0.5), 1e-4, 0.98)
    b, a = iirnotch(w0, q)
    if sig.ndim == 1:
        return lfilter(b, a, sig)
    return np.stack([lfilter(b, a, sig[:, 0]), lfilter(b, a, sig[:, 1])], axis=1)


def _pitch_shift_resample(sig: np.ndarray, semitones: float) -> np.ndarray:
    factor = 2.0 ** (semitones / 12.0)
    up = 200
    down = max(1, int(round(up * factor)))
    if sig.ndim == 1:
        return resample_poly(sig, up, down)
    return np.stack([resample_poly(sig[:, 0], up, down), resample_poly(sig[:, 1], up, down)], axis=1)


def _load_file(path: Path, sr: int, start_s: float = 0.0, dur_s: float | None = None) -> np.ndarray | None:
    if not path.exists():
        return None
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    cmd = [ffmpeg, "-v", "error"]
    if start_s > 0.0:
        cmd += ["-ss", f"{start_s:.3f}"]
    cmd += ["-i", str(path)]
    if dur_s is not None:
        cmd += ["-t", f"{dur_s:.3f}"]
    cmd += ["-f", "f32le", "-acodec", "pcm_f32le", "-ac", "2", "-ar", str(sr), "-"]
    res = subprocess.run(cmd, capture_output=True, check=True)
    return np.frombuffer(res.stdout, dtype=np.float32).reshape(-1, 2).astype(np.float64)


def _load_source(filename: str, sr: int, start_s: float = 0.0, dur_s: float | None = None) -> np.ndarray | None:
    return _load_file(SRC_DIR / filename, sr, start_s, dur_s)


def _colored_noise(n: int, rng: np.random.Generator, beta: float = 1.6) -> np.ndarray:
    """频域 1/f^(beta/2) 柔和有色噪声：beta=1 为粉红噪声，beta=2 为极顺滑布朗噪声。"""
    white = rng.standard_normal(n)
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n)
    freqs[0] = 1.0
    spec /= np.power(freqs, beta * 0.5)
    spec[0] = 0.0
    out = np.fft.irfft(spec, n=n)
    return out / (np.max(np.abs(out)) + 1e-9)


def _stereo_widen(stereo: np.ndarray, width: float = 1.10) -> np.ndarray:
    mid = 0.5 * (stereo[:, 0] + stereo[:, 1])
    side = 0.5 * (stereo[:, 0] - stereo[:, 1]) * width
    return np.stack([mid + side, mid - side], axis=1)


def _velvet_reverb(sig: np.ndarray, sr: int, decay_s: float = 1.9, wet: float = 0.34,
                   wrap: bool = False, seed: int = 42, lp_hz: float = 1650.0) -> np.ndarray:
    """极度温润的丝绒大厅卷积混响（高频柔和滚降，绝不产生金属嘶声）。"""
    rng = np.random.default_rng(seed)
    stereo = _ensure_stereo(sig.astype(np.float64))
    n = stereo.shape[0]
    ir_len = int(sr * min(decay_s * 1.65, 4.0))
    t = np.arange(ir_len, dtype=np.float64) / sr

    ir = np.zeros((ir_len, 2), dtype=np.float64)
    early_taps = [
        (0.019, 0.24, 0.18),
        (0.037, 0.18, 0.23),
        (0.061, 0.19, 0.15),
        (0.094, 0.13, 0.16),
        (0.138, 0.10, 0.09),
    ]
    for delay_s, gl, gr in early_taps:
        idx = int(delay_s * sr)
        if idx < ir_len:
            ir[idx, 0] += gl
            ir[idx, 1] += gr

    env_mid = np.exp(-t * (6.2 / max(decay_s, 0.25))) * (1.0 - np.exp(-t * 38.0))
    env_lo = np.exp(-t * (4.1 / max(decay_s, 0.25))) * (1.0 - np.exp(-t * 24.0))
    for ch in range(2):
        tail_mid = _lowpass(rng.standard_normal(ir_len) * env_mid, lp_hz, sr, order=3)
        tail_lo = _lowpass(rng.standard_normal(ir_len) * env_lo, 680.0, sr, order=2)
        ir[:, ch] += tail_mid * 0.11 + tail_lo * 0.12

    out_len = n + ir_len - 1
    fft_size = 1 << (out_len - 1).bit_length()
    wet_sig = np.zeros((out_len, 2), dtype=np.float64)
    for ch in range(2):
        conv = np.fft.irfft(
            np.fft.rfft(stereo[:, ch], fft_size) * np.fft.rfft(ir[:, ch], fft_size),
            fft_size,
        )
        wet_sig[:, ch] = conv[:out_len]

    if wrap:
        folded = wet_sig[:n].copy()
        rem = wet_sig[n:]
        idx = 0
        while idx < rem.shape[0]:
            chunk = min(n, rem.shape[0] - idx)
            folded[:chunk] += rem[idx:idx + chunk]
            idx += chunk
        return stereo * (1.0 - wet * 0.35) + folded * wet

    padded_dry = np.zeros((out_len, 2), dtype=np.float64)
    padded_dry[:n] = stereo
    result = padded_dry * (1.0 - wet * 0.30) + wet_sig * wet
    keep = min(out_len, n + int(sr * min(decay_s * 1.1, 2.3)))
    return result[:keep]


def _fade_edges(sig: np.ndarray, sr: int, fade_in_ms: float = 12.0, fade_out_ms: float = 40.0) -> np.ndarray:
    arr = sig.copy()
    n = arr.shape[0]
    fi = min(n // 4, int(sr * fade_in_ms / 1000.0))
    fo = min(n // 4, int(sr * fade_out_ms / 1000.0))
    if fi > 1:
        ramp = 0.5 - 0.5 * np.cos(np.linspace(0.0, np.pi, fi))
        arr[:fi] *= ramp[:, None] if arr.ndim == 2 else ramp
    if fo > 1:
        ramp = 0.5 + 0.5 * np.cos(np.linspace(0.0, np.pi, fo))
        arr[-fo:] *= ramp[:, None] if arr.ndim == 2 else ramp
    return arr


def _make_seamless_loop(sig: np.ndarray, sr: int, xfade_s: float = 1.2) -> np.ndarray:
    xf = min(sig.shape[0] // 4, int(sr * xfade_s))
    body = sig[:-xf].copy()
    tail = sig[-xf:]
    phase = np.linspace(0.0, np.pi * 0.5, xf)
    w_in = np.sin(phase)
    w_out = np.cos(phase)
    if sig.ndim == 2:
        w_in = w_in[:, None]
        w_out = w_out[:, None]
    body[:xf] = body[:xf] * w_in + tail * w_out
    return body


def _normalize_soft(data: np.ndarray, target_peak: float = 0.78) -> np.ndarray:
    arr = np.asarray(data, dtype=np.float64)
    if arr.ndim == 1:
        arr = arr - np.mean(arr)
    else:
        arr = arr - np.mean(arr, axis=0, keepdims=True)
    peak = float(np.max(np.abs(arr))) + 1e-9
    arr = arr * (target_peak / peak)
    return np.tanh(arr * 1.03) / math.tanh(1.03)


def _save_wav(name: str, data: np.ndarray, sr: int, target_peak: float = 0.78) -> Path:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    arr = _normalize_soft(data, target_peak)
    pcm = np.clip(arr * 32767.0, -32768, 32767).astype(np.int16)
    out_path = OUT_DIR / name
    wavfile.write(out_path, sr, pcm)
    return out_path


def _save_ogg(name: str, data: np.ndarray, sr: int, target_peak: float = 0.80, quality: int = 4) -> Path:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    arr = _normalize_soft(data, target_peak)
    pcm = np.clip(arr * 32767.0, -32768, 32767).astype(np.int16)
    ch = 1 if pcm.ndim == 1 else pcm.shape[1]
    out_path = OUT_DIR / name
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    cmd = [
        ffmpeg, "-y", "-v", "error",
        "-f", "s16le", "-ar", str(sr), "-ac", str(ch), "-i", "-",
        "-c:a", "libvorbis", "-q:a", str(quality),
        str(out_path),
    ]
    subprocess.run(cmd, input=pcm.tobytes(), check=True)
    return out_path


def _add_at(buf: np.ndarray, clip: np.ndarray, onset_s: float, sr: int) -> None:
    i0 = int(onset_s * sr)
    i1 = min(buf.shape[0], i0 + clip.shape[0])
    if i1 > i0:
        buf[i0:i1] += clip[:i1 - i0]


def _pan_mono(mono: np.ndarray, pan: float) -> np.ndarray:
    gl = math.cos((pan + 1.0) * math.pi * 0.25)
    gr = math.sin((pan + 1.0) * math.pi * 0.25)
    return np.stack([mono * gl, mono * gr], axis=1)


def _warm_felt_chime_note(freq: float, dur_s: float, sr: int, amp: float = 1.0) -> np.ndarray:
    """温润毛毡敲击钟琴单音（低泛音、慢起音，柔和如羊绒触键，绝不刺耳）。"""
    n = int(dur_s * sr)
    t = np.arange(n, dtype=np.float64) / sr
    attack = 1.0 - np.exp(-t * 95.0)
    partials = [
        (1.000, 1.00, 1.05),
        (2.001, 0.18, 2.20),
        (2.998, 0.04, 3.80),
    ]
    wave = np.zeros(n, dtype=np.float64)
    for ratio, gain, decay in partials:
        if freq * ratio < sr * 0.42:
            wave += gain * np.sin(2.0 * np.pi * freq * ratio * t) * np.exp(-t * decay)
    return _lowpass(wave * attack, min(1450.0, freq * 2.4), sr, order=2) * amp


# ==============================================================================
# 1. 全新丝绒高空微风环境音（24 秒无缝立体声 Ogg，彻底消除高频沙沙刺耳感）
# ==============================================================================

def generate_sky_wind_loop() -> Path:
    """极致柔和如丝绸般的高空云海微风（24.0 秒无缝立体声循环，核心频段 55~520Hz）。"""
    sr = SR_SFX
    target_dur = 24.0
    xfade_s = 2.0
    raw_dur = target_dur + xfade_s
    n = int(raw_dur * sr)
    t = np.arange(n, dtype=np.float64) / sr
    rng = np.random.default_rng(1101)

    stereo = np.zeros((n, 2), dtype=np.float64)
    for ch in range(2):
        # 1. 丝绒布朗底层云海气流（极度顺滑、零高频颗粒）
        brown = _colored_noise(n, rng, beta=2.1)
        deep_air = _bandpass(brown, 48.0, 220.0, sr, order=2)
        # 2. 柔润中低频高空微风呼吸（严格限制在 520Hz 以下，绝不嘶嘶作响）
        soft_pink = _colored_noise(n, rng, beta=1.7)
        gentle_breeze = _bandpass(soft_pink, 140.0, 500.0, sr, order=3)

        # 左右声道微微错相的慢速云海呼吸（每 12 秒 / 8 秒自然起伏）
        wave_a = 0.80 + 0.20 * np.sin(2.0 * np.pi * t / 12.0 + ch * 1.15)
        wave_b = 0.76 + 0.24 * np.sin(2.0 * np.pi * t / 8.0 + 0.9 + ch * 1.8)
        stereo[:, ch] = deep_air * 0.72 * wave_a + gentle_breeze * 0.46 * wave_b

    # 融入极少量（20%）深度低通柔化后的原版真实高空微风录音，增加自然呼吸真实感
    ref_wind = _load_file(REF_DIR / "station-wind.mp3", sr, start_s=0.0, dur_s=24.0)
    if ref_wind is not None and len(ref_wind) > 0:
        tiled = np.tile(ref_wind, (math.ceil(n / len(ref_wind)), 1))[:n]
        tiled = _zero_phase_hp(tiled, 55.0, sr, order=2)
        tiled = _zero_phase_lp(tiled, 460.0, sr, order=3)
        tiled /= (float(np.max(np.abs(tiled))) + 1e-9)
        stereo = stereo * 0.82 + tiled * 0.22

    # 最终零相位低通 620Hz 彻底截断任何可能刺耳的高频空气嘶鸣
    stereo = _zero_phase_hp(stereo, 44.0, sr, order=2)
    stereo = _zero_phase_lp(stereo, 620.0, sr, order=3)
    stereo = _stereo_widen(stereo, 1.18)
    looped = _make_seamless_loop(stereo, sr, xfade_s=xfade_s)
    return _save_ogg("sky_wind_loop.ogg", looped, sr, target_peak=0.72, quality=4)


# ==============================================================================
# 2. 全新真人原声治愈钢琴 BGM（Erik Satie - Gymnopédie No.1，公有领域完整 3 分钟！）
# ==============================================================================

def generate_cabin_bgm_loop() -> Path:
    """极致温柔治愈的真人原声钢琴配乐（萨蒂《吉诺佩蒂第一号》Public Domain 精修无缝循环）。"""
    sr = SR_MUSIC
    real_piano = _load_source("satie_gymnopedie1.ogg", sr, start_s=0.0, dur_s=181.0)
    if real_piano is None or len(real_piano) < sr * 30:
        raise RuntimeError("缺少公有领域原声钢琴底材 satie_gymnopedie1.ogg")

    # 1. 去除极低频录音室轰鸣（< 45Hz），并对 2.8kHz 以上做柔和毛毡滚降，使音色如月光般温润
    sig = _zero_phase_hp(real_piano, 45.0, sr, order=2)
    sig = _zero_phase_lp(sig, 2900.0, sr, order=2)

    # 2. 极其克制的软动态均衡（防止个别重音突兀，整体如云海般平稳柔缓）
    rms_val = float(np.sqrt(np.mean(sig ** 2))) + 1e-9
    sig = sig / (rms_val * 5.6)
    sig = np.tanh(sig * 0.85) / math.tanh(0.85)

    # 3. 融入极轻（16%）温暖大厅空气延展，让独奏钢琴自然呼吸于天空车站空间中
    sig = _velvet_reverb(sig, sr, decay_s=2.0, wet=0.16, wrap=True, seed=808, lp_hz=1800.0)
    sig = _zero_phase_lp(sig, 3200.0, sr, order=2)

    # 4. 首尾 2.5 秒温柔呼吸淡入淡出，循环回归时如乐章自然再起
    sig = _fade_edges(sig, sr, fade_in_ms=1600.0, fade_out_ms=2600.0)
    return _save_ogg("cabin_bgm_loop.ogg", sig, sr, target_peak=0.76, quality=3)


# ==============================================================================
# 3. 车厢温暖室内底噪（16 秒丝绒低频暖意循环，完全无 100Hz 嗡鸣与高频噪）
# ==============================================================================

def generate_cabin_ambience_loop() -> Path:
    """车厢室内温暖木质空气包裹感（16.0 秒无缝立体声循环，极度舒缓助眠）。"""
    sr = SR_SFX
    target_dur = 16.0
    xfade_s = 1.6
    raw_dur = target_dur + xfade_s
    n = int(raw_dur * sr)
    t = np.arange(n, dtype=np.float64) / sr
    rng = np.random.default_rng(707)

    stereo = np.zeros((n, 2), dtype=np.float64)
    breath = 0.88 + 0.12 * np.sin(2.0 * np.pi * t / 8.0)
    for ch in range(2):
        # 温暖低频木厢空气（极顺滑布朗噪声，完全限制在 240Hz 以下）
        warm_wood = _bandpass(_colored_noise(n, rng, beta=2.1), 46.0, 210.0, sr, order=3) * 0.82 * breath
        # 窗外隔着厚玻璃的遥远云风气韵（120~310Hz）
        distant_glass = _bandpass(_colored_noise(n, rng, beta=1.9), 120.0, 310.0, sr, order=3) * 0.24 * (
            0.84 + 0.16 * np.sin(2.0 * np.pi * t / 8.0 + ch * 1.4)
        )
        stereo[:, ch] = warm_wood + distant_glass

    # 融入少量深度柔化后的真实车厢内部录音（仅取 < 280Hz 温润低频质感）
    real_int = _load_source("suspension_rail_int.ogg", sr, start_s=6.0, dur_s=raw_dur)
    if real_int is not None and len(real_int) >= int(raw_dur * sr * 0.9):
        real_int = real_int[:n]
        real_int = _zero_phase_hp(real_int, 48.0, sr, order=2)
        real_int = _zero_phase_lp(real_int, 260.0, sr, order=3)
        real_int /= (float(np.max(np.abs(real_int))) + 1e-9)
        stereo = stereo * 0.68 + real_int * 0.36

    stereo = _zero_phase_lp(stereo, 300.0, sr, order=3)
    stereo = _stereo_widen(stereo, 1.10)
    looped = _make_seamless_loop(stereo, sr, xfade_s=xfade_s)
    return _save_wav("cabin_ambience_loop.wav", looped, sr, target_peak=0.68)


# ==============================================================================
# 4. 铁轨行驶低鸣（柔和厚重、彻底去除 379Hz 马达尖鸣，8 秒立体声无缝循环）
# ==============================================================================

def generate_rail_rumble_loop() -> Path:
    """深沉温润的云端列车行驶低鸣（8.0 秒立体声无缝循环，无任何电机尖啸）。"""
    sr = SR_SFX
    target_dur = 8.0
    xfade_s = 0.95
    raw_dur = target_dur + xfade_s
    n = int(raw_dur * sr)
    rng = np.random.default_rng(202)

    # 以深沉温暖的高架桥梁滚动低鸣为主（42~220Hz），丝滑厚重
    bridge_roll = np.stack([
        _bandpass(_colored_noise(n, rng, beta=1.9), 42.0, 210.0, sr, order=3),
        _bandpass(_colored_noise(n, rng, beta=1.9), 42.0, 210.0, sr, order=3),
    ], axis=1)

    # 融入深度去尖化后的真实空中列车底材（切掉 380Hz/780Hz/1265Hz 马达啸叫，仅取 < 290Hz 真实滚动起伏）
    real = _load_source("suspension_rail_ext.ogg", sr, start_s=14.0, dur_s=raw_dur)
    if real is not None and len(real) >= int(raw_dur * sr * 0.9):
        real = real[:n]
        real = _notch(real, 380.0, 2.2, sr)
        real = _notch(real, 760.0, 2.5, sr)
        real = _zero_phase_hp(real, 40.0, sr, order=2)
        real = _zero_phase_lp(real, 290.0, sr, order=3)
        real /= (float(np.max(np.abs(real))) + 1e-9)
    else:
        real = np.zeros((n, 2), dtype=np.float64)

    # 极克制柔和的深沉轨缝双拍（低通圆润，像远处绵软的列车韵律）
    clack = np.zeros((n, 2), dtype=np.float64)
    for b_idx, bt in enumerate([0.45, 1.72, 3.05, 4.38, 5.72, 7.05]):
        for dt_s, amp, f0 in [(0.0, 0.22, 82.0), (0.155, 0.16, 70.0)]:
            i0 = int((bt + dt_s) * sr)
            plen = int(0.13 * sr)
            if i0 + plen < n:
                pt = np.arange(plen) / sr
                thump = np.sin(2.0 * np.pi * f0 * pt) * (1.0 - np.exp(-pt * 140.0)) * np.exp(-pt * 28.0)
                clack[i0:i0 + plen] += _pan_mono(thump * amp, -0.10 if b_idx % 2 == 0 else 0.10)

    mix = bridge_roll * 0.62 + real * 0.44 + clack * 0.38
    mix = _zero_phase_lp(mix, 340.0, sr, order=3)
    mix = _stereo_widen(mix, 1.08)
    looped = _make_seamless_loop(mix, sr, xfade_s=xfade_s)
    return _save_wav("rail_rumble_loop.wav", looped, sr, target_peak=0.72)


# ==============================================================================
# 5. 柔和气刹泄压声（彻底削去刺耳高频嘶嘶声，温润如轻声叹息）
# ==============================================================================

def generate_air_brake() -> Path:
    """柔和温润的气刹泄压声（能量严格限制在 950Hz 以下，绝不刺耳）。"""
    sr = SR_SFX
    dur = 2.25
    n = int(dur * sr)
    t = np.arange(n, dtype=np.float64) / sr
    rng = np.random.default_rng(303)
    buf = np.zeros((n, 2), dtype=np.float64)

    # 1. 柔和低频制动落稳余响（无高频尖啸）
    stop_env = np.exp(-((t - 0.22) / 0.16) ** 2) * (t < 0.58)
    buf += _pan_mono(_bandpass(_colored_noise(n, rng, beta=1.8), 160.0, 540.0, sr, order=2) * stop_env * 0.28, -0.05)

    # 2. 深度低通柔化后的真实电车气阀采样
    real_hiss = _load_source("tram_door_hiss.ogg", sr, start_s=0.32, dur_s=0.75)
    if real_hiss is not None and len(real_hiss) > 0:
        real_hiss = _zero_phase_hp(real_hiss, 120.0, sr, order=2)
        real_hiss = _zero_phase_lp(real_hiss, 920.0, sr, order=3)
        real_hiss = _fade_edges(real_hiss, sr, 28.0, 240.0)
        real_hiss /= (float(np.max(np.abs(real_hiss))) + 1e-9)
        _add_at(buf, real_hiss * 0.44, 0.34, sr)

    # 3. 温润舒缓的低中频泄压气流（如叹息般逐渐消散）
    hiss_t = np.maximum(0.0, t - 0.38)
    hiss_env = (1.0 - np.exp(-hiss_t * 22.0)) * np.exp(-hiss_t * 2.15) * (t >= 0.38)
    for ch in range(2):
        soft_n = _colored_noise(n, rng, beta=1.6)
        mid_air = _bandpass(soft_n, 240.0, 820.0, sr, order=3) * 0.55
        low_air = _bandpass(_colored_noise(n, rng, beta=1.9), 110.0, 340.0, sr, order=2) * 0.45
        buf[:, ch] += (mid_air + low_air) * hiss_env

    wet = _velvet_reverb(buf, sr, decay_s=0.75, wet=0.22, wrap=False, seed=313, lp_hz=950.0)[:n]
    wet = _zero_phase_lp(wet, 1050.0, sr, order=3)
    wet = _fade_edges(wet, sr, 12.0, 140.0)
    return _save_wav("air_brake.wav", wet, sr, target_peak=0.72)


# ==============================================================================
# 6. 温润阻尼开关门与折梯展开/收起（100% 匹配 2.46s / 2.28s 动画）
# ==============================================================================

def _soft_latch(sr: int, body_hz: float, dur_s: float, rng: np.random.Generator, amp: float = 1.0) -> np.ndarray:
    n = int(dur_s * sr)
    t = np.arange(n, dtype=np.float64) / sr
    env_body = (1.0 - np.exp(-t * 260.0)) * np.exp(-t * 42.0)
    body = (0.76 * np.sin(2.0 * np.pi * body_hz * t) + 0.24 * np.sin(2.0 * np.pi * body_hz * 1.42 * t + 0.5)) * env_body
    touch = _bandpass(_colored_noise(n, rng, beta=1.7), 120.0, 780.0, sr, order=2) * np.exp(-t * 58.0) * 0.40
    return _lowpass((body * 0.62 + touch * 0.38), 950.0, sr, order=2) * amp


def _smooth_glide(n: int, sr: int, env: np.ndarray, low_hz: float, high_hz: float,
                  rng: np.random.Generator, amp: float = 1.0) -> np.ndarray:
    glide = _bandpass(_colored_noise(n, rng, beta=1.8), low_hz, high_hz, sr, order=3)
    warm = _bandpass(_colored_noise(n, rng, beta=2.0), 65.0, 180.0, sr, order=2) * 0.42
    return (glide + warm) * env * amp


def generate_door_deploy() -> Path:
    sr = SR_SFX
    dur = 2.46
    n = int(dur * sr)
    t = np.arange(n, dtype=np.float64) / sr
    rng = np.random.default_rng(404)
    buf = np.zeros((n, 2), dtype=np.float64)

    _add_at(buf, _pan_mono(_soft_latch(sr, 148.0, 0.13, rng, 0.46), -0.04), 0.04, sr)

    real_open = _load_source("tram_door_hiss.ogg", sr, start_s=0.25, dur_s=0.82)
    if real_open is not None and len(real_open) > 0:
        real_open = _zero_phase_hp(real_open, 110.0, sr, order=2)
        real_open = _zero_phase_lp(real_open, 900.0, sr, order=3)
        real_open = _fade_edges(real_open, sr, 55.0, 180.0)
        real_open /= (float(np.max(np.abs(real_open))) + 1e-9)
        _add_at(buf, real_open * 0.28, 0.08, sr)

    door_env = np.sin(np.clip((t - 0.08) / 0.84, 0.0, 1.0) * np.pi) ** 1.45
    buf += _pan_mono(_smooth_glide(n, sr, door_env, 130.0, 560.0, rng, amp=0.38), 0.0)
    _add_at(buf, _pan_mono(_soft_latch(sr, 122.0, 0.15, rng, 0.40), 0.03), 0.68, sr)

    rail_env = np.sin(np.clip((t - 0.78) / 1.38, 0.0, 1.0) * np.pi) ** 1.4
    buf += _pan_mono(_smooth_glide(n, sr, rail_env, 115.0, 480.0, rng, amp=0.30), -0.02)
    for onset, hz, amp, pan in [(1.12, 138.0, 0.20, -0.05), (1.52, 126.0, 0.22, 0.04), (1.88, 116.0, 0.24, -0.02)]:
        _add_at(buf, _pan_mono(_soft_latch(sr, hz, 0.12, rng, amp), pan), onset, sr)

    _add_at(buf, _pan_mono(_soft_latch(sr, 98.0, 0.22, rng, 0.64), 0.0), 2.20, sr)

    buf = _velvet_reverb(buf, sr, decay_s=0.50, wet=0.20, wrap=False, seed=414, lp_hz=1100.0)[:n]
    buf = _zero_phase_lp(buf, 1100.0, sr, order=3)
    buf = _fade_edges(buf, sr, 10.0, 95.0)
    return _save_wav("door_deploy.wav", buf, sr, target_peak=0.72)


def generate_door_retract() -> Path:
    sr = SR_SFX
    dur = 2.28
    n = int(dur * sr)
    t = np.arange(n, dtype=np.float64) / sr
    rng = np.random.default_rng(505)
    buf = np.zeros((n, 2), dtype=np.float64)

    _add_at(buf, _pan_mono(_soft_latch(sr, 128.0, 0.12, rng, 0.34), 0.03), 0.04, sr)
    rail_env = np.sin(np.clip((t - 0.10) / 1.28, 0.0, 1.0) * np.pi) ** 1.4
    buf += _pan_mono(_smooth_glide(n, sr, rail_env, 120.0, 500.0, rng, amp=0.30), 0.0)
    for onset, hz, amp, pan in [(0.42, 120.0, 0.20, -0.04), (0.82, 132.0, 0.22, 0.04), (1.16, 144.0, 0.22, -0.02)]:
        _add_at(buf, _pan_mono(_soft_latch(sr, hz, 0.11, rng, amp), pan), onset, sr)

    _add_at(buf, _pan_mono(_soft_latch(sr, 118.0, 0.14, rng, 0.42), -0.03), 1.38, sr)

    real_close = _load_source("tram_door_hiss.ogg", sr, start_s=0.35, dur_s=0.62)
    if real_close is not None and len(real_close) > 0:
        real_close = _zero_phase_hp(real_close, 110.0, sr, order=2)
        real_close = _zero_phase_lp(real_close, 860.0, sr, order=3)
        real_close = _fade_edges(real_close, sr, 55.0, 150.0)
        real_close /= (float(np.max(np.abs(real_close))) + 1e-9)
        _add_at(buf, real_close * 0.26, 1.46, sr)

    close_env = np.sin(np.clip((t - 1.46) / 0.64, 0.0, 1.0) * np.pi) ** 1.35
    buf += _pan_mono(_smooth_glide(n, sr, close_env, 110.0, 460.0, rng, amp=0.34), 0.0)
    _add_at(buf, _pan_mono(_soft_latch(sr, 102.0, 0.21, rng, 0.64), 0.0), 2.06, sr)

    buf = _velvet_reverb(buf, sr, decay_s=0.50, wet=0.20, wrap=False, seed=515, lp_hz=1100.0)[:n]
    buf = _zero_phase_lp(buf, 1100.0, sr, order=3)
    buf = _fade_edges(buf, sr, 10.0, 90.0)
    return _save_wav("door_retract.wav", buf, sr, target_peak=0.72)


# ==============================================================================
# 7. 温润进站钟琴与发车远笛（与萨蒂《吉诺佩蒂第一号》D大调/G大调柔和契合！）
# ==============================================================================

def generate_arrival_chime() -> Path:
    """极度温润的毛毡钟琴进站三音（D4 -> A4 -> F#4，低八度柔润且与萨蒂钢琴调性完美和谐）。"""
    sr = SR_CHIME
    dur = 3.8
    buf = np.zeros((int(dur * sr), 2), dtype=np.float64)
    # D 大调温润中音区（293Hz ~ 587Hz，完全避开刺耳高音区，与 Gymnopédie No.1 和声融为一体）
    events = [
        (0.06, 293.66, 2.5, 0.78, -0.18),   # D4
        (0.56, 440.00, 2.5, 0.72, 0.14),    # A4
        (1.08, 369.99, 2.7, 0.88, -0.05),   # F#4
        (1.22, 587.33, 2.2, 0.22, 0.18),    # D5 极轻柔泛音微光
    ]
    for onset, freq, ndur, amp, pan in events:
        note = _warm_felt_chime_note(freq, ndur, sr, amp)
        _add_at(buf, _pan_mono(note, pan), onset, sr)

    wet = _velvet_reverb(buf, sr, decay_s=2.2, wet=0.42, wrap=False, seed=101, lp_hz=1400.0)
    wet = _zero_phase_lp(wet, 1600.0, sr, order=2)
    wet = _fade_edges(wet, sr, 14.0, 260.0)
    return _save_wav("chime_arrival.wav", wet, sr, target_peak=0.74)


def generate_departure_chime() -> Path:
    """柔和温润的发车二音与遥远云端蒸汽暖笛（D 大调，浑厚梦幻绝不尖锐）。"""
    sr = SR_CHIME
    dur = 4.4
    buf = np.zeros((int(dur * sr), 2), dtype=np.float64)

    for onset, freq, amp, pan in [
        (0.06, 329.63, 0.56, -0.15),  # E4
        (0.56, 440.00, 0.70, 0.12),   # A4
    ]:
        _add_at(buf, _pan_mono(_warm_felt_chime_note(freq, 2.4, sr, amp), pan), onset, sr)

    # 真实蒸汽鸣笛降调至浑厚温暖中低音区（降 7 半音 + 900Hz 柔和低通 = 遥远云海暖笛）
    whistle = _load_source("steam_whistle.ogg", sr, start_s=4.0, dur_s=2.4)
    if whistle is not None and len(whistle) > 0:
        whistle = _pitch_shift_resample(whistle, -7.0)
        whistle = _zero_phase_hp(whistle, 180.0, sr, order=2)
        whistle = _zero_phase_lp(whistle, 920.0, sr, order=3)
        w_n = min(len(whistle), int(2.8 * sr))
        whistle = _fade_edges(whistle[:w_n], sr, 480.0, 1050.0)
        whistle /= (float(np.max(np.abs(whistle))) + 1e-9)
        _add_at(buf, _stereo_widen(whistle, 1.18) * 0.36, 0.90, sr)

    wet = _velvet_reverb(buf, sr, decay_s=2.5, wet=0.48, wrap=False, seed=166, lp_hz=1200.0)
    wet = _zero_phase_lp(wet, 1300.0, sr, order=3)
    wet = _fade_edges(wet, sr, 18.0, 320.0)
    return _save_wav("chime_departure.wav", wet, sr, target_peak=0.72)


# ==============================================================================
# 8. 温润远方高山钟塔报时（削去 1.3kHz 金属尖峰，浑厚悠远）
# ==============================================================================

def _tower_bell_warm_body(freq: float, dur_s: float, sr: int, amp: float = 1.0) -> np.ndarray:
    n = int(dur_s * sr)
    t = np.arange(n, dtype=np.float64) / sr
    attack = 1.0 - np.exp(-t * 65.0)
    partials = [
        (0.50, 0.56, 0.34),
        (1.00, 1.00, 0.56),
        (1.198, 0.30, 0.85),
        (1.502, 0.18, 1.15),
    ]
    wave = np.zeros(n, dtype=np.float64)
    for ratio, gain, decay in partials:
        s = 0.6 * np.sin(2.0 * np.pi * freq * ratio * t) + 0.4 * np.sin(2.0 * np.pi * freq * ratio * 1.0014 * t + 0.4)
        wave += gain * s * np.exp(-t * decay)
    return _lowpass(wave * attack, 880.0, sr, order=2) * amp


def generate_clock_chimes() -> list[Path]:
    sr = SR_CHIME
    main_strike_1 = _load_source("wengen_tower_clock.ogg", sr, start_s=15.42, dur_s=2.68)
    main_strike_2 = _load_source("wengen_tower_clock.ogg", sr, start_s=18.18, dur_s=2.65)

    def _velvet_bell(clip: np.ndarray | None, fo_ms: float = 700.0) -> np.ndarray | None:
        if clip is None or len(clip) < int(0.5 * sr):
            return None
        c = _zero_phase_hp(clip, 160.0, sr, order=3)
        # 彻底削去 1313Hz 尖锐敲击金属峰，保留浑厚温暖钟鸣
        c = _zero_phase_lp(c, 840.0, sr, order=3)
        c = _fade_edges(c, sr, 28.0, fo_ms)
        c /= (float(np.max(np.abs(c))) + 1e-9)
        return _stereo_widen(c, 1.15)

    m1 = _velvet_bell(main_strike_1, 720.0)
    m2 = _velvet_bell(main_strike_2, 860.0)

    # 整点：柔和低音引钟 + 两声浑厚高山远钟
    buf_h = np.zeros((int(6.2 * sr), 2), dtype=np.float64)
    _add_at(buf_h, _pan_mono(_tower_bell_warm_body(330.0, 2.4, sr, 0.36), -0.15), 0.08, sr)
    if m1 is not None and m2 is not None:
        _add_at(buf_h, m1 * 0.66, 1.45, sr)
        _add_at(buf_h, _pan_mono(_tower_bell_warm_body(252.0, 3.2, sr, 0.56), 0.05), 1.46, sr)
        _add_at(buf_h, m2 * 0.72, 3.25, sr)
        _add_at(buf_h, _pan_mono(_tower_bell_warm_body(252.0, 3.4, sr, 0.62), -0.04), 3.26, sr)
    else:
        _add_at(buf_h, _pan_mono(_tower_bell_warm_body(261.63, 3.8, sr, 0.90), 0.0), 1.45, sr)

    wet_h = _velvet_reverb(buf_h, sr, decay_s=2.8, wet=0.52, wrap=False, seed=606, lp_hz=1050.0)
    wet_h = _zero_phase_lp(wet_h, 1100.0, sr, order=3)
    wet_h = _fade_edges(wet_h, sr, 18.0, 360.0)
    p_hour = _save_wav("clock_chime_hour.wav", wet_h, sr, target_peak=0.72)

    # 半点：悠远柔和一声主钟
    buf_m = np.zeros((int(4.2 * sr), 2), dtype=np.float64)
    if m1 is not None:
        _add_at(buf_m, m1 * 0.68, 0.06, sr)
        _add_at(buf_m, _pan_mono(_tower_bell_warm_body(252.0, 3.6, sr, 0.56), 0.02), 0.07, sr)
    else:
        _add_at(buf_m, _pan_mono(_tower_bell_warm_body(330.0, 3.6, sr, 0.85), 0.0), 0.06, sr)
    wet_m = _velvet_reverb(buf_m, sr, decay_s=2.6, wet=0.50, wrap=False, seed=607, lp_hz=1050.0)
    wet_m = _zero_phase_lp(wet_m, 1100.0, sr, order=3)
    wet_m = _fade_edges(wet_m, sr, 18.0, 340.0)
    p_half = _save_wav("clock_chime_half.wav", wet_m, sr, target_peak=0.70)
    return [p_hour, p_half]


# ==============================================================================
# 9. 极轻柔的站台暖音风铃 & 丝绒穿云过渡（零高频刺耳）
# ==============================================================================

def generate_ambient_wind_chime() -> Path:
    """极克制温润的木质/暖音风铃点缀（与萨蒂钢琴 D 大调柔和融合，绝无尖锐金属声）。"""
    sr = SR_CHIME
    dur = 4.6
    buf = np.zeros((int(dur * sr), 2), dtype=np.float64)
    # 稀疏轻盈的三声极柔低中音泛音微光（A4 -> F#4 -> D5，极其轻缓）
    for onset, freq, amp, pan in [
        (0.12, 440.00, 0.58, -0.22),
        (0.86, 369.99, 0.48, 0.20),
        (1.72, 587.33, 0.34, -0.08),
    ]:
        _add_at(buf, _pan_mono(_warm_felt_chime_note(freq, 2.8, sr, amp), pan), onset, sr)

    wet = _velvet_reverb(buf, sr, decay_s=2.4, wet=0.52, wrap=False, seed=902, lp_hz=1250.0)
    wet = _zero_phase_lp(wet, 1400.0, sr, order=3)
    wet = _fade_edges(wet, sr, 45.0, 480.0)
    return _save_wav("ambient_wind_chime.wav", wet, sr, target_peak=0.68)


def generate_whoosh_entrance() -> Path:
    """点击「进入车站」的丝绒穿云微风过渡（全频低于 480Hz，温暖柔滑如穿过暖云）。"""
    sr = SR_SFX
    dur = 4.10
    n = int(dur * sr)
    t = np.arange(n, dtype=np.float64) / sr
    rng = np.random.default_rng(955)

    u = np.clip(t / 3.85, 0.0, 1.0)
    swell = (np.sin(u * np.pi) ** 1.5) * np.exp(-np.maximum(0.0, t - 2.2) * 1.1)

    stereo = np.zeros((n, 2), dtype=np.float64)
    for ch in range(2):
        air_lo = _bandpass(_colored_noise(n, rng, beta=2.1), 52.0, 210.0, sr, order=3) * 0.78
        air_mid = _bandpass(_colored_noise(n, rng, beta=1.9), 150.0, 420.0, sr, order=3) * 0.42
        stereo[:, ch] = (air_lo + air_mid) * swell

    stereo = _zero_phase_lp(stereo, 480.0, sr, order=3)
    stereo = _stereo_widen(stereo, 1.18)
    stereo = _fade_edges(stereo, sr, 180.0, 620.0)
    return _save_wav("whoosh_entrance.wav", stereo, sr, target_peak=0.70)


def write_sources_doc() -> None:
    manifest_path = SRC_DIR / "manifest.json"
    if not manifest_path.exists():
        return
    records = json.loads(manifest_path.read_text(encoding="utf-8"))
    lines = [
        "# 开源真实音频底材来源与许可说明",
        "",
        "以下免费开源录音素材来自 Wikimedia Commons，仅存放于 `assets/audio_sources/`（已通过 `.gdignore` 排除在游戏打包之外），",
        "经 `tools/generate_soundscape.py` 温润低通、降噪与大厅混响精修后生成项目内的轻量化柔和声景资产：",
        "",
        "| 本地文件 | 原始条目 | 许可证 | 页面链接 |",
        "| :--- | :--- | :---: | :--- |",
    ]
    for r in records:
        lines.append(f"| `{r['file']}` | {r['title']} | {r['license']} | {r['url']} |")
    lines.append("")
    (SRC_DIR / "SOURCES.md").write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    # 清理不再使用的刺耳鸟鸣资产
    for obsolete in ("ambient_birds_distant.wav", "ambient_birds_distant.wav.import", "cabin_bgm_loop.wav", "cabin_bgm_loop.wav.import"):
        p = OUT_DIR / obsolete
        if p.exists():
            p.unlink()

    generated: list[Path] = [
        generate_sky_wind_loop(),
        generate_cabin_bgm_loop(),
        generate_cabin_ambience_loop(),
        generate_rail_rumble_loop(),
        generate_air_brake(),
        generate_door_deploy(),
        generate_door_retract(),
        generate_arrival_chime(),
        generate_departure_chime(),
        *generate_clock_chimes(),
        generate_ambient_wind_chime(),
        generate_whoosh_entrance(),
    ]
    write_sources_doc()

    total_kb = sum(p.stat().st_size for p in generated) / 1024.0
    print(f"Generated {len(generated)} velvet-soft audio files in {OUT_DIR} (total on disk: {total_kb:.1f} KB)")
    for p in generated:
        print(f"  - {p.name:28s} {p.stat().st_size / 1024.0:7.1f} KB")


if __name__ == "__main__":
    main()
