"""Render the three synchronized stems of Northern Lights with NumPy and ffmpeg."""
from pathlib import Path
import subprocess
import numpy as np

rate = 44100
beat = 0.75
length = 32 * 4 * beat
out = Path(__file__).resolve().parents[1] / 'yggdrasil/assets/audio'
chords = [(38,50,57,65,76), (34,53,57,62,69), (41,53,60,69,76), (36,55,62,64,72),
          (31,50,58,65,69), (34,53,62,65,72), (38,52,57,65,74), (33,52,57,64,71)]
motifs = [[81,77,76,74], [72,74,77,81], [79,76,74,72], [69,72,76,74],
          [70,74,81,79], [77,74,72,70], [69,74,76,77], [76,72,71,69]]
rng = np.random.default_rng(51)

def note(start, midi, amp, pan, voice):
    dur = {'bow':6, 'harp':3, 'bell':5, 'drum':1.4}[voice]
    t = np.arange(round(rate * dur)) / rate
    p = 2*np.pi*440*2**((midi-69)/12)*t
    if voice == 'bow':
        a = np.sin(p+0.14*np.sin(29*t)) + .52*np.sin(p*1.002) + .21*np.sin(2*p) + .09*np.sin(3*p)
        a *= np.sin(np.pi*t/dur)**2
    elif voice == 'drum':
        a = (np.sin(p+9*(1-np.exp(-34*t))) + .25*np.sin(p*1.51))*np.exp(-6*t)
        a += .12*rng.normal(size=len(t))*np.exp(-70*t)
    else:
        a = np.sin(p)+.37*np.sin(2.001*p)*np.exp(-3*t)+.18*np.sin(3.003*p)*np.exp(-5*t)
        if voice == 'bell':
            a += .16*np.sin(4.13*p)*np.exp(-1.8*t)
        a *= np.exp(-7*t/dur)
    a *= amp*np.minimum(1,t*160)*np.minimum(1,(dur-t)*30)
    start = round(start*rate*beat)%len(track)
    for ch, gain in enumerate([1-pan,pan]):
        n = min(len(track)-start,len(a))
        track[start:start+n,ch] += a[:n]*gain
        track[:len(a)-n,ch] += a[n:]*gain

for layer in ['aurora','march','warden']:
    track = np.zeros((int(length*rate),2))
    for bar in range(32):
        b = bar*4
        chord = chords[bar%8]
        if layer == 'aurora':
            for i,m in enumerate(chord[:4]):
                note(b-1.7+i*.08,m,.22 if i==0 else .105,.33+.12*i,'bow')
            for i,k in enumerate([1,2,3,4,3,2]):
                note(b+[0,.5,1,1.75,2.5,3.5][i],chord[k],.19 if i==0 else .105,.3+.4*(i%2),'harp')
            if bar%8 in (0,2,4,6) or bar//8==2:
                for i,m in enumerate(motifs[bar%8]):
                    note(b+[0,1.5,2,3][i],m,.115,.45+.14*np.sin(bar),'bell')
        elif layer == 'warden':
            note(b,chord[0],.34,.5,'bow')
            for j in [0,.375,2,2.375,3.5]:
                note(b+j,chord[0],.48 if j in (0,2) else .19,.5,'drum')
            note(b+1,chord[3],.13,.28 if bar%2 else .72,'bell')
        else:
            for j in [0,1.5,2,3.5]:
                note(b+j,38 if j==0 else 45,.54 if j==0 else .26,.5,'drum')
            for j,k in enumerate([0,2,1,3,0,2,3,1]):
                note(b+j*.5,chord[k],.24 if k==0 else .14,.62 if j%2 else .38,'harp')
    for delay,gain in [(.281,.18),(.562,.14),(.91,.08),(1.69,.07)]:
        track += gain*np.roll(track[:,::-1],round(delay*rate),axis=0)
    track *= .65/np.max(np.abs(track))
    subprocess.run(['ffmpeg','-loglevel','error','-y','-f','f32le','-ar',str(rate),'-ac','2','-i','-','-c:a','libvorbis','-q:a','4',str(out/(layer+'.ogg'))],input=track.astype('<f4').tobytes(),check=True)
