"""Render eight periodic ambience layers. Requires NumPy and FFmpeg."""
from pathlib import Path
import subprocess
import numpy as np

OUT = Path(__file__).resolve().parents[1] / "yggdrasil/assets/audio/epochs"
RATE = 24000
# Resonator, band width, impulses, decay, pitch glide, overtone ratio.
VOICES = {
    "fire": (172, 145, 170, .055, -70, 3.2),
    "roots": (98, 24, 38, .44, -32, 1.48),
    "frost": (1175, 9, 14, 1.2, 2, 2.76),
    "charge": (73, 60, 52, .19, 185, 5.1),
    "gold": (880, 14, 31, .28, -6, 2.05),
    "venom": (294, 75, 65, .13, 245, 1.16),
    "loop": (220, 5, 10, 1.6, -14, 1.5),
    "beam": (587, 7, 18, 1.1, 9, 3),
}


def render(key, index):
    rng = np.random.default_rng(7831 + index)
    root, width, count, decay, glide, ratio = VOICES[key]
    length = RATE * (23 + 2 * index)
    freqs = np.fft.rfftfreq(length, 1 / RATE)
    spectrum = np.fft.rfft(rng.standard_normal(length))
    spectrum *= np.exp(-.5 * ((freqs - root) / width) ** 2)
    spectrum[freqs < 48] = 0
    air = np.fft.irfft(spectrum)
    track = .075 * air / air.std()
    t = np.arange(int(RATE * decay * 7)) / RATE
    envelope = np.exp(-t / decay) * (1 - np.exp(-t * 70 / decay))
    for _ in range(count):
        pitch = root * rng.choice([.75, 1, 1, 1.5])
        phase = 2 * np.pi * (pitch*t + glide * decay * (1 - np.exp(-t / decay)))
        note = np.sin(phase) + .35 * np.sin(phase * ratio)
        if key in ("fire", "charge", "roots"):
            note += rng.standard_normal(len(t)) * .52
        note *= envelope * rng.uniform(.18, .8)
        pos = rng.integers(length)
        for echo in range(4 if key == "loop" else 1):
            offset = (pos + int(RATE * .72 * echo)) % length
            span = min(length - offset, len(note))
            track[offset:offset+span] += note[:span]
            track[:len(note)-span] += note[span:]
            note *= .54
    track *= min(.11 / track.std(), .78 / np.max(np.abs(track)))
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar",
                    str(RATE), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a",
                    "4", str(OUT / (key + ".ogg"))], input=track.astype("<f4").tobytes(), check=True)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for i, name in enumerate(VOICES):
        render(name, i)
