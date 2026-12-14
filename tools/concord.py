"""Render a plucked fifth. The two partials resolve as a group discharges."""
import math
from array import array
from pathlib import Path
import wave

rate = 44100
signal = array("h")
for i in range(int(1.58*rate)):
    value = 0.
    for start,hz,level in [(0,293.665,0.092),(.114,440.,0.075),(.305,587.33,0.066),(.31,146.833,0.08)]:
        time = i/rate-start
        if time<0:
            continue
        phase = math.tau*hz*time
        tone = math.sin(phase)+.18*math.sin(phase*2.008)+.13*math.sin(3.02*phase)*math.exp(-7*time)
        value += level*tone*(1-math.exp(-110*time))*math.exp(-4.1*time)
    signal.append(round(32767*value*min(1,(1.58-i/rate)*8)))
with wave.open(str(Path(__file__).resolve().parents[1]/"yggdrasil/assets/audio/concord.wav"),"wb") as out:
    out.setparams((1,2,rate,len(signal),"NONE","not compressed"))
    out.writeframes(signal.tobytes())
