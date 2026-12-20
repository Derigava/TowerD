"""Render the wooden UI, tuned bronze and two-note breach warning."""
from math import exp, pi, sin, tanh
from pathlib import Path
from random import Random
import struct
import wave

RATE = 44100
DEST = Path(__file__).resolve().parents[1] / "yggdrasil/assets/audio"
# onset, fundamental, decay, gain, bronze fraction
SCORES = {
    "ui_click": [(0, 740, .023, .6, .2), (.009, 1109, .02, .18, .6)],
    "tower_select": [(0, 494, .046, .7, .25), (.016, 988, .057, .22, .7)],
    "tower_build": [(0, 147, .065, .9, .05), (.033, 220, .08, .5, .15), (.077, 587, .11, .32, .7)],
    "tower_upgrade": [(0, 370, .13, .7, .55), (.061, 554, .15, .52, .7), (.135, 740, .21, .43, .85)],
    "tower_sell": [(0, 880, .065, .5, .7), (.054, 554, .089, .65, .45)],
    "danger": [(0, 220, .155, .85, .25), (.007, 221.8, .105, .45, .45),
               (.195, 164.81, .205, .95, .22), (.201, 329.63, .17, .48, .35)],
}

def render(name, notes):
    rng = Random(name)
    samples = [0.] * int(RATE * max(at + 5 * decay for at, _, decay, _, _ in notes))
    for at, pitch, decay, gain, metal in notes:
        offset = int(at * RATE)
        noise = 0.
        for i in range(len(samples) - offset):
            t = i / RATE
            noise = .78 * noise + .22 * rng.uniform(-1, 1)
            phase = 2*pi*pitch*t + .4*(1-exp(-160*t))
            body = sin(phase) + .39*sin(2*phase) + .19*sin(3*phase)
            ring = .4*sin(2.71*phase) + .21*sin(4.09*phase)
            attack = noise * exp(-115*t) * (1-metal)
            samples[offset+i] += gain * (1-exp(-850*t)) * (
                body*exp(-1.7*t/decay) + metal*ring*exp(-t/decay) + attack)
    peak = max(abs(x) for x in samples)
    with wave.open(str(DEST/(name+".wav")), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", ""))
        out.writeframes(b"".join(struct.pack("<h", int(24500*tanh(x/peak)*min(1,(len(samples)-i)/400)))
                                 for i,x in enumerate(samples)))

if __name__ == "__main__":
    for cue, score in SCORES.items():
        render(cue, score)
