"""Render Yggdrasil's combat sound set and a short listening reference.

Run python3 tools/voices.py with NumPy. No recordings or network required.
Each ensemble is rendered as one mono cue so five participants still use
one Godot player. D/A/F modal centres follow the existing Northern Lights score.
"""
from pathlib import Path
import io
import re
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / 'yggdrasil'
OUT = GAME / 'assets/audio/voices'
RATE = 32000
TAU = 2 * np.pi
SCORE = (GAME / 'scripts/m2/combos.gd').read_text()
TYPES = dict(re.findall(r'"([A-Za-z])"\s*:\s*"([a-z]+)"', SCORE.split('const LEADS')[0]))
GROUPS = dict(re.findall(r'^\s*"([a-zA-Z]+)"\s*:\s*\[".+?",[^,]+,"(.+?)",', SCORE, re.M))
IMPACT = {'T':.233, 'R':.230, 'G':.027, 'B':.019, 'C':.146, 'I':.112,
          'D':.08, 'S':.18, 'F':.133, 'P':.112, 'Y':.015, 'p':.24}
# Per-voice focal pitches. Alchemists use glass, Nature uses wood and air.
PITCHES = dict(zip('BRGTCxFIYaphDSmPte',
                   [220,147,587,110,165,294,110,880,294,220,330,440,147,294,440,247,659,494]))


def choir_key(code):
    # A support is spelled _x. This distinguishes Cp and CP even on Windows.
    return 'choir_' + ''.join('_'+x if x.islower() else x.lower() for x in code)


class Sound:
    def __init__(self, length, name):
        self.data = np.zeros(int(RATE*length))
        self.rng = np.random.default_rng(list(name.encode('ascii')))

    def mix(self, when, x, gain=1.):
        start = round(when*RATE)
        a, b = max(0, start), min(len(self.data), start+len(x))
        if a < b:
            self.data[a:b] += gain*x[a-start:b-start]

    def ring(self, at, freq, life, gain, bend=0, attack=.001, vibrato=0):
        # bend is an exponentially relaxing initial pitch offset in Hz.
        t = np.arange(int(life*4.3*RATE))/RATE
        speed = 3/life
        phase = TAU*(freq*t+bend*(1-np.exp(-speed*t))/speed)
        phase += vibrato*np.sin(TAU*6.8*t)
        x = np.sin(phase)*np.exp(-t/life)*(1-np.exp(-t/attack))
        self.mix(at, x, gain)

    def noise(self, at, length, centre, spread, gain, crest=.08):
        # Gaussian band of coloured noise. The asymmetric envelope works
        # for both an intake of breath and the release of a struck note.
        n = max(16, int(length*RATE))
        f = np.fft.rfftfreq(n, 1/RATE)
        env = np.exp(-0.5*((f-centre)/spread)**2)*np.minimum(1,f/135)
        x = np.fft.irfft(env*np.exp(1j*TAU*self.rng.random(len(f))), n)
        t = np.arange(n)/n
        shape = np.minimum(t/crest,(1-t)/(1-crest))
        self.mix(at, x*shape**2, gain/max(.000001,np.std(x)))

    def chime(self, t, f, gain, sustain=.23, material='wood'):
        modes = {'wood':(1,2.74,4.48,6.1), 'metal':(1,1.487,3.117,4.36),
                 'ice':(1,2.014,2.75,4.2), 'glass':(1,2.41,3.51,5.63),
                 'string':(1,2.002,3.006,4.011)}
        for i, ratio in enumerate(modes[material]):
            if f*ratio < 10000:
                self.ring(t,f*ratio,sustain/(1+.65*i),gain/(1+.9*i),.014*f)

    def drops(self, at, length, count, pitch, gain):
        for _ in range(count):
            f = pitch*self.rng.uniform(.56,1.9)
            t = at+self.rng.uniform(0,length)
            self.ring(t, f, self.rng.uniform(.011,.039), gain*self.rng.uniform(.36,.92), -.63*f)
            self.noise(t,.028,1560,680,.13*gain)

    def whisper(self, t, g):
        # Unvoiced consonants move into a breathy 'ah' and back into 'sh'.
        for at, bands in [(0,(4250,6300)),(.087,(580,1360,2620)),(.21,(3000,5590))]:
            for f in bands:
                self.noise(t+at,.215,f,f*.13,g*(.62 if f<3000 else .23),.3)

    def splinters(self, t, duration, n, level, pitch):
        for _ in range(n):
            at = t+self.rng.uniform(0,duration)
            f = pitch*self.rng.uniform(.6,2.3)
            self.noise(at,.023,f*2,670,level*.24)
            self.ring(at,f,.018,level*self.rng.uniform(.35,1.0),.45*f)

    def drum(self, t, pitch, g, life=.109):
        self.ring(t,pitch,life,g,pitch*1.7)
        self.ring(t,pitch*1.54,.062,g*.33,pitch*.76)
        self.noise(t,.11,560,420,.27*g)

    def colour(self, char, t, g, ratio=1):
        f = PITCHES[char]*ratio
        if char=='B':  # spring, breech and return
            self.noise(t,.055,2350,1600,.44*g)
            self.drum(t,155,g,.046)
            self.chime(t,691*ratio,.4*g,.039,'metal')
            self.chime(t+.064,435*ratio,.45*g,.032,'metal')
            self.noise(t+.062,.044,3970,1900,.16*g)
        elif char=='R':
            self.drum(t,76,1.28*g,.178)
            self.noise(t,.44,263,171,.44*g)
            self.noise(t,.24,1690,1080,.18*g)
            self.splinters(t+.041,.193,9,.17*g,680)
        elif char=='G':  # two resonances beating beneath an overtone
            for r in [1,1.009,1.5]:
                self.ring(t,f*r,.235,.33*g,-.55*f,.016,.115)
            self.ring(t,146.83,.224,.44*g,40,.018)
            self.noise(t,.38,2150,244,.084*g)
        elif char=='T':
            self.drum(t,91,1.16*g,.071)
            self.noise(t,.12,480,223,.49*g)
            self.noise(t,.068,2520,1650,.31*g)
            self.drops(t+.005,.103,18,455,.34*g)
        elif char=='C':
            self.whisper(t,g*.43)
            self.ring(t,f,.19,g*.46,38,.018,.9)
            self.ring(t,f*1.5,.18,g*.31,46,.03,1.4)
        elif char=='x':
            self.chime(t,f,g*.43,.32,'string')
            self.chime(t+.094,f*1.5,g*.36,.28,'string')
            self.whisper(t,g*.24)
        elif char=='F':
            self.noise(t,.375,194,130,g*.44,.23)
            self.noise(t,.38,866,540,g*.24,.11)
            self.splinters(t,.275,24,.22*g,1400)
            self.ring(t,104,.103,.66*g,83)
        elif char=='I':
            self.noise(t,.081,2800,2000,.33*g)
            for delay,r in [(0,1),(.024,1.5),(.045,1.334),(.09,2.004)]:
                self.chime(t+delay,f*r,.234*g,.121,'ice')
            self.splinters(t,.164,19,.26*g,2020)
        elif char=='Y':
            for i in range(5):
                at = t+.028*i+self.rng.uniform(0,.008)
                self.noise(at,.032,3380,1860,.32*g)
                self.ring(at,520-i*55,.018,.47*g,1800)
            self.drum(t,91,g*.79)
        elif char in 'ah':
            beats = [0,.129,.35] if char=='a' else [0,.121,.21,.275,.319]
            for i,delay in enumerate(beats):
                self.chime(t+delay,f*(1 if i%2==0 else 1.5),g*.56,.031,'metal')
                self.noise(t+delay,.024,3110,2100,.23*g)
            self.ring(t,f/2,.32,.47*g,21,.042)
        elif char=='p':
            self.ring(t,f*.444,.296,g*.55,303,.016,.7)
            self.chime(t,f*1.333,g*.37,.244,'metal')
            self.noise(t,.33,710,330,.23*g)
        elif char=='D':  # oak under tension, little dry leaves lifting
            self.drum(t,114,g*.52)
            for i in range(12):
                when = t+(i/12)**1.34*.222
                self.chime(when,f*(1.45-.04*i),.55*g,.028)
                self.noise(when,.024,588,310,g*.2)
            self.noise(t,.394,3570,1500,.071*g,.39)
            self.splinters(t,.194,9,.16*g,996)
        elif char=='S':
            self.chime(t,f,g*.64,.064)
            self.chime(t+.076,f*1.49,g*.51,.061)
            self.splinters(t,.196,20,.23*g,1080)
        elif char=='m':
            self.chime(t,f,g*.58,.212)
            self.chime(t+.084,f*1.3333,g*.4,.221)
            self.drops(t,.125,6,1260,.17*g)
        elif char=='P':
            self.noise(t,.228,1455,1300,.14*g)
            self.drops(t,.157,13,353,g*.42)
            self.ring(t,197,.093,.63*g,295)
        elif char=='t':
            self.chime(t,f,g*.4,.183,'glass')
            self.chime(t+.094,f*1.3333,g*.34,.153,'glass')
            self.drops(t,.156,4,960,.188*g)
        elif char=='e':
            self.chime(t,f,g*.35,.26,'glass')
            self.ring(t,f*2,.183,g*.31,-f,.018)
            self.noise(t,.24,1190,305,g*.15,.6)
        else:
            raise ValueError(char)

    def finish(self, rms):
        # Short room reflections at nonmetric spacings, highest partials damped.
        dry = self.data.copy()
        dull = np.convolve(dry,[.12,.23,.3,.23,.12],mode='same')
        for at,gain in [(.028,.121),(.057,-.094),(.083,.082),(.118,.049),(.167,-.043)]:
            self.mix(at,dull,gain)
        n = len(self.data)
        f = np.fft.rfftfreq(n,1/RATE)
        x = np.fft.irfft(np.fft.rfft(self.data)*np.minimum(1,f/82)**3,n)
        x[:32] *= np.linspace(0,1,32)
        x[-1600:] *= np.linspace(1,0,1600)**2
        x *= rms/max(.001,np.std(x))
        return .51*np.tanh(x/.51)


def strike(char):
    s = Sound(.43+IMPACT[char]+(.24 if char in 'Gp' else 0),char)
    t = IMPACT[char]
    if t>.05:
        s.noise(0,t*1.25,1260 if char!='R' else 467,380,.145,.69)
        if char in 'Rp':
            s.ring(.006,645,.164,.124,-510,.049)
    s.colour(char,t,1)
    return s.finish(.038)


def gift(char):
    s = Sound(.84,'gift'+char)
    # The awakened voice has a preceding response in its own material.
    material = ('wood' if char in 'DSm' else 'metal' if char in 'BRGahp'
                else 'glass' if char in 'Pte' else 'ice' if char in 'FIY' else 'string')
    s.chime(0,PITCHES[char]*.75,.43,.172,material)
    s.noise(0,.252,610,272,.146,.67)
    s.colour(char,.156,1.08)
    s.chime(.312,440 if char in 'TRDh' else 587.33,.198,.182,material)
    return s.finish(.048)


def choir(code, effect):
    # Every helper enters on an individual beat before the lead strikes.
    s = Sound(1.24,code)
    lead = code[0]
    k = 'BRGTCFIYDSP'.index(lead)
    key = [146.83,110,293.665,73.416,110,146.83,220,164.81,146.83,196,220][k]
    n = len(code)-1
    for i,c in enumerate(code[1:]):
        when = .009+.212*i/max(1,n-1)
        s.colour(c,when,.27/np.sqrt(n),1+.04*i)
        s.chime(when, PITCHES[c], .148/np.sqrt(n), .13, 'string')
    s.noise(0,.405,568,332,.132,.74)
    s.ring(.04,key*2,.218,.236,-key*.84,.122,.25)
    hit = .287+.012*n
    s.colour(lead,hit,1.05)
    # After the crest, the gameplay effect determines the response.
    if effect in ('storm','blast','stun','wave','flash'):
        s.drum(hit,73.42,1.02,.18)
        s.colour('Y' if effect in ('stun','storm') else 'F',hit+.044,.46)
    elif effect in ('shatter','prism','rays','beam'):
        for i,r in enumerate((2,3,4,6)):
            s.chime(hit+.052*i,key*r,.25,.234,'ice' if effect!='beam' else 'string')
        s.splinters(hit,.27,18,.11,2140)
    elif effect in ('execute','void','rewind','pull','share','hex'):
        s.whisper(hit+.121,.234)
        s.ring(hit,82.4,.28,.48,231,.04,1.4)
        s.ring(hit+.05,key*1.5,.27,.36,27,.015,.41)
        if effect=='rewind':
            s.colour('p',hit+.125,.4)
    elif effect in ('harvest','gold','sprout','bind'):
        s.colour('D' if effect in ('sprout','bind') else 't',hit+.075,.41)
        for i,r in enumerate((3,4,6)):
            s.chime(hit+.14*i,key*r,.232,.186,'wood' if effect=='bind' else 'string')
    elif effect in ('gas','venom','fire'):
        s.colour('F' if effect=='fire' else 'P',hit+.081,.4)
        s.noise(hit,.62,1375,800,.105,.3)
    elif effect in ('cluster','haste','mine','trap'):
        for i in range(3):
            s.drum(hit+.128*i,147-13*i,.59-.11*i,.086)
            s.chime(hit+.128*i,key*(3+i),.143,.109,'metal')
    else:
        raise ValueError(effect)
    # Whisper, embers and seed rattles have a slow natural attack.
    # A short, tuned partial puts the impact back on the animation beat.
    if lead in 'CFS' or code in ('IFY','DTI'):
        s.ring(hit,key*1.5,.029,1.8,210)
    s.chime(hit,key,.46,.28,'string')
    s.chime(hit+.034,key*1.5,.26,.237,'string')
    return s.finish(.067)


def special(name):
    s = Sound(1.3,name)
    if name=='world_roots':
        for i in range(3):
            s.colour('D',.12*i,.6,1.2-.18*i)
        s.drum(.19,73.4,1.14,.24)
        s.chime(.32,146.83,.45,.321)
    elif name=='beast':
        s = Sound(.275,name)
        s.ring(0,84,.052,.87,164,.003,.84)
        s.noise(0,.206,352,141,.41)
        s.noise(0,.139,1270,669,.13)
        return s.finish(.028)
    elif name=='howl':
        s = Sound(.69,name)
        for i in (1,2,3):
            s.ring(.01*i,179*i,.198,.63/i,-65*i,.062,1.21*i)
        s.noise(0,.47,701,232,.081,.38)
        return s.finish(.032)
    elif name=='mend':
        s = Sound(.59,name)
        s.whisper(.018,.175)
        s.ring(0,294,.102,.82,12,.025)
        s.ring(.1,440,.14,.76,21,.052,.29)
        return s.finish(.03)
    elif name=='hatch':
        s = Sound(.443,name)
        s.drops(.028,.143,14,224,.35)
        s.noise(.015,.22,610,286,.231)
        s.splinters(0,.09,6,.23,1102)
        return s.finish(.031)
    elif name=='warden':
        for i in (0,1,2):
            s.ring(.06*i,73.42*(i+1),.39,.57/(i+1)**.5,36,.112,.4)
        s.noise(0,.77,305,135,.184,.49)
        s.drum(.126,83,1.23,.251)
    elif name=='silence':
        s.whisper(.023,.44)
        s.chime(0,440,.37,.162,'ice')
        s.chime(.151,220,.59,.29,'metal')
        s.drum(.167,111,.88)
    else:
        raise ValueError(name)
    return s.finish(.06)


def save(path,data):
    data_out = io.BytesIO()
    with wave.open(data_out,'wb') as out:
        out.setparams((1,2,RATE,len(data),'NONE','not compressed'))
        out.writeframes((32767*np.clip(data,-1,1)).round().astype('<i2').tobytes())
    if not path.exists() or path.read_bytes() != data_out.getvalue():
        path.write_bytes(data_out.getvalue())


def main():
    OUT.mkdir(exist_ok=True)
    assert len(TYPES)==18 and len(GROUPS)==69
    sounds = {}
    for c,name in TYPES.items():
        if c in IMPACT:
            sounds['strike_'+name] = strike(c)
        sounds['skill_'+name] = gift(c)
    for code, effect in GROUPS.items():
        name = choir_key(code)
        assert name not in sounds, name
        sounds[name] = choir(code,effect)
    for name in ['world_roots','beast','warden','silence','howl','mend','hatch']:
        sounds[name] = special(name)
    for name,sound in sounds.items():
        if name.startswith('choir_'):
            # Highest-energy 16 ms window, centred at the visual impact.
            energy = np.convolve(sound*sound, np.ones(RATE*16//1000), mode='same')
            assert .27 <= energy.argmax()/RATE <= .36, name
        save(OUT/(name+'.wav'),sound)
    # Dry soundcheck, six short triptychs followed by ensemble cues.
    out = ROOT/'dist'
    out.mkdir(exist_ok=True)
    reel = np.zeros(30*RATE)
    for i, faction in enumerate(['BRG','TCx','FIY','ahp','DSm','Pte']):
        for j,c in enumerate(faction):
            at = round((3*i+.86*j+.1)*RATE)
            name = TYPES[c]
            s = sounds[('strike_' if c in IMPACT else 'skill_')+name]
            reel[at:at+len(s)] += s
    for i,code in enumerate(['FIY','TCx','BRRGB','GIh','DSm','Pte']):
        at = round((18+i*1.57)*RATE)
        s = sounds[choir_key(code)]
        reel[at:at+len(s)] += s
    s = sounds['world_roots']
    reel[round(27.75*RATE):round(27.75*RATE)+len(s)] += s
    save(out/'Voices.wav',reel*1.54)
    print(len(sounds),'cues in',OUT)


if __name__ == '__main__':
    main()
