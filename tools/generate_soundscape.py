"""为 LIMINAL 天空车站合成方案二所需的定制声景与事件音效资源。

生成轻量化、无毛刺、贴合云端暮光车站气质的 WAV 音频文件至 assets/audio/。
运行方式：
    python tools/generate_soundscape.py
"""

from __future__ import annotations

import math
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, filtfilt, lfilter


ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "assets" / "audio"
SR_SFX = 24000
SR_MUSIC = 32000


def _ensure_stereo(sig: np.ndarray) -> np.ndarray:
    if sig.ndim == 1:
        return np.stack([sig, sig], axis=1)
    return sig


def _lowpass(sig: np.ndarray, cutoff: float, sr: int, order: int = 2) -> np.ndarray:
    nyq = sr * 0.5
    wn = np.clip(cutoff / nyq, 1e-4, 0.99)
    b, a = butter(order, wn, btype="low")
    if sig.ndim == 1:
        return lfilter(b, a, sig)
    return np.stack([lfilter(b, a, sig[:, 0]), lfilter(b, a, sig[:, 1])], axis=1)


def _bandpass(sig: np.ndarray, low: float, high: float, sr: int, order: int = 2) -> np.ndarray:
    nyq = sr * 0.5
    wl = np.clip(low / nyq, 1e-4, 0.98)
    wh = np.clip(high / nyq, wl + 1e-4, 0.99)
    b, a = butter(order, [wl, wh], btype="band")
    if sig.ndim == 1:
        return lfilter(b, a, sig)
    return np.stack([lfilter(b, a, sig[:, 0]), lfilter(b, a, sig[:, 1])], axis=1)


def _highpass(sig: np.ndarray, cutoff: float, sr: int, order: int = 2) -> np.ndarray:
    nyq = sr * 0.5
    wn = np.clip(cutoff / nyq, 1e-4, 0.99)
    b, a = butter(order, wn, btype="high")
    if sig.ndim == 1:
        return lfilter(b, a, sig)
    return np.stack([lfilter(b, a, sig[:, 0]), lfilter(b, a, sig[:, 1])], axis=1)


def _pink_noise(n: int, rng: np.random.Generator) -> np.ndarray:
    """基于频域 1/f 整形生成顺滑的粉红噪声。"""
    white = rng.standard_normal(n)
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n)
    freqs[0] = 1.0
    spec /= np.sqrt(freqs)
    spec[0] = 0.0
    pink = np.fft.irfft(spec, n=n)
    peak = np.max(np.abs(pink)) + 1e-9
    return pink / peak


def _hall_reverb(sig: np.ndarray, sr: int, decay_s: float = 1.6, wet: float = 0.38,
                 wrap: bool = False, seed: int = 42) -> np.ndarray:
    """为空旷玻璃拱顶大厅构建温暖自然的立体声卷积混响。"""
    rng = np.random.default_rng(seed)
    stereo = _ensure_stereo(sig.astype(np.float64))
    n = stereo.shape[0]
    ir_len = int(sr * min(decay_s * 1.45, 3.6))
    t = np.arange(ir_len, dtype=np.float64) / sr

    ir = np.zeros((ir_len, 2), dtype=np.float64)
    # 早期建筑反射（拱顶与两侧柱廊）
    early_taps = [
        (0.017, 0.34, 0.24),
        (0.031, 0.22, 0.31),
        (0.049, 0.25, 0.19),
        (0.073, 0.16, 0.21),
        (0.109, 0.14, 0.12),
    ]
    for delay_s, gl, gr in early_taps:
        idx = int(delay_s * sr)
        if idx < ir_len:
            ir[idx, 0] += gl
            ir[idx, 1] += gr

    # 温暖扩散尾音（随时间自然滚降高频）
    env = np.exp(-t * (5.2 / max(decay_s, 0.2))) * (1.0 - np.exp(-t * 48.0))
    for ch in range(2):
        tail = rng.standard_normal(ir_len) * env
        tail = _lowpass(tail, 3600.0, sr, order=2)
        ir[:, ch] += tail * 0.20

    # FFT 卷积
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
        # 循环音频将混响尾音折叠回开头，实现绝对无缝循环
        folded = wet_sig[:n].copy()
        rem = wet_sig[n:]
        idx = 0
        while idx < rem.shape[0]:
            chunk = min(n, rem.shape[0] - idx)
            folded[:chunk] += rem[idx:idx + chunk]
            idx += chunk
        result = stereo * (1.0 - wet * 0.45) + folded * wet
    else:
        padded_dry = np.zeros((out_len, 2), dtype=np.float64)
        padded_dry[:n] = stereo
        result = padded_dry * (1.0 - wet * 0.35) + wet_sig * wet
        # 裁剪到自然结束
        keep = min(out_len, n + int(sr * min(decay_s * 0.9, 1.8)))
        result = result[:keep]

    return result


def _save_wav(name: str, data: np.ndarray, sr: int, target_peak: float = 0.85) -> Path:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    arr = np.asarray(data, dtype=np.float64)
    # 轻微软限幅防削波
    peak = float(np.max(np.abs(arr))) + 1e-9
    arr = arr * (target_peak / peak)
    arr = np.tanh(arr * 1.05) / math.tanh(1.05)
    # 首尾 3ms 防咔嗒微淡入淡出（非严格循环时）
    pcm = np.clip(arr * 32767.0, -32768, 32767).astype(np.int16)
    out_path = OUT_DIR / name
    wavfile.write(out_path, sr, pcm)
    return out_path


def _fade_edges(sig: np.ndarray, sr: int, fade_in_ms: float = 4.0, fade_out_ms: float = 18.0) -> np.ndarray:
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


def _make_seamless_loop(sig: np.ndarray, sr: int, xfade_s: float = 0.35) -> np.ndarray:
    """通过首尾等功率交叉淡化，使循环音轨绝对无接缝。"""
    xf = min(sig.shape[0] // 5, int(sr * xfade_s))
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


def _celesta_note(freq: float, dur_s: float, sr: int, amp: float = 1.0) -> np.ndarray:
    """合成清透温暖的站台钟琴 / 钢片琴单音。"""
    n = int(dur_s * sr)
    t = np.arange(n, dtype=np.float64) / sr
    # 软毛毡敲击包络
    attack = 1.0 - np.exp(-t * 210.0)
    partials = [
        (1.0, 1.00, 1.35),
        (2.001, 0.32, 2.30),
        (2.998, 0.14, 3.60),
        (4.005, 0.06, 5.20),
        (5.43, 0.025, 8.50),
    ]
    wave = np.zeros(n, dtype=np.float64)
    for ratio, gain, decay in partials:
        if freq * ratio < sr * 0.45:
            wave += gain * np.sin(2.0 * np.pi * freq * ratio * t) * np.exp(-t * decay)
    # 极微弱毛毡敲击瞬态
    hit = np.sin(2.0 * np.pi * freq * 1.5 * t) * np.exp(-t * 68.0) * 0.14
    return (wave * attack + hit) * amp


def _felt_piano_note(freq: float, dur_s: float, sr: int, amp: float = 1.0) -> np.ndarray:
    """合成温暖柔和的毛毡钢琴（Felt Piano）单音。"""
    n = int(dur_s * sr)
    t = np.arange(n, dtype=np.float64) / sr
    attack = 1.0 - np.exp(-t * 85.0)
    partials = [
        (1.0, 1.00, 0.55),
        (2.0005, 0.42, 0.95),
        (3.001, 0.16, 1.65),
        (4.003, 0.06, 2.60),
        (5.008, 0.02, 4.10),
    ]
    wave = np.zeros(n, dtype=np.float64)
    for ratio, gain, decay in partials:
        if freq * ratio < sr * 0.42:
            # 轻微双弦拍频带来真实钢琴温暖厚度
            detune = 1.0 + 0.0006 * ratio
            s1 = np.sin(2.0 * np.pi * freq * ratio * t)
            s2 = np.sin(2.0 * np.pi * freq * ratio * detune * t + 0.35)
            wave += gain * 0.5 * (s1 + s2) * np.exp(-t * decay)
    wave *= attack
    return _lowpass(wave, min(2600.0, freq * 5.2), sr, order=2) * amp


def generate_arrival_chime() -> Path:
    """进站提示：温柔的三音阶站台钟琴（E5 -> B5 -> G#5 + 轻盈 D#6 微光）。"""
    sr = SR_MUSIC
    dur = 3.2
    buf = np.zeros((int(dur * sr), 2), dtype=np.float64)
    events = [
        (0.04, 659.25, 1.9, 0.85, -0.18),   # E5
        (0.46, 987.77, 2.0, 0.78, 0.14),    # B5
        (0.92, 830.61, 2.2, 0.92, -0.05),   # G#5
        (1.06, 1244.51, 1.8, 0.24, 0.22),   # D#6 极轻泛音点缀
    ]
    for onset, freq, ndur, amp, pan in events:
        note = _celesta_note(freq, ndur, sr, amp)
        i0 = int(onset * sr)
        i1 = min(buf.shape[0], i0 + note.shape[0])
        seg = note[:i1 - i0]
        gl = math.cos((pan + 1.0) * math.pi * 0.25)
        gr = math.sin((pan + 1.0) * math.pi * 0.25)
        buf[i0:i1, 0] += seg * gl
        buf[i0:i1, 1] += seg * gr
    wet = _hall_reverb(buf, sr, decay_s=1.8, wet=0.42, wrap=False, seed=101)
    wet = _fade_edges(wet, sr, 4.0, 120.0)
    return _save_wav("chime_arrival.wav", wet, sr, target_peak=0.82)


def generate_rail_rumble_loop() -> Path:
    """由远及近的铁轨低鸣与转向架节拍（无缝循环）。"""
    sr = SR_SFX
    dur = 4.35  # 留出 0.35s 交叉淡化，最终 4.0s
    n = int(dur * sr)
    t = np.arange(n, dtype=np.float64) / sr
    rng = np.random.default_rng(202)

    pink = _pink_noise(n, rng)
    rumble_low = _bandpass(pink, 36.0, 135.0, sr, order=2) * 1.15
    rail_sing = _bandpass(rng.standard_normal(n), 180.0, 520.0, sr, order=2) * 0.16
    # 轻微轮轨共振谐波
    wheel_hum = (
        0.16 * np.sin(2.0 * np.pi * 64.0 * t + 0.4 * np.sin(2.0 * np.pi * 0.5 * t))
        + 0.09 * np.sin(2.0 * np.pi * 128.0 * t)
    )

    # 柔和钢轨接缝双拍（每 1.0s 一组轻柔 da-dum）
    clack = np.zeros(n, dtype=np.float64)
    for beat in np.arange(0.18, dur - 0.1, 1.0):
        for dt, amp, f0 in [(0.0, 0.36, 98.0), (0.14, 0.28, 86.0)]:
            i0 = int((beat + dt) * sr)
            plen = int(0.11 * sr)
            if i0 + plen < n:
                pt = np.arange(plen) / sr
                thump = np.sin(2.0 * np.pi * f0 * pt) * np.exp(-pt * 34.0)
                click = _bandpass(rng.standard_normal(plen), 280.0, 900.0, sr) * np.exp(-pt * 52.0) * 0.45
                clack[i0:i0 + plen] += (thump + click) * amp

    sig = rumble_low + rail_sing + wheel_hum + clack
    sig = _lowpass(sig, 820.0, sr, order=2)
    looped = _make_seamless_loop(sig, sr, xfade_s=0.35)
    return _save_wav("rail_rumble_loop.wav", looped, sr, target_peak=0.80)


def generate_air_brake() -> Path:
    """列车停稳时的轻柔气刹泄压声。"""
    sr = SR_SFX
    dur = 2.15
    n = int(dur * sr)
    t = np.arange(n, dtype=np.float64) / sr
    rng = np.random.default_rng(303)

    # 1. 最后半秒温柔闸瓦止停余响（柔和、不尖锐）
    shoe_env = np.exp(-((t - 0.24) / 0.18) ** 2) * (t < 0.62)
    shoe_raw = _bandpass(rng.standard_normal(n), 760.0, 1450.0, sr, order=2)
    shoe_tone = np.sin(2.0 * np.pi * (920.0 - 210.0 * t) * t) * 0.16
    shoe = (shoe_raw * 0.26 + shoe_tone * 0.14) * shoe_env

    # 2. 气阀释放轻咔机械声（约 0.42s）
    valve = np.zeros(n, dtype=np.float64)
    v0 = int(0.42 * sr)
    vlen = int(0.09 * sr)
    vt = np.arange(vlen) / sr
    valve[v0:v0 + vlen] = (
        np.sin(2.0 * np.pi * 195.0 * vt) * np.exp(-vt * 55.0) * 0.55
        + _bandpass(rng.standard_normal(vlen), 600.0, 2100.0, sr) * np.exp(-vt * 75.0) * 0.35
    )

    # 3. 绵长轻柔的压缩空气泄压嘶鸣（频段随气压降低柔和下滑）
    hiss_t = np.maximum(0.0, t - 0.45)
    hiss_env = (1.0 - np.exp(-hiss_t * 36.0)) * np.exp(-hiss_t * 2.25) * (t >= 0.45)
    noise = rng.standard_normal(n)
    hiss_hi = _bandpass(noise, 1400.0, 3900.0, sr, order=2)
    hiss_mid = _bandpass(noise, 520.0, 1650.0, sr, order=2)
    hiss_low = _bandpass(noise, 160.0, 560.0, sr, order=2)
    blend_hi = np.exp(-hiss_t * 2.8)
    hiss = (hiss_hi * 0.45 * blend_hi + hiss_mid * 0.62 + hiss_low * 0.38) * hiss_env

    sig = _fade_edges(shoe + valve + hiss, sr, 5.0, 80.0)
    return _save_wav("air_brake.wav", sig, sr, target_peak=0.80)


def _soft_latch(sr: int, body_hz: float, dur_s: float, rng: np.random.Generator, amp: float = 1.0) -> np.ndarray:
    """精密阻尼机械锁舌与厚实木/铜缓冲落位声（无尖锐电子蜂鸣感）。"""
    n = int(dur_s * sr)
    t = np.arange(n, dtype=np.float64) / sr
    # 低中频沉稳阻尼主体（极快衰减，像厚实黄铜门锁或液压缓冲轻落）
    env_body = (1.0 - np.exp(-t * 420.0)) * np.exp(-t * 48.0)
    body = (
        0.72 * np.sin(2.0 * np.pi * body_hz * t)
        + 0.28 * np.sin(2.0 * np.pi * body_hz * 1.48 * t + 0.6)
    ) * env_body
    # 柔和短促的宽频接触声（彻底低通至 1900Hz 以内，绝不刺耳）
    pink = _pink_noise(n, rng)
    touch = _bandpass(pink, 140.0, 1450.0, sr, order=2) * np.exp(-t * 68.0) * 0.55
    return _lowpass((body * 0.58 + touch * 0.42), 1850.0, sr, order=2) * amp


def _smooth_air_glide(n: int, sr: int, env: np.ndarray, low_hz: float, high_hz: float,
                      rng: np.random.Generator, amp: float = 1.0) -> np.ndarray:
    """精密气动门与静音轴承滑轨的丝滑气流/摩擦声。"""
    pink = _pink_noise(n, rng)
    glide = _bandpass(pink, low_hz, high_hz, sr, order=2)
    # 叠加极柔和的微暖低频承载
    warm = _bandpass(_pink_noise(n, rng), 75.0, 210.0, sr, order=2) * 0.35
    return (glide + warm) * env * amp


def _add_at(buf: np.ndarray, clip: np.ndarray, onset_s: float, sr: int) -> None:
    i0 = int(onset_s * sr)
    i1 = min(buf.shape[0], i0 + clip.shape[0])
    if i1 > i0:
        buf[i0:i1] += clip[:i1 - i0]


def generate_door_deploy() -> Path:
    """车门开启与折梯展开（2.44s，精密柔和的欧陆气动门与静音液压折梯质感）。"""
    sr = SR_SFX
    dur = 2.46
    n = int(dur * sr)
    t = np.arange(n, dtype=np.float64) / sr
    rng = np.random.default_rng(404)
    buf = np.zeros(n, dtype=np.float64)

    # 0.04s 门锁轻柔释放（微暖单下轻“嗒”）
    _add_at(buf, _soft_latch(sr, 165.0, 0.11, rng, 0.48), 0.04, sr)

    # 0.10~0.92s 丝滑气动门平稳滑开（柔和空气释放感，无高频刺耳噪声）
    door_env = np.sin(np.clip((t - 0.08) / 0.84, 0.0, 1.0) * np.pi) ** 1.4
    buf += _smooth_air_glide(n, sr, door_env, 190.0, 860.0, rng, amp=0.46)

    # 0.68s 踏步盒翻盖平顺放下
    _add_at(buf, _soft_latch(sr, 132.0, 0.14, rng, 0.42), 0.68, sr)

    # 0.80~2.15s 静音阻尼滑轨载着折梯平顺伸展，点缀极轻柔的渐次缓冲轻落
    rail_env = np.sin(np.clip((t - 0.78) / 1.38, 0.0, 1.0) * np.pi) ** 1.35
    buf += _smooth_air_glide(n, sr, rail_env, 150.0, 680.0, rng, amp=0.34)
    for onset, hz, amp in [(1.12, 155.0, 0.22), (1.52, 140.0, 0.24), (1.88, 128.0, 0.26)]:
        _add_at(buf, _soft_latch(sr, hz, 0.11, rng, amp), onset, sr)

    # 2.20s 踏梯稳妥缓冲到位（沉稳温润的一声轻“咚”）
    _add_at(buf, _soft_latch(sr, 108.0, 0.20, rng, 0.68), 2.20, sr)

    buf = _lowpass(buf, 2200.0, sr, order=2)
    buf = _hall_reverb(buf, sr, decay_s=0.42, wet=0.16, wrap=False, seed=414).mean(axis=1)[:n]
    buf = _fade_edges(buf, sr, 8.0, 80.0)
    return _save_wav("door_deploy.wav", buf, sr, target_peak=0.72)


def generate_door_retract() -> Path:
    """折梯收起与车门关闭（2.28s，丝滑阻尼收拢与厚实门封闭合质感）。"""
    sr = SR_SFX
    dur = 2.28
    n = int(dur * sr)
    t = np.arange(n, dtype=np.float64) / sr
    rng = np.random.default_rng(505)
    buf = np.zeros(n, dtype=np.float64)

    # 0.04s 踏梯轻柔起升
    _add_at(buf, _soft_latch(sr, 140.0, 0.11, rng, 0.36), 0.04, sr)

    # 0.12~1.38s 静音滑轨平缓收拢折梯
    rail_env = np.sin(np.clip((t - 0.10) / 1.28, 0.0, 1.0) * np.pi) ** 1.35
    buf += _smooth_air_glide(n, sr, rail_env, 160.0, 700.0, rng, amp=0.34)
    for onset, hz, amp in [(0.42, 134.0, 0.22), (0.82, 148.0, 0.24), (1.16, 162.0, 0.24)]:
        _add_at(buf, _soft_latch(sr, hz, 0.10, rng, amp), onset, sr)

    # 1.38s 踏步盒翻盖柔顺合拢
    _add_at(buf, _soft_latch(sr, 126.0, 0.14, rng, 0.44), 1.38, sr)

    # 1.48~2.10s 车门平稳回关与橡胶门封轻压
    close_env = np.sin(np.clip((t - 1.46) / 0.64, 0.0, 1.0) * np.pi) ** 1.3
    buf += _smooth_air_glide(n, sr, close_env, 140.0, 620.0, rng, amp=0.40)

    # 2.08s 沉稳温润的门锁闭合声
    _add_at(buf, _soft_latch(sr, 112.0, 0.19, rng, 0.66), 2.07, sr)

    buf = _lowpass(buf, 2200.0, sr, order=2)
    buf = _hall_reverb(buf, sr, decay_s=0.42, wet=0.16, wrap=False, seed=515).mean(axis=1)[:n]
    buf = _fade_edges(buf, sr, 8.0, 75.0)
    return _save_wav("door_retract.wav", buf, sr, target_peak=0.72)


def _tower_bell(freq: float, dur_s: float, sr: int, amp: float = 1.0) -> np.ndarray:
    """合成带云端远距感的车站铜钟声。"""
    n = int(dur_s * sr)
    t = np.arange(n, dtype=np.float64) / sr
    attack = 1.0 - np.exp(-t * 95.0)
    # 经典欧洲铜钟泛音序列（Hum, Prime, Minor 3rd, Fifth, Nominal）
    partials = [
        (0.50, 0.48, 0.36),
        (1.00, 1.00, 0.58),
        (1.198, 0.46, 0.82),
        (1.502, 0.34, 1.05),
        (2.001, 0.28, 1.35),
        (2.51, 0.12, 2.20),
        (3.01, 0.08, 3.10),
    ]
    wave = np.zeros(n, dtype=np.float64)
    for ratio, gain, decay in partials:
        if freq * ratio < sr * 0.42:
            # 微微双频拍动，模拟厚重铸铜钟体的悠远嗡鸣
            s = 0.6 * np.sin(2.0 * np.pi * freq * ratio * t) + 0.4 * np.sin(2.0 * np.pi * freq * ratio * 1.0018 * t + 0.5)
            wave += gain * s * np.exp(-t * decay)
    wave = _lowpass(wave * attack, 2400.0, sr, order=2)
    return wave * amp


def generate_clock_chimes() -> list[Path]:
    """整点/半点远方钟塔鸣响（带空旷云海立体声混响）。"""
    sr = SR_MUSIC
    # 整点：远方双引音 (G4 -> E4) + 悠长主钟 (C4)
    dur_h = 5.4
    buf_h = np.zeros((int(dur_h * sr), 2), dtype=np.float64)
    for onset, freq, ndur, amp, pan in [
        (0.05, 392.00, 2.6, 0.42, -0.25),
        (0.88, 329.63, 2.8, 0.48, 0.18),
        (1.78, 261.63, 3.6, 0.95, 0.02),
    ]:
        bell = _tower_bell(freq, ndur, sr, amp)
        i0 = int(onset * sr)
        i1 = min(buf_h.shape[0], i0 + bell.shape[0])
        seg = bell[:i1 - i0]
        gl = math.cos((pan + 1.0) * math.pi * 0.25)
        gr = math.sin((pan + 1.0) * math.pi * 0.25)
        buf_h[i0:i1, 0] += seg * gl
        buf_h[i0:i1, 1] += seg * gr
    wet_h = _hall_reverb(buf_h, sr, decay_s=2.4, wet=0.52, wrap=False, seed=606)
    wet_h = _fade_edges(wet_h, sr, 6.0, 220.0)
    p_hour = _save_wav("clock_chime_hour.wav", wet_h, sr, target_peak=0.80)

    # 半点：清澈悠远单响 G4
    dur_m = 3.8
    bell_m = _tower_bell(392.00, dur_m, sr, 0.88)
    buf_m = np.stack([bell_m * 0.72, bell_m * 0.69], axis=1)
    wet_m = _hall_reverb(buf_m, sr, decay_s=2.2, wet=0.50, wrap=False, seed=607)
    wet_m = _fade_edges(wet_m, sr, 6.0, 220.0)
    p_half = _save_wav("clock_chime_half.wav", wet_m, sr, target_peak=0.78)
    return [p_hour, p_half]


def generate_cabin_ambience_loop() -> Path:
    """车厢室内温暖环境底噪（无缝立体声循环，8.0 秒）。"""
    sr = SR_SFX
    dur = 8.4
    n = int(dur * sr)
    t = np.arange(n, dtype=np.float64) / sr
    rng = np.random.default_rng(707)

    # 左右声道各自生成柔和温暖空气与木厢低频共鸣
    stereo = np.zeros((n, 2), dtype=np.float64)
    breath = 0.86 + 0.14 * np.sin(2.0 * np.pi * t / 4.0)
    for ch in range(2):
        pink = _pink_noise(n, rng)
        warm_air = _bandpass(pink, 45.0, 260.0, sr, order=2) * 0.90 * breath
        glass_wind = _bandpass(_pink_noise(n, rng), 180.0, 520.0, sr, order=2) * 0.22 * (
            0.78 + 0.22 * np.sin(2.0 * np.pi * t / 4.0 + ch * 1.1)
        )
        # 极轻柔暖灯镇流器丝微温感（低到恰到好处）
        lamp_warmth = (
            0.032 * np.sin(2.0 * np.pi * 100.0 * t + ch * 0.4)
            + 0.014 * np.sin(2.0 * np.pi * 200.0 * t)
        )
        stereo[:, ch] = warm_air + glass_wind + lamp_warmth

    looped = _make_seamless_loop(stereo, sr, xfade_s=0.40)
    return _save_wav("cabin_ambience_loop.wav", looped, sr, target_peak=0.72)


def generate_cabin_bgm_loop() -> Path:
    """车厢梦境钢琴与八音盒氛围音乐（24.0 秒无缝立体声循环）。"""
    sr = SR_MUSIC
    dur = 24.0
    n = int(dur * sr)
    buf = np.zeros((n, 2), dtype=np.float64)

    def _note_hz(midi: int) -> float:
        return 440.0 * (2.0 ** ((midi - 69) / 12.0))

    # E 大调温柔梦境四小节九和弦循环（每小节 6 秒）
    # Bar 1: Emaj9 (E3, B3, F#4, G#4)
    # Bar 2: C#m9  (C#3, G#3, D#4, E4)
    # Bar 3: Amaj9 (A2, E3, B3, C#4)
    # Bar 4: B6/9  (B2, F#3, C#4, D#4)
    chords = [
        (0.0,  [52, 59, 66, 68], [76, 75, 71, 68]),
        (6.0,  [49, 56, 63, 64], [75, 71, 68, 73]),
        (12.0, [45, 52, 59, 61], [73, 71, 68, 64]),
        (18.0, [47, 54, 61, 63], [71, 75, 73, 71]),
    ]

    def _add_wrapped(note: np.ndarray, onset_s: float, pan: float) -> None:
        i0 = int(onset_s * sr) % n
        gl = math.cos((pan + 1.0) * math.pi * 0.25)
        gr = math.sin((pan + 1.0) * math.pi * 0.25)
        length = note.shape[0]
        first = min(length, n - i0)
        buf[i0:i0 + first, 0] += note[:first] * gl
        buf[i0:i0 + first, 1] += note[:first] * gr
        if first < length:
            rem = length - first
            buf[:rem, 0] += note[first:] * gl
            buf[:rem, 1] += note[first:] * gr

    for bar_start, pad_midis, arp_midis in chords:
        # 底层暖毡钢琴轻缓分解和弦
        for idx, midi in enumerate(pad_midis):
            onset = bar_start + idx * 0.34
            pan = -0.32 + idx * 0.21
            note = _felt_piano_note(_note_hz(midi), 5.6, sr, amp=0.44 if idx == 0 else 0.30)
            _add_wrapped(note, onset, pan)

        # 上层稀疏八音盒/钢片琴微光旋律
        melody_offsets = [1.55, 2.85, 4.10, 5.05]
        for idx, (offset, midi) in enumerate(zip(melody_offsets, arp_midis)):
            pan = 0.28 if idx % 2 == 0 else -0.22
            note = _celesta_note(_note_hz(midi), 2.8, sr, amp=0.19 if idx != 2 else 0.15)
            _add_wrapped(note, bar_start + offset, pan)

    # 尾音折叠回开头，确保 24s 循环绝对无缝
    wet = _hall_reverb(buf, sr, decay_s=2.2, wet=0.45, wrap=True, seed=808)
    wet = _lowpass(wet, 5200.0, sr, order=2)
    return _save_wav("cabin_bgm_loop.wav", wet, sr, target_peak=0.78)


def generate_footsteps() -> list[Path]:
    """生成湿青石板、金属登车踏梯、车厢木地板三种材质各 3 个细微变体脚步声。"""
    sr = SR_SFX
    paths: list[Path] = []

    for v in range(3):
        rng = np.random.default_rng(900 + v * 17)
        pitch = 0.94 + 0.06 * v

        # 1. 湿青石板（清脆石面轻落 + 极细腻微湿水膜质感 + 淡淡站厅空气）
        n = int(0.32 * sr)
        t = np.arange(n, dtype=np.float64) / sr
        heel = np.sin(2.0 * np.pi * (142.0 * pitch) * t) * np.exp(-t * 58.0) * 0.55
        stone_tap = _bandpass(rng.standard_normal(n), 480.0 * pitch, 2100.0 * pitch, sr) * np.exp(-t * 62.0) * 0.52
        wet_shimmer = _bandpass(rng.standard_normal(n), 2400.0, 6200.0, sr) * (1.0 - np.exp(-t * 180.0)) * np.exp(-t * 36.0) * 0.24
        stone = heel + stone_tap + wet_shimmer
        # 淡淡站厅立体声反射折叠单声道
        stone_rev = _hall_reverb(stone, sr, decay_s=0.45, wet=0.22, wrap=False, seed=910 + v).mean(axis=1)[:n]
        paths.append(_save_wav(f"step_stone_{v}.wav", _fade_edges(stone_rev, sr, 2.0, 28.0), sr, target_peak=0.78))

        # 2. 金属登车踏梯（短促钢板敲击 + 清亮阻尼金属共鸣）
        n = int(0.30 * sr)
        t = np.arange(n, dtype=np.float64) / sr
        metal_ring = (
            0.46 * np.sin(2.0 * np.pi * (385.0 * pitch) * t) * np.exp(-t * 26.0)
            + 0.34 * np.sin(2.0 * np.pi * (742.0 * pitch) * t) * np.exp(-t * 34.0)
            + 0.20 * np.sin(2.0 * np.pi * (1310.0 * pitch) * t) * np.exp(-t * 48.0)
        )
        metal_hit = _bandpass(rng.standard_normal(n), 900.0, 3800.0, sr) * np.exp(-t * 78.0) * 0.48
        metal = metal_ring + metal_hit
        paths.append(_save_wav(f"step_metal_{v}.wav", _fade_edges(metal, sr, 2.0, 25.0), sr, target_peak=0.78))

        # 3. 车厢木地板（温润沉稳实木腔体共鸣 + 柔和鞋底轻触）
        n = int(0.28 * sr)
        t = np.arange(n, dtype=np.float64) / sr
        wood_body = (
            0.68 * np.sin(2.0 * np.pi * (112.0 * pitch) * t) * np.exp(-t * 38.0)
            + 0.38 * np.sin(2.0 * np.pi * (215.0 * pitch) * t) * np.exp(-t * 46.0)
            + 0.16 * np.sin(2.0 * np.pi * (360.0 * pitch) * t) * np.exp(-t * 62.0)
        )
        sole = _bandpass(rng.standard_normal(n), 240.0, 1150.0, sr) * np.exp(-t * 58.0) * 0.34
        wood = _lowpass(wood_body + sole, 1800.0, sr, order=2)
        paths.append(_save_wav(f"step_wood_{v}.wav", _fade_edges(wood, sr, 2.0, 24.0), sr, target_peak=0.78))

    return paths


def main() -> None:
    generated: list[Path] = []
    generated.append(generate_arrival_chime())
    generated.append(generate_rail_rumble_loop())
    generated.append(generate_air_brake())
    generated.append(generate_door_deploy())
    generated.append(generate_door_retract())
    generated.extend(generate_clock_chimes())
    generated.append(generate_cabin_ambience_loop())
    generated.append(generate_cabin_bgm_loop())

    total_kb = sum(p.stat().st_size for p in generated) / 1024.0
    print(f"Generated {len(generated)} audio files in {OUT_DIR} (raw WAV total: {total_kb:.1f} KB)")
    for p in generated:
        print(f"  - {p.name:26s} {p.stat().st_size / 1024.0:6.1f} KB")


if __name__ == "__main__":
    main()
