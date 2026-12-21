"""Regenerate the district score and Foley with Python, numpy and ffmpeg."""
import sys
import subprocess
import wave
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent
RATE = 32000
TAU = 2*np.pi
SCORES = [
    ("classic", 116, 4, [45,41,48,43,45,41,50,43], [0,4,2,1,3,2,1,2]),
    ("scifi", 76, 4, [38,46,41,48,38,46,43,45], [3,1,4,2,0,2,4,1]),
    ("popart", 144, 4, [48,43,45,41,48,40,41,43], [2,3,1,2,4,3,2,1]),
    ("artdeco", 102, 3, [45,50,43,48,41,38,40,40], [0,2,3,4,2,1]),
    ("brick", 124, 4, [38,38,41,39,38,45,43,39], [0,0,2,1,0,3,2,0])
]


def compose(i, score, encoder):
    name, bpm, meter, roots, motif = score
    rng = np.random.default_rng(23+i)
    beat = 60/bpm
    size = round(RATE*beat*meter*len(roots))
    music, drive, air = np.zeros((3,size,2))

    def add(bus, at, signal, pan=0):
        j = (round(at*beat*RATE)+np.arange(len(signal))) % size
        bus[j,0] += signal*(1-pan)
        bus[j,1] += signal*(1+pan)

    def time(seconds):
        return np.arange(round(RATE*seconds))/RATE

    def voice(f, length, kind):
        t = time(length)
        p = TAU*f*t
        if kind == 'pad':
            return (np.sin(p)+.6*np.sin(p*1.004)+.22*np.sin(2*p))*np.sin(np.pi*t/length)**2
        if kind == 'bass':
            tone = np.tanh((1+i*.36)*np.sin(p)+.45*np.sin(2*p))
        elif i == 0:
            tone = np.sin(p+.52*np.sin(2*p))+.3*np.sin(p*1.008)
        elif i == 1:
            tone = np.sin(p+1.5*np.sin(2.01*p)*np.exp(-5*t))
        elif i == 2:
            tone = np.tanh(3*np.sin(p))+.26*np.sin(p*2)
        elif i == 3:
            tone = np.sin(p)+.41*np.sin(p*2.006)+.22*np.sin(p*4.12)*np.exp(-10*t)
        else:
            tone = np.sin(p+.94*np.sin(1.47*p))+.32*np.sin(p*2.7)
        return tone*np.minimum(1,t/.006)*np.exp(-4*t/length)*np.minimum(1,(length-t)*50)

    def hz(note):
        return 440*2**((note-69)/12)

    for b, root in enumerate(roots):
        start = b*meter
        third = 3 if root%12 in [2,4,9] else 4
        if i == 3 and b >= 6:
            third = 4
        chord = [0,third,7,12,14 if i != 4 else 19]
        for j in range(3):
            pad = voice(hz(root+chord[j]+12),(meter+1.2)*beat,'pad')
            add(music,start-.6,pad*[.09,.16,.055,.1,.055][i],(j-1)*.45)
        for k in range(meter*2):
            pos = start+k/2
            if k in [[0,3,4,6],[0,5],[0,2,3,5,6],[0,4],[0,1,3,4,7]][i]:
                add(music,pos,.44*voice(hz(root-12+(7 if k==3 else 0)),beat*1.6,'bass'))
            if k in [[0,1,3,4,5,7],[1,4,7],[0,1,3,5,6],[0,1,2,3,4,5],[0,3,6]][i]:
                n = motif[(k+(b%2)*2)%len(motif)]
                lead = voice(hz(root+12+chord[n]),[.48,2.4,.25,1.1,.32][i],'lead')
                pan = .32*np.cos(b+k)
                add(music,pos,.24*lead,pan)
                add(music,pos+.75,.065*lead,-pan)
                if b in (3,7):
                    add(music,pos+.25,.11*voice(hz(root+24+chord[n]),.45,'lead'),-pan)
            t = time(.34)
            noise = rng.normal(0,.26,len(t))
            if k%2 == 0:
                kick = np.sin(TAU*(53*t-3*np.exp(-39*t)))*np.exp(-16*t)
                add(drive,pos,.8*kick)
                if k == 0 or i in [0,2,4]:
                    add(music,pos,.24*kick)
            if k in (2,6):
                add(drive,pos,(noise+.25*np.sin(TAU*177*t))*np.exp(-22*t))
            if k%2:
                hat = np.diff(noise,prepend=0)*np.exp(-55*t)
                add(drive,pos,.57*hat,.28)
                if i == 3:
                    add(air,pos,hat+.22*voice(1480+120*k,.34,'lead'),-.3)
            if i == 4 and k in (0,4):
                add(air,pos,.27*voice(113+k*17,.34,'lead')+noise*np.exp(-10*t),.4-k*.2)
        t = time(beat*meter)
        wind = np.convolve(rng.normal(size=len(t)),np.ones(33)/33,'same')
        sweep = np.sin(np.pi*t/t[-1])**(2 if i!=4 else 18)
        add(air,start,sweep*wind*[.23,.3,.1,.1,.53][i],(-1)**b*.6)
        if i in [0,1,2]:
            add(air,start+1,.09*voice(hz(root+36),1.4,'lead'),(-1)**b*.58)

    x = TAU*np.arange(size)/size
    hum = np.sin(round(hz(roots[0]-12)*size/RATE)*x+np.sin(3*x))
    air += (.09*hum*(1+.32*np.sin(x*meter*8)))[:,None]
    for audio, path, peak in [(music,'music/music_',.79),(drive,'music/drive_',.69),(air,'ambient/amb_',.48)]:
        data = audio*peak/np.max(abs(audio))
        subprocess.run([encoder,'-v','error','-y','-f','f32le','-ar',str(RATE),'-ac','2','-i','-',
                        '-c:a','libvorbis','-q:a','4',str(ROOT/(path+name+'.ogg'))],
                       input=data.astype('<f4').tobytes(),check=True)

    folder = ROOT/'districts'/name
    folder.mkdir(parents=True,exist_ok=True)
    for key, length, freq, bend, grit in [
        ('coin',.24,880,1.5,0),('land',.14,148,.35,.25),('crusher',.46,181,.28,.55),
        ('phase',.58,300,3,.08),('gate_open',.42,180,2.5,.16),('zap',.21,770,.21,.12),
        ('explosion',.64,119,.21,.85),('damage',.25,220,.28,.35),('whoosh',.32,210,1.8,.7),
        ('orb',.34,604,2,0),('blade',.28,441,.54,.52),('pulse',.31,333,1.5,.05)]:
        t = time(length)
        u = t/length
        glide = (u>.26) if key in ('coin','orb') else u
        pitch = freq*[1,.84,1.23,.75,.61][i]*(1+(bend-1)*glide)
        p = TAU*np.cumsum(pitch)/RATE
        tone = np.sin(p+.5*np.sin(p*[2,2.01,3,4.13,1.48][i]))
        if i == 2:
            tone = np.tanh(2.8*tone)
        if i in (3,4):
            tone += .48*np.sin(p*(2.01 if i==3 else 2.67))
        noise = np.convolve(rng.normal(size=len(t)),np.ones(6)/2.45,'same')
        env = np.sin(np.pi*u) if key in ('whoosh','phase') else (1-u)**2*np.minimum(1,t/.003)
        y = env*(tone*(1-grit)+noise*grit)
        with wave.open(str(folder/(key+'.wav')),'wb') as out:
            out.setparams((1,2,RATE,0,'NONE',''))
            out.writeframes((y*17300/max(1,np.max(abs(y)))).astype('<i2').tobytes())


if __name__ == '__main__':
    for index, item in enumerate(SCORES):
        compose(index, item, sys.argv[1] if len(sys.argv)>1 else 'ffmpeg')
