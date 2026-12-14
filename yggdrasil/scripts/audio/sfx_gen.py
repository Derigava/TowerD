"""Synthesise short 16-bit PCM 22050 Hz mono WAV files for every game sound.
Run: python scripts/audio/sfx_gen.py
Output: assets/audio/*.wav
Idempotent — deterministic, overwrites existing files.
"""
import math, struct, os, sys

SAMPLE_RATE = 22050
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(__file__))), "assets", "audio")

def write_wav(path: str, samples: list[float]) -> None:
    """Write a list of float samples (-1..1) as 16-bit PCM mono WAV."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    n = len(samples)
    raw = b""
    for v in samples:
        v = max(-1.0, min(1.0, v))
        raw += struct.pack("<h", int(v * 32767))
    data_size = len(raw)
    with open(path, "wb") as f:
        # RIFF header
        f.write(b"RIFF")
        f.write(struct.pack("<I", 36 + data_size))
        f.write(b"WAVE")
        # fmt chunk
        f.write(b"fmt ")
        f.write(struct.pack("<I", 16))         # chunk size
        f.write(struct.pack("<H", 1))          # PCM
        f.write(struct.pack("<H", 1))          # mono
        f.write(struct.pack("<I", SAMPLE_RATE))
        f.write(struct.pack("<I", SAMPLE_RATE * 2))  # byte rate
        f.write(struct.pack("<H", 2))          # block align
        f.write(struct.pack("<H", 16))         # bits per sample
        # data chunk
        f.write(b"data")
        f.write(struct.pack("<I", data_size))
        f.write(raw)
    print(f"  OK  {os.path.basename(path)}")


def dur_to_n(dur: float) -> int:
    return int(SAMPLE_RATE * dur)


def envelope_ad(attack: int, n: int, i: int) -> float:
    if n <= 0:
        return 0.0
    if i < attack:
        return i / max(attack, 1)
    t = (i - attack) / max(n - attack, 1)
    return 1.0 - t


def sin_t(t: float, freq: float) -> float:
    return math.sin(t * freq * 2.0 * math.pi)


def noise(seed: int) -> float:
    x = hash(seed) & 0x7FFFFFFF
    return (x / 0x7FFFFFFF) * 2.0 - 1.0


def gen_burst(freq: float, dur: float, amp: float = 0.7) -> list[float]:
    n = dur_to_n(dur)
    attack = max(1, n // 10)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = envelope_ad(attack, n, i)
        out.append(sin_t(t, freq) * env * amp)
    return out


def gen_descending(f1: float, f2: float, dur: float, amp: float = 0.7) -> list[float]:
    n = dur_to_n(dur)
    out = []
    for i in range(n):
        frac = i / n
        freq = f1 + (f2 - f1) * frac
        t = i / SAMPLE_RATE
        env = 1.0 - frac
        out.append(sin_t(t, freq) * env * amp)
    return out


def gen_ascending(f1: float, f2: float, dur: float, amp: float = 0.7) -> list[float]:
    n = dur_to_n(dur)
    out = []
    for i in range(n):
        frac = i / n
        freq = f1 + (f2 - f1) * frac
        env = 0.5 + 0.5 * math.sin(frac * math.pi)
        out.append(sin_t(i / SAMPLE_RATE, freq) * env * amp)
    return out


def gen_noise_burst(dur: float, amp: float = 0.6, seed_base: int = 0) -> list[float]:
    n = dur_to_n(dur)
    out = []
    for i in range(n):
        env = 1.0 - i / n
        out.append(noise(seed_base + i * 31) * env * amp)
    return out


def gen_tone_pair(f1: float, f2: float, d1: float, d2: float, amp: float = 0.6) -> list[float]:
    return gen_burst(f1, d1, amp) + gen_burst(f2, d2, amp)


def gen_modulated(freq: float, mod_freq: float, dur: float, amp: float = 0.6) -> list[float]:
    n = dur_to_n(dur)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = 1.0 - i / n
        mod = 1.0 + 0.5 * sin_t(t, mod_freq)
        out.append(sin_t(t, freq * mod) * env * amp)
    return out


def gen_tremolo(freq: float, trem_freq: float, dur: float, amp: float = 0.6) -> list[float]:
    n = dur_to_n(dur)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = 1.0 - i / n
        trem = 0.5 + 0.5 * sin_t(t, trem_freq)
        out.append(sin_t(t, freq) * env * trem * amp)
    return out


def gen_chord(freqs: list[float], dur: float, amp: float = 0.4) -> list[float]:
    n = dur_to_n(dur)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = 1.0 - i / n
        v = sum(sin_t(t, f) for f in freqs) * env * amp / len(freqs)
        out.append(v)
    return out


def gen_click(dur: float, freq: float, amp: float = 0.8) -> list[float]:
    n = dur_to_n(dur)
    out = []
    for i in range(n):
        env = 1.0 - (i / n) ** 0.3
        out.append(sin_t(i / SAMPLE_RATE, freq) * env * amp)
    return out


def gen_sweep_noise(dur: float, amp: float = 0.5) -> list[float]:
    n = dur_to_n(dur)
    out = []
    for i in range(n):
        frac = i / n
        env = math.sin(frac * math.pi)
        out.append(noise(i * 47) * env * amp)
    return out


def gen_pulse_train(freq: float, pulse_dur: float, gap_dur: float, count: int, amp: float = 0.6) -> list[float]:
    out = []
    gap_n = dur_to_n(gap_dur)
    for _ in range(count):
        out.extend(gen_burst(freq, pulse_dur, amp))
        out.extend([0.0] * gap_n)
    return out


def mix(a: list[float], b: list[float]) -> list[float]:
    n = max(len(a), len(b))
    if len(a) < n:
        a += [0.0] * (n - len(a))
    if len(b) < n:
        b += [0.0] * (n - len(b))
    return [max(-1.0, min(1.0, a[i] + b[i])) for i in range(n)]


def generate_all() -> None:
    print("Generating SFX wave files ...\n")

    sounds = {
        "turret_shoot":    gen_burst(900.0, 0.09, 0.65),
        "laser":           gen_ascending(500.0, 1500.0, 0.22, 0.55),
        "rocket_explode":  mix(gen_noise_burst(0.35, 0.65, 1), gen_burst(80.0, 0.30, 0.5)),
        "poison":          gen_modulated(400.0, 12.0, 0.28, 0.5),
        "electric_charge": gen_pulse_train(2200.0, 0.015, 0.015, 6, 0.55),
        "frost":           gen_burst(1800.0, 0.18, 0.45),
        "curse":           gen_tremolo(130.0, 8.0, 0.35, 0.6),
        "root_burst":      mix(gen_noise_burst(0.28, 0.55, 7), gen_burst(60.0, 0.25, 0.4)),
        "hit_generic":     gen_burst(300.0, 0.06, 0.75),
        "enemy_death":     gen_descending(600.0, 150.0, 0.45, 0.65),
        "tower_build":     mix(gen_burst(150.0, 0.12, 0.5), gen_click(0.04, 800.0, 0.5)),
        "tower_upgrade":   gen_ascending(400.0, 1200.0, 0.32, 0.55),
        "tower_sell":      gen_tone_pair(1200.0, 1600.0, 0.06, 0.08, 0.5),
        "tower_select":    gen_click(0.03, 1400.0, 0.7),
        "link_connect":    gen_tone_pair(600.0, 900.0, 0.07, 0.09, 0.5),
        "recipe_activate": gen_chord([523.0, 659.0, 784.0], 0.45, 0.4),
        "portal_teleport": gen_sweep_noise(0.38, 0.5),
        "wave_start":      gen_burst(440.0, 0.55, 0.55),
        "wave_clear":      gen_chord([523.0, 659.0, 784.0, 1047.0], 0.5, 0.35),
        "victory":         gen_chord([523.0, 659.0, 784.0, 1047.0, 1319.0], 0.7, 0.3),
        "defeat":          gen_descending(400.0, 100.0, 0.6, 0.55),
        "ui_click":        gen_click(0.025, 1800.0, 0.7),
        "ui_hover":        gen_click(0.015, 2400.0, 0.4),
        "ui_error":        mix(gen_burst(200.0, 0.08, 0.5), gen_burst(300.0, 0.08, 0.35)),
        "danger":          gen_pulse_train(880.0, 0.08, 0.08, 4, 0.6),
    }

    for name, samples in sounds.items():
        path = os.path.join(OUT_DIR, name + ".wav")
        write_wav(path, samples)

    print(f"\n=== {len(sounds)} files written to {OUT_DIR} ===")


if __name__ == "__main__":
    generate_all()