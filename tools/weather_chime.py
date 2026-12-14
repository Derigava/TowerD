"""Render the three notes that announce a change of weather."""
from math import sin, exp, tau
from pathlib import Path
import struct
import wave

RATE = 32000
NOTES = ((0, 293.66), (0.13, 440), (0.33, 349.23))


def bell(t, frequency):
    phase = tau * frequency * t
    return (sin(phase) + 0.21 * sin(2.01 * phase) + 0.13 * sin(3.9 * phase)) * min(1, t * 100) * exp(-4 * t)


def main():
    path = Path(__file__).resolve().parents[1] / 'yggdrasil/assets/audio/weather.wav'
    with wave.open(str(path), 'wb') as stream:
        stream.setparams((1, 2, RATE, 0, 'NONE', 'not compressed'))
        samples = bytearray()
        for frame in range(int(RATE * 1.4)):
            t = frame / RATE
            value = sum(bell(t - start, hz) for start, hz in NOTES if t >= start)
            samples.extend(struct.pack('<h', round(8500 * value * min(1, (1.4 - t) * 10))))
        stream.writeframes(samples)


if __name__ == '__main__':
    main()
