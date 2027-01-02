"""Procedural Begena audio synthesizer for training data.

Follows the recipe of Murgul & Heizmann (arXiv 2508.07987): symbolic
composition -> humanised performance -> extended Karplus-Strong rendering ->
audio augmentation, specialised for the begena:

* ten gut strings tuned low (~50-150 Hz fundamentals, Weisser & Demoulin),
  five of them played, tuned to the pentatonic kignit;
* a wide bridge with leather (gizit) between string and bridge: the string
  repeatedly grazes the bridge edge, a jawari-like contact that produces a
  quasi-harmonic, rough buzz rather than noise. Modelled here with a
  displacement-dependent delay length plus one-sided contact clipping,
  as in nonlinear sitar string models;
* finger plucking, damping by the fingers, a large wooden sound box;
* unlabelled distractors: a synthetic singing voice (mezmur are sung with the
  begena), sympathetic ringing of the partner strings, room, noise, codecs.

All randomness comes from a ``numpy.random.Generator`` so renders are
reproducible from a seed.
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field

import numpy as np
from numba import njit

SR = 22050


@dataclass(frozen=True)
class Profile:
    """Ranges the performance and recording chain are drawn from."""

    tonic: tuple = (31.0, 50.0)  # midi of string 2
    beat: tuple = (0.2, 0.55)  # s per pluck
    buzz_p: tuple = (0.1, 0.25, 0.4, 0.25)  # P(buzz level 0, 0.5, 1, 1.5)
    voice_p: float = 0.6
    voice_db: tuple = (-12.0, 6.0)  # sung level relative to the begena
    legato_p: float = 0.0  # P(the voice sings long phrases over several plucks)
    choir_p: float = 0.0  # P(several singers)
    lowcut_p: float = 0.5  # microphones and speakers that lose the lowest tones
    lowcut_hz: tuple = (40.0, 180.0)
    lowcut_stages: tuple = (1, 1)  # 6 dB/octave each
    highcut_p: float = 0.5
    highcut_hz: tuple = (1500.0, 9000.0)
    noise_p: float = 0.6
    snr_db: tuple = (15.0, 50.0)


PROFILES = {
    "v2": Profile(),
    # Measured on real recordings of train-split hymns only (see RESULTS.md, v3).
    "v3": Profile(
        tonic=(35.0, 51.0),
        beat=(0.28, 0.75),
        buzz_p=(0.05, 0.15, 0.4, 0.4),
        voice_p=0.8,
        voice_db=(-10.0, 11.0),
        legato_p=0.7,
        choir_p=0.25,
        lowcut_p=0.95,
        lowcut_hz=(90.0, 300.0),
        lowcut_stages=(1, 4),
        highcut_p=0.35,
        highcut_hz=(3000.0, 10000.0),
        noise_p=0.8,
        snr_db=(10.0, 45.0),
    ),
}


# --------------------------------------------------------------------------
# String model
# --------------------------------------------------------------------------
@njit(cache=True)
def _render_string(
    n_samples,
    f0,
    exc_times,
    exc_amps,
    exc_bright,
    exc_pos,
    stop_times,
    t60,
    loop_bright,
    buzz_thresh,
    buzz_depth,
    buzz_clip,
    seed,
):
    """Render one string with repeated plucks (re-excitation) and stops.

    Extended Karplus-Strong: fractional delay line (linear interpolation),
    one-pole loop lowpass, per-period loss from T60, pluck-position comb on the
    excitation, and a jawari-like bridge: when displacement exceeds
    ``buzz_thresh`` the effective delay shortens by ``buzz_depth`` samples per
    unit excess (contact shortens the vibrating length) and the excess is
    clipped by ``buzz_clip`` (one-sided contact with the leather/bridge).
    """
    np.random.seed(seed)
    out = np.zeros(n_samples)
    period = SR / f0
    buf_len = int(period) + 64
    buf = np.zeros(buf_len)
    w = 0
    # per-sample loop gain so that amplitude falls 60 dB in t60 seconds
    g_base = 10.0 ** (-3.0 / (t60 * f0))
    g_stop = 10.0 ** (-3.0 / (0.06 * f0))
    lp = 0.0
    a_lp = loop_bright  # 0..1, higher = brighter
    ei = 0
    si = 0
    damping = False
    n_exc = exc_times.shape[0]
    n_stop = stop_times.shape[0]
    for n in range(n_samples):
        # excitation: inject a shaped burst into the delay line
        while ei < n_exc and exc_times[ei] <= n:
            L = int(period)
            amp = exc_amps[ei]
            br = exc_bright[ei]
            pos = exc_pos[ei]
            # finger pluck: triangle displacement + filtered noise
            burst = np.zeros(L)
            peak = max(1, int(pos * L))
            for k in range(L):
                if k < peak:
                    tri = k / peak
                else:
                    tri = (L - k) / max(1, L - peak)
                burst[k] = tri + 0.35 * (np.random.random() * 2.0 - 1.0)
            # brightness: one-pole smoothing (soft fingertip = darker)
            s = 0.0
            for k in range(L):
                s = s + br * (burst[k] - s)
                burst[k] = s
            # pluck-position comb
            d = max(1, int(pos * L))
            for k in range(L - 1, d - 1, -1):
                burst[k] = burst[k] - burst[k - d]
            m = 0.0
            for k in range(L):
                m += burst[k]
            m /= L
            for k in range(L):
                idx = (w - L + k) % buf_len
                buf[idx] += amp * (burst[k] - m)
            damping = False
            ei += 1
        while si < n_stop and stop_times[si] <= n:
            damping = True
            si += 1
            # a new pluck cancels damping; stop times are pre-filtered
        g = g_stop if damping else g_base
        # displacement-dependent delay (jawari contact shortens the string)
        prev = buf[(w - 1) % buf_len]
        excess = abs(prev) - buzz_thresh
        dl = period
        if excess > 0.0:
            dl = period - buzz_depth * excess
            if dl < 2.0:
                dl = 2.0
        rp = w - dl
        i0 = int(math.floor(rp))
        frac = rp - i0
        y = (1.0 - frac) * buf[i0 % buf_len] + frac * buf[(i0 + 1) % buf_len]
        # one-sided contact: the string cannot pass through the bridge edge
        if y < -buzz_thresh:
            y = -buzz_thresh + (y + buzz_thresh) * buzz_clip
        lp = lp + a_lp * (y - lp)
        v = g * lp
        buf[w] = v
        out[n] = v
        w = (w + 1) % buf_len
    return out


@dataclass
class StringVoice:
    midi: float  # exact (detuned) pitch
    t60: float
    loop_bright: float
    buzz_thresh: float
    buzz_depth: float
    buzz_clip: float
    plucks: list = field(default_factory=list)  # (time_s, amp, bright, pos)
    stops: list = field(default_factory=list)  # time_s
    sympathetic: bool = False


def render_voices(voices: list[StringVoice], duration: float, rng: np.random.Generator) -> np.ndarray:
    n = int(duration * SR)
    mix = np.zeros(n)
    for v in voices:
        if not v.plucks:
            continue
        pl = sorted(v.plucks)
        times = np.array([int(p[0] * SR) for p in pl], dtype=np.int64)
        # drop stops that happen after a later pluck without a new stop
        stops = np.array(sorted(int(s * SR) for s in v.stops), dtype=np.int64)
        f0 = 440.0 * 2.0 ** ((v.midi - 69.0) / 12.0)
        y = _render_string(
            n,
            f0,
            times,
            np.array([p[1] for p in pl]),
            np.array([p[2] for p in pl]),
            np.array([p[3] for p in pl]),
            stops,
            v.t60,
            v.loop_bright,
            v.buzz_thresh,
            v.buzz_depth,
            v.buzz_clip,
            int(rng.integers(0, 2**31 - 1)),
        )
        mix += y
    return mix


# --------------------------------------------------------------------------
# Singing-voice distractor (unlabelled)
# --------------------------------------------------------------------------
_VOWELS = {  # F1, F2, F3 (Hz), rough averages
    "a": (730, 1090, 2440),
    "e": (530, 1840, 2480),
    "i": (300, 2200, 3000),
    "o": (570, 840, 2410),
    "u": (320, 870, 2250),
    "ə": (500, 1500, 2500),
}


@njit(cache=True)
def _glottal(f0_track, tilt):
    n = f0_track.shape[0]
    out = np.zeros(n)
    ph = 0.0
    s = 0.0
    for i in range(n):
        ph += f0_track[i] / SR
        if ph >= 1.0:
            ph -= 1.0
        x = 2.0 * ph - 1.0  # sawtooth
        s = s + tilt * (x - s)  # spectral tilt
        out[i] = s
    return out


@njit(cache=True)
def _biquad(x, b0, b1, b2, a1, a2):
    y = np.zeros_like(x)
    z1 = 0.0
    z2 = 0.0
    for i in range(x.shape[0]):
        o = b0 * x[i] + z1
        z1 = b1 * x[i] - a1 * o + z2
        z2 = b2 * x[i] - a2 * o
        y[i] = o
    return y


def _bandpass(x, fc, q):
    w0 = 2 * math.pi * fc / SR
    alpha = math.sin(w0) / (2 * q)
    a0 = 1 + alpha
    return _biquad(x, alpha / a0, 0.0, -alpha / a0, -2 * math.cos(w0) / a0, (1 - alpha) / a0)


def render_voice(
    duration: float,
    notes: list[tuple[float, float, float]],
    rng: np.random.Generator,
) -> np.ndarray:
    """Sing a melody (list of (start, end, midi)) with vibrato and vowels."""
    n = int(duration * SR)
    f0 = np.zeros(n)
    env = np.zeros(n)
    vowel_track = []
    for st, en, midi in notes:
        a, b = int(st * SR), min(n, int(en * SR))
        if b <= a:
            continue
        hz = 440.0 * 2 ** ((midi - 69) / 12)
        f0[a:b] = hz
        L = b - a
        att = min(L, int(0.04 * SR))
        rel = min(L - att, int(0.08 * SR))
        e = np.ones(L)
        e[:att] = np.linspace(0, 1, att)
        if rel > 0:
            e[L - rel :] = np.linspace(1, 0, rel)
        env[a:b] = np.maximum(env[a:b], e)
        vowel_track.append((a, b, rng.choice(list(_VOWELS))))
    # portamento + vibrato
    last = np.maximum.accumulate(np.where(f0 > 0, np.arange(n), -1))  # hold the last sung pitch
    filled = np.where(last >= 0, f0[last], 150.0)
    k = int(0.03 * SR)
    filled = np.convolve(filled, np.ones(k) / k, mode="same")
    t = np.arange(n) / SR
    vib_rate = rng.uniform(4.5, 6.5)
    vib_depth = rng.uniform(0.0, 0.5)  # semitones
    filled *= 2 ** (vib_depth * np.sin(2 * math.pi * vib_rate * t) / 12)
    src = _glottal(filled, rng.uniform(0.2, 0.6))
    src += rng.uniform(0.0, 0.05) * rng.standard_normal(n)  # breath
    out = np.zeros(n)
    for a, b, v in vowel_track:
        seg = src[a:b]
        y = np.zeros(b - a)
        for fc, gain in zip(_VOWELS[v], (1.0, 0.6, 0.3)):
            y += gain * _bandpass(seg, fc * rng.uniform(0.9, 1.1), rng.uniform(5, 12))
        out[a:b] += y
    out *= env
    return out


def _legato_melody(labelled, octave, duration, rng):
    """Sung phrases of 3-8 s with pauses; each note is held over 1-4 plucks."""
    sung, i = [], 0
    phrase_end = rng.uniform(3, 8)
    while i < len(labelled):
        k = int(rng.integers(1, 5))
        on, m = labelled[i][0], labelled[i][2]
        end = labelled[i + k][0] if i + k < len(labelled) else min(duration, on + 1.5)
        if on > phrase_end:  # breath: the begena plays alone
            rest = on + rng.uniform(1.0, 6.0)
            while i < len(labelled) and labelled[i][0] < rest:
                i += 1
            phrase_end = rest + rng.uniform(3, 8)
            continue
        sung.append((max(0.0, on + rng.uniform(-0.05, 0.1)), end, round(m) + octave + rng.choice([0, 0, 0, 2, -1, 5])))
        i += k
    return sung


# --------------------------------------------------------------------------
# Performance rendering
# --------------------------------------------------------------------------
@dataclass
class Rendered:
    audio: np.ndarray  # float32 mono at SR
    notes: list  # (onset_s, offset_s, midi_exact)
    meta: dict


def _string_pitches(intervals, tonic_midi, layout, rng):
    """Exact midi per book string number 1..5 for a given layout."""
    from notation import DEGREE_TO_STRING

    out = {}
    for deg, iv in enumerate(intervals):
        semis = iv
        if layout == "wrapped" and deg >= 3:
            semis -= 12
        out[DEGREE_TO_STRING[deg]] = tonic_midi + semis + rng.uniform(-0.12, 0.12)
    return out


def perform(
    lines: list,
    kignit: str,
    rng: np.random.Generator,
    max_duration: float = 30.0,
    profile: Profile = PROFILES["v2"],
) -> Rendered:
    """Render notation lines (lists of notation.Event) to begena audio + notes."""
    from notation import KIGNIT_INTERVALS

    intervals = KIGNIT_INTERVALS[kignit]
    tonic = rng.uniform(*profile.tonic)
    layout = "wrapped" if rng.random() < 0.35 else "ascending"
    pitches = _string_pitches(intervals, tonic, layout, rng)

    beat = rng.uniform(*profile.beat)
    swing = rng.uniform(0.0, 0.12)
    base_amp = rng.uniform(0.4, 1.0)
    buzz_level = rng.choice([0.0, 0.5, 1.0, 1.5], p=list(profile.buzz_p))

    voices = {}
    for s, m in pitches.items():
        voices[s] = StringVoice(
            midi=m,
            t60=rng.uniform(1.2, 5.0) * (1.0 if m < 48 else 0.7),
            loop_bright=rng.uniform(0.35, 0.85),
            buzz_thresh=rng.uniform(0.05, 0.35),
            buzz_depth=buzz_level * rng.uniform(0.5, 4.0),
            buzz_clip=rng.uniform(0.0, 0.6),
        )
    # sympathetic partner strings (begena strings are tuned in pairs)
    symp = {}
    for s, m in pitches.items():
        if rng.random() < 0.5:
            sv = StringVoice(
                midi=m + rng.choice([-12.0, 12.0]) + rng.uniform(-0.1, 0.1),
                t60=rng.uniform(0.8, 3.0),
                loop_bright=rng.uniform(0.3, 0.7),
                buzz_thresh=rng.uniform(0.02, 0.2),
                buzz_depth=buzz_level * rng.uniform(0.2, 2.0),
                buzz_clip=rng.uniform(0.0, 0.5),
                sympathetic=True,
            )
            symp[s] = sv

    t = rng.uniform(0.1, 1.0)
    notes = []  # (onset, string, amp)
    for line in lines:
        chunk_start = True
        for ev in line:
            if t > max_duration - 1.5:
                break
            if ev.kind == "pluck":
                amp = base_amp * rng.uniform(0.55, 1.0) * (1.15 if chunk_start else 1.0)
                jitter = rng.normal(0, 0.012)
                held = getattr(ev, "held", False)
                notes.append((max(0.02, t + jitter), ev.string, amp, held))
                # dirib: occasional simultaneous second string
                if rng.random() < 0.04:
                    other = int(rng.choice([s for s in pitches if s != ev.string]))
                    notes.append((max(0.02, t + jitter + rng.uniform(0, 0.025)), other, amp * rng.uniform(0.5, 0.9), False))
                chunk_start = False
                t += beat * rng.uniform(0.85, 1.15) * (1 + swing * (len(notes) % 2))
                if held:  # underlined in the book: sustain before moving on
                    t += beat * rng.uniform(1.0, 2.5)
            elif ev.kind == "hold":
                t += beat * rng.uniform(0.6, 1.4)
            elif ev.kind == "chunk":
                t += beat * rng.uniform(0.0, 0.6)
                chunk_start = True
            elif ev.kind == "line":
                t += beat * rng.uniform(0.6, 2.5)
    duration = min(max_duration, t + rng.uniform(0.8, 2.0))

    # assign plucks / stops to strings; derive labelled note offsets
    notes.sort()
    by_string = {}
    for on, s, amp, held in notes:
        by_string.setdefault(s, []).append((on, amp, held))
    labelled = []
    for s, evs in by_string.items():
        v = voices[s]
        for i, (on, amp, held) in enumerate(evs):
            v.plucks.append((on, amp, rng.uniform(0.25, 0.8), rng.uniform(0.08, 0.3)))
            nxt = evs[i + 1][0] if i + 1 < len(evs) else duration
            natural = on + v.t60 * 0.5  # ~ -30 dB
            end = min(nxt, natural, duration)
            if not held and rng.random() < 0.35:  # finger damping before the next pluck (held notes ring)
                stop = on + rng.uniform(0.12, max(0.13, (end - on)))
                if stop < end:
                    v.stops.append(stop)
                    end = stop
            labelled.append((on, max(on + 0.06, end - 0.005), v.midi, s))
            if s in symp:
                symp[s].plucks.append((on + 0.003, amp * rng.uniform(0.03, 0.12), 0.3, 0.2))

    audio = render_voices(list(voices.values()) + list(symp.values()), duration, rng)

    # singing voice distractor, roughly following the plucked melody
    if rng.random() < profile.voice_p and labelled:
        octave = rng.choice([12.0, 24.0], p=[0.6, 0.4])
        if profile.legato_p and rng.random() < profile.legato_p:
            sung = _legato_melody(sorted(labelled), octave, duration, rng)
        else:
            sung = []
            for on, off, m, _ in sorted(labelled):
                if rng.random() < 0.7:
                    sung.append((on + rng.uniform(-0.05, 0.1), on + rng.uniform(0.2, 0.9), round(m) + octave + rng.choice([0, 0, 0, 2, -1, 5])))
        v = render_voice(duration, sung, rng)
        if profile.choir_p and rng.random() < profile.choir_p:
            for _ in range(int(rng.integers(1, 4))):  # other singers: slightly late and out of tune
                late, off_pitch = rng.uniform(-0.03, 0.08), rng.normal(0, 0.15) + rng.choice([0.0, 0.0, 12.0, -12.0])
                v += rng.uniform(0.4, 1.0) * render_voice(duration, [(max(0.0, a + late), b + late, m + off_pitch) for a, b, m in sung], rng)
        if np.abs(v).max() > 0:
            ratio_db = rng.uniform(*profile.voice_db)  # voice level relative to begena
            a_rms = np.sqrt(np.mean(audio**2)) + 1e-9
            v_rms = np.sqrt(np.mean(v**2)) + 1e-9
            audio = audio + v * (a_rms / v_rms) * 10 ** (ratio_db / 20)

    peak = np.abs(audio).max() + 1e-9
    audio = (audio / peak * rng.uniform(0.3, 0.95)).astype(np.float32)
    return Rendered(
        audio=audio,
        notes=[(on, off, m) for on, off, m, _ in sorted(labelled)],
        meta={
            "kignit": kignit,
            "tonic_midi": float(tonic),
            "layout": layout,
            "string_midi": {int(k): float(v) for k, v in pitches.items()},
            "strings_seq": [s for _, _, _, s in sorted(labelled)],
            "beat": float(beat),
            "buzz_level": float(buzz_level),
        },
    )


# --------------------------------------------------------------------------
# Audio augmentation (room, body, channel)
# --------------------------------------------------------------------------
def augment(audio: np.ndarray, rng: np.random.Generator, profile: Profile = PROFILES["v2"]) -> np.ndarray:
    import pedalboard as pb

    fx = []
    # sound-box resonances (always)
    for _ in range(rng.integers(2, 6)):
        fx.append(pb.PeakFilter(cutoff_frequency_hz=float(rng.uniform(70, 700)), gain_db=float(rng.uniform(-4, 9)), q=float(rng.uniform(0.7, 4))))
    if rng.random() < 0.5:
        fx.append(pb.Distortion(drive_db=float(rng.uniform(1, 8))))
    if rng.random() < profile.lowcut_p:  # phone / laptop mics cut the low fundamentals
        cut = float(rng.uniform(*profile.lowcut_hz))
        lo, hi = profile.lowcut_stages
        for _ in range(lo if lo == hi else int(rng.integers(lo, hi + 1))):
            fx.append(pb.HighpassFilter(cutoff_frequency_hz=cut))
    if rng.random() < profile.highcut_p:
        fx.append(pb.LowpassFilter(cutoff_frequency_hz=float(rng.uniform(*profile.highcut_hz))))
    if rng.random() < 0.6:
        fx.append(pb.Reverb(room_size=float(rng.uniform(0.1, 0.85)), wet_level=float(rng.uniform(0.05, 0.4)), dry_level=float(rng.uniform(0.6, 1.0)), damping=float(rng.uniform(0.2, 0.8))))
    board = pb.Pedalboard(fx)
    y = board(audio.astype(np.float32), SR)
    n = len(y)
    if rng.random() < profile.noise_p:  # white/pink noise
        noise = rng.standard_normal(n)
        if rng.random() < 0.5:
            noise = np.cumsum(noise)
            noise -= np.convolve(noise, np.ones(2048) / 2048, mode="same")
        snr = rng.uniform(*profile.snr_db)
        noise *= np.sqrt(np.mean(y**2) + 1e-12) / (np.sqrt(np.mean(noise**2)) + 1e-12) * 10 ** (-snr / 20)
        y = y + noise
    if rng.random() < 0.15:  # mains hum
        f = rng.choice([50.0, 60.0])
        t = np.arange(n) / SR
        y = y + rng.uniform(0.002, 0.02) * (np.sin(2 * np.pi * f * t) + 0.3 * np.sin(4 * np.pi * f * t))
    y = y.astype(np.float32)
    if rng.random() < 0.4:  # lossy codec
        try:
            y = pb.Pedalboard([pb.MP3Compressor(vbr_quality=float(rng.uniform(2, 9)))])(y, SR)
        except Exception:
            pass
    peak = np.abs(y).max() + 1e-9
    if peak > 1:
        y = y / peak
    return y.astype(np.float32)[:n]
