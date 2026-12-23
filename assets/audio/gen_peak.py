"""Третий слой музыки, peak_<мир>.ogg: звучит только во время событий (AudioManager.set_event).
Та же длина и та же сетка аккордов, что у music_ и drive_ (compose_districts.py), поэтому слои
идут вместе. Моно и экономное качество: слой тихий, а файл едет в сборку каждому игроку.
Запуск: python3 gen_peak.py [ffmpeg]"""
import subprocess, sys
from pathlib import Path
import numpy as np
from scipy.signal import butter, sosfilt
from compose_districts import SCORES, RATE, TAU
ROOT = Path(__file__).resolve().parent

def hz(m): return 440*2**((m-69)/12)
def time(d): return np.arange(round(RATE*d))/RATE

def compose(i, score, encoder):
    name, bpm, meter, roots, _ = score
    rng = np.random.default_rng(230+i)
    beat = 60/bpm
    size = round(RATE*beat*meter*len(roots))
    bus = np.zeros(size)
    def add(at, x): bus[(round(at*beat*RATE)+np.arange(len(x))) % size] += x
    def pluck(f, d, drive=1.5, k=5):
        t = time(d); p = TAU*f*t
        return np.tanh(drive*(np.sin(p)+.4*np.sin(2*p)))*np.exp(-k*t/d)*np.minimum(1, t/.004)*np.minimum(1, (d-t)*60)
    def swell(f, d):
        t = time(d); p = TAU*f*t
        return (np.sin(p)+.5*np.sin(p*1.006)+.3*np.sin(2*p))*np.sin(np.pi*t/d)**2
    def hiss(d, k, lo, hi):
        t = time(d)
        return sosfilt(butter(2, [lo, hi], 'band', fs=RATE, output='sos'), rng.normal(0, .4, len(t)))*np.exp(-k*t)
    for b, root in enumerate(roots):
        s = b*meter
        third = 3 if root % 12 in [2, 4, 9] else 4
        if i == 3 and b >= 6: third = 4
        ch = [0, 7, 12, 12+third, 19, 24]
        if i == 0:                                     # неон: бегущее арпеджио шестнадцатыми
            for k in range(meter*4): add(s+k/4, pluck(hz(root+12+ch[[0, 2, 3, 4, 5, 4, 3, 2][k % 8]]), .2, 1.6)*(.34 if k % 4 else .5))
        elif i == 1:                                   # квант: широкие волны и пульс на каждую долю
            for j in (0, 1, 3): add(s, swell(hz(root+12+ch[j]), meter*beat)*.26)
            for k in range(meter*2): add(s+k/2, pluck(hz(root), .3, 2.4)*(.5 if k % 2 == 0 else .28))
        elif i == 2:                                   # комикс: духовые удары и трещотка
            for k in (0, .75, 1.5, 3): [add(s+k, pluck(hz(root+12+c), .24, 3, 3)*.26) for c in (0, third, 7)]
            for k in range(meter*4): add(s+k/4, hiss(.05, 70, 2500, 7000)*(.9 if k % 4 == 2 else .4))
        elif i == 3:                                   # золото: тиканье и струнные шаги вверх
            for k in range(meter*4): add(s+k/4, hiss(.03, 130, 2200, 6000)*(1. if k % 4 == 0 else .5))
            for k in range(meter*2): add(s+k/2, pluck(hz(root+12+ch[k % 6]), .34, 1.2, 4)*.42)
        else:                                          # завод: молот по железу и гудящий бас
            for k in (0, 1, 2, 3): add(s+k, pluck(hz(root+7)*2.76, .3, 1.2, 8)*.3); add(s+k, hiss(.16, 26, 500, 4000)*.9)
            for k in range(meter*2): add(s+k/2, pluck(hz(root-12+(12 if k % 2 else 0)), .26, 4, 3)*.42)
        if b == len(roots)-1:                          # подъём к началу петли
            t = time(meter*beat); add(s, sosfilt(butter(2, [400, 5000], 'band', fs=RATE, output='sos'), rng.normal(0, .3, len(t)))*(t/t[-1])**3*.5)
    data = bus*10**(-23.5/20)/np.sqrt(np.mean(bus*bus))   # средняя громкость как у drive_
    data = np.clip(data, -.85, .85)
    subprocess.run([encoder, '-v', 'error', '-y', '-f', 'f32le', '-ar', str(RATE), '-ac', '1', '-i', '-',
                    '-c:a', 'libvorbis', '-q:a', '0', str(ROOT/('music/peak_'+name+'.ogg'))],
                   input=data.astype('<f4').tobytes(), check=True)

if __name__ == '__main__':
    for index, item in enumerate(SCORES):
        compose(index, item, sys.argv[1] if len(sys.argv) > 1 else 'ffmpeg')
