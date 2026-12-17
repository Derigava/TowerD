"""Render original wood, glass and drum transients and a seamless forest bed."""
from pathlib import Path
import subprocess
import wave
import numpy as np

out = Path(__file__).resolve().parents[1] / "yggdrasil/assets/audio"
rate = 32000
rng = np.random.default_rng(847)
tau = np.pi * 2


def write(name, signal):
    signal *= .55 / max(.001, abs(signal).max())
    with wave.open(str(out / (name + ".wav")), "wb") as wav:
        wav.setparams((1, 2, rate, 0, "NONE", ""))
        wav.writeframes((signal * 32767).astype("<i2").tobytes())


for name, root, duration, grit in [
    ("rocket_explode", 54, 1.05, .92), ("enemy_death", 96, .38, .61),
    ("turret_shoot", 164, .19, .52), ("hit_generic", 234, .145, .7),
    ("ui_click", 587, .113, .12), ("ui_error", 146.83, .27, .085),
]:
    t = np.arange(round(rate * duration)) / rate
    noise = rng.standard_normal(len(t))
    width = max(2, round(2000 / root))
    air = np.convolve(noise, np.ones(width) / np.sqrt(width), "same")
    phase = tau * root * (t + grit * .021 * (1 - np.exp(-112*t)))
    body = np.sin(phase) + .32*np.sin(phase*2.03)*np.exp(-25*t)
    sound = body*np.exp(-8*t/duration) + grit*(air + noise*.45*np.exp(-60*t))*np.exp(-6*t/duration)
    write(name, sound*np.minimum(t*1600,1)*np.minimum((duration-t)*80,1))

for name, pitches in {"tower_upgrade":[62,69,76], "wave_clear":[69,76,78,81],
                      "victory":[50,57,62,66,69,76,81], "defeat":[57,53,50,45]}.items():
    step = .09 if name in ("tower_upgrade","wave_clear") else .29
    t = np.arange(round(rate*(len(pitches)+4)*step)) / rate
    sound = np.zeros_like(t)
    for i, pitch in enumerate(pitches):
        x = np.maximum(t-i*step,0)
        phase = tau*440*2**((pitch-69)/12)*x
        sound += (np.sin(phase)+.29*np.sin(phase*2.003)+.12*np.sin(phase*3.98))*np.minimum(x*180,1)*np.exp(-x*1.55/step)
    write(name,sound*np.minimum((t[-1]-t)*20,1))

# Wind and resonating trunk. Integer cycle counts keep the loop continuous.
t = np.arange(37*rate)/rate
bed = []
for channel in range(2):
    noise = rng.standard_normal(t.size)
    wind = np.fft.irfft(np.fft.rfft(noise)/(1+(np.fft.rfftfreq(t.size,1/rate)/670)**2))
    air = wind*(.48+.2*np.sin(tau*t*5/37+channel)+.13*np.cos(tau*t*9/37))
    bed.append(air+.035*np.sin(tau*t*2716/37+.37*np.sin(tau*t*3/37)))
subprocess.run(["ffmpeg","-loglevel","error","-y","-f","f32le","-ar",str(rate),"-ac","2","-i","-","-c:a","libvorbis",str(out/"canopy.ogg")],input=np.stack(bed,axis=1).astype("<f4").tobytes(),check=True)
