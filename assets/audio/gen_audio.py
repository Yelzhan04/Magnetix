"""Процедурная генерация звуков MAGNET RUSH (плейсхолдеры, заменяются на звуки дизайнера)."""
import numpy as np, wave, sys, os
SR = 44100
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)

def t_(dur): return np.arange(int(SR*dur))/SR
def env(n, a=0.005, r=None, curve=4.0):
    t = np.arange(n)/SR
    e = np.minimum(1, t/max(a,1e-4))
    dur = n/SR
    e *= np.exp(-curve*t/dur) if r is None else np.clip(1-(t-(dur-r))/r,0,1)**2
    return e
def chirp(f0, f1, dur, shape='sine'):
    t = t_(dur)
    f = f0*(f1/f0)**(t/dur)
    ph = 2*np.pi*np.cumsum(f)/SR
    if shape=='sine': return np.sin(ph)
    if shape=='tri': return 2/np.pi*np.arcsin(np.sin(ph))
    if shape=='saw': return 2*((ph/(2*np.pi))%1)-1
    if shape=='sq': return np.sign(np.sin(ph))
def lp(x, cutoff):
    # однополюсный ФНЧ, cutoff может быть массивом
    c = np.broadcast_to(np.asarray(cutoff,float), x.shape)
    a = 1-np.exp(-2*np.pi*c/SR)
    y = np.zeros_like(x); s = 0.0
    for i in range(len(x)):
        s += a[i]*(x[i]-s); y[i]=s
    return y
def hp(x, cutoff): return x - lp(x, cutoff)
def noise(dur): return rng.uniform(-1,1,int(SR*dur))
def save(name, x, gain=0.9):
    x = np.asarray(x, float)
    x = x/ (np.max(np.abs(x))+1e-9) * gain
    fade = min(len(x), 64); x[-fade:] *= np.linspace(1,0,fade)
    with wave.open(os.path.join(OUT,name),'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x*32767).astype('<i2').tobytes())

# Переключение полярности: N — вверх, S — вниз. Чистый «зап» + щелчок.
for name,(f0,f1) in {'switch_n.wav':(520,1240),'switch_s.wav':(1100,460)}.items():
    d=0.16; n=int(SR*d)
    x = chirp(f0,f1,d,'tri')*env(n,0.002,curve=5) + 0.35*chirp(f0*2,f1*2,d,'sine')*env(n,0.002,curve=9)
    click = hp(noise(0.012),3000)*env(int(SR*0.012),0.0005,curve=6)
    x[:len(click)] += 0.5*click
    save(name, x, 0.8)

# Свист перелёта: шум с плавающим фильтром
d=0.42; n=int(SR*d); t=t_(d)
cut = 400+2600*np.sin(np.pi*t/d)**2
x = lp(noise(d), cut)*np.sin(np.pi*t/d)**1.5
save('whoosh.wav', x, 0.7)

# Прилипание к стене: мягкий глухой удар + металлический призвук
d=0.18; n=int(SR*d)
x = chirp(180,55,d)*env(n,0.001,curve=7) + 0.25*np.sin(2*np.pi*1800*t_(d))*env(n,0.001,curve=25) + 0.3*lp(noise(d),1500)*env(n,0.0005,curve=30)
save('land.wav', x, 0.85)

# Смерть: взрыв — шумовой удар со спадающим фильтром + низкий бум
d=0.9; n=int(SR*d); t=t_(d)
x = lp(noise(d), 6000*np.exp(-5*t)+120)*env(n,0.001,curve=4) + 0.9*chirp(110,32,d)*env(n,0.002,curve=5)
save('death.wav', x, 0.95)

# Финиш: восходящее мажорное арпеджио
notes=[523.25,659.25,783.99,1046.5]
x=np.zeros(int(SR*1.1))
for i,f in enumerate(notes):
    d=0.5 if i<3 else 0.8; n=int(SR*d); s=int(SR*0.09*i)
    tone=(chirp(f,f,d,'tri')+0.3*chirp(2*f,2*f,d,'sine'))*env(n,0.004,curve=4)
    x[s:s+n]+=tone[:len(x)-s]
save('finish.wav', x, 0.8)

# Тап по кнопке UI
d=0.05; n=int(SR*d); save('ui_tap.wav', chirp(900,1300,d,'sine')*env(n,0.001,curve=8), 0.6)

# ---------------------------------------------------------------------------
# Музыка: по петле на каждый стиль трассы. Бесшовные петли по 8 тактов.

def note(n):  # MIDI → Гц
    return 440.0 * 2 ** ((n - 69) / 12)

def render(bpm, bars, parts):
    beat = 60 / bpm
    L = int(SR * beat * 4 * bars)
    mix = np.zeros(L)
    def place(sig, at):
        s0 = int(at * SR) % L
        e = s0 + len(sig)
        if e <= L:
            mix[s0:e] += sig
        else:  # заворачиваем хвост в начало — петля без щелчка
            mix[s0:] += sig[:L - s0]
            mix[:e - L] += sig[L - s0:]
    for part in parts:
        part(place, beat, bars)
    return mix

def kick(d=0.28, f0=150, f1=42): return chirp(f0, f1, d) * env(int(SR*d), 0.001, curve=6)
def hat(d=0.05): return hp(noise(d), 7000) * env(int(SR*d), 0.0005, curve=10)
def snare(d=0.18): return (hp(noise(d), 1500)*0.7 + 0.3*np.sin(2*np.pi*190*t_(d))) * env(int(SR*d), 0.001, curve=8)
def clap(d=0.15):
    x = hp(noise(d), 1200) * env(int(SR*d), 0.001, curve=9)
    for k in (1, 2):
        o = int(SR*0.012*k); x[o:] += 0.6*x[:-o]
    return x
def pluck(f, d, shape='tri', cutoff=2500, curve=7):
    n = int(SR*d); return lp(chirp(f, f, d, shape), cutoff) * env(n, 0.002, curve=curve)
def marimba(f, d=0.4):
    n = int(SR*d); tt = t_(d)
    return (np.sin(2*np.pi*f*tt) + 0.3*np.sin(2*np.pi*f*4*tt)*np.exp(-30*tt)) * env(n, 0.001, curve=8)
def bell(f, d=1.2):
    n = int(SR*d); tt = t_(d)
    return (np.sin(2*np.pi*f*tt) + 0.5*np.sin(2*np.pi*f*2.76*tt) + 0.25*np.sin(2*np.pi*f*5.4*tt)) * env(n, 0.002, curve=5)
def piano(freqs, d=0.5):
    n = int(SR*d); tt = t_(d); x = np.zeros(n)
    for f in freqs:
        x += (np.sin(2*np.pi*f*tt) + 0.4*np.sin(2*np.pi*2*f*tt)*np.exp(-6*tt) + 0.15*np.sin(2*np.pi*3*f*tt)*np.exp(-9*tt))
    return x * env(n, 0.003, curve=5)
def pad(freqs, d, cutoff=900):
    n = int(SR*d)
    x = sum(chirp(f, f, d, 'saw') + chirp(f*1.004, f*1.004, d, 'saw') for f in freqs)
    return lp(x, cutoff) * np.minimum(1, np.minimum(np.arange(n)/(SR*0.4), (n-np.arange(n))/(SR*0.4)))
def echo(x, delay, fb=0.4, times=3):
    y = x.copy(); o = int(SR*delay)
    for k in range(1, times+1):
        if o*k < len(x): y[o*k:] += (fb**k) * x[:-o*k]
    return y

def drums(kick_beats=(0,1,2,3), snare_beats=(1,3), hats=8, kv=0.9, sv=0.35, hv=0.25, swing=0.0, sn=snare):
    def part(place, beat, bars):
        for bar in range(bars):
            b0 = bar*4*beat
            for k in kick_beats: place(kick()*kv, b0 + k*beat)
            for k in snare_beats: place(sn()*sv, b0 + k*beat)
            for h in range(hats):
                off = (beat*4/hats) * h
                if swing and h % 2 == 1: off += beat*4/hats*swing
                place(hat()*hv*(1.0 if h % 2 else 0.6), b0 + off)
    return part

# 1) Классика: Am–F–C–G, 120 BPM, синт-бас и арпеджио
def classic():
    chords = [(45,[57,60,64]),(41,[53,57,60]),(48,[60,64,67]),(43,[55,59,62])]
    def bass(place, beat, bars):
        for bar in range(bars):
            r = note(chords[bar%4][0])
            for k in range(8):
                d = beat/2*0.9; n = int(SR*d)
                b = lp(chirp(r, r, d, 'saw'), 300+900*env(n, 0.002, curve=6)) * env(n, 0.003, r=0.03)
                place(b*0.45, bar*4*beat + k*beat/2)
    def arp(place, beat, bars):
        seq = [0,1,2,1,0,2,1,2]*2
        for bar in range(bars):
            ch = chords[bar%4][1]
            for k in range(16):
                f = note(ch[seq[k]]+12); d = beat/4*0.95
                place((chirp(f,f,d,'sq')*0.5 + chirp(f,f,d,'tri')) * env(int(SR*d),0.002,curve=7) * 0.16, bar*4*beat + k*beat/4)
    def pads(place, beat, bars):
        for bar in range(bars):
            place(pad([note(n) for n in chords[bar%4][1]], beat*4)*0.05, bar*4*beat)
    return render(120, 8, [drums(), bass, arp, pads])

# 2) Sci-Fi фэнтези: Dm–Bb–F–C, 96 BPM, широкий пад, колокольчики с эхом
def scifi():
    chords = [(38,[62,65,69]),(34,[58,62,65]),(41,[60,65,69]),(36,[60,64,67])]
    def bass(place, beat, bars):
        for bar in range(bars):
            r = note(chords[bar%4][0])
            for k in (0, 1.5, 2, 3.5):
                d = beat*0.9; n = int(SR*d)
                place(lp(chirp(r, r, d, 'saw'), 220+500*env(n,0.004,curve=5))*env(n,0.004,curve=3)*0.5, bar*4*beat + k*beat)
    def bells(place, beat, bars):
        seq = [2,1,0,1,2,0,1,2]
        for bar in range(bars):
            ch = chords[bar%4][1]
            for k in range(8):
                f = note(ch[seq[(k+bar)%8]]+12)
                place(echo(np.concatenate([bell(f,0.9), np.zeros(int(SR*1.6))]), beat*0.75, 0.45, 3)*0.10, bar*4*beat + k*beat/2)
    def pads(place, beat, bars):
        for bar in range(bars):
            place(pad([note(n) for n in chords[bar%4][1]] + [note(chords[bar%4][1][0]-12)], beat*4, 700)*0.07, bar*4*beat)
    soft = drums(kick_beats=(0,2.5), snare_beats=(), hats=4, kv=0.7, hv=0.12)
    return render(96, 8, [soft, bass, bells, pads])

# 3) Поп-арт + аниме: C–G–Am–F, 150 BPM, чиптюн
def popart():
    chords = [(48,[60,64,67]),(43,[59,62,67]),(45,[60,64,69]),(41,[60,65,69])]
    def bass(place, beat, bars):
        for bar in range(bars):
            r = chords[bar%4][0]
            for k in range(8):
                f = note(r + (12 if k % 2 else 0)); d = beat/2*0.8
                place(chirp(f,f,d,'sq')*env(int(SR*d),0.002,r=0.02)*0.22, bar*4*beat + k*beat/2)
    def lead(place, beat, bars):
        melody = [0,2,1,2, 0,1,2,1, 2,2,1,0, 1,2,0,2]
        for bar in range(bars):
            ch = chords[bar%4][1]
            for k in range(16):
                if (k+bar) % 5 == 4: continue
                f = note(ch[melody[k]]+12); d = beat/4*0.85
                place(chirp(f,f,d,'sq')*env(int(SR*d),0.001,curve=4)*0.10, bar*4*beat + k*beat/4)
    return render(150, 8, [drums(kick_beats=(0,1,2,3), snare_beats=(1,3), hats=8, kv=0.8, sv=0.45, hv=0.3, sn=clap), bass, lead])

# 4) Ар-деко: свинг 112 BPM, Dm7–G7–Cmaj7–A7, шагающий бас, пиано, райд
def artdeco():
    prog = [(38,[53,57,60,65]),(43,[53,59,62,65]),(36,[52,55,59,64]),(45,[55,61,64,67])]
    walks = [[0,3,5,7],[0,4,7,5],[0,2,4,7],[0,4,7,6]]
    def bass(place, beat, bars):
        for bar in range(bars):
            r, _ = prog[bar%4]
            for k in range(4):
                f = note(r + walks[bar%4][k]); d = beat*0.95; n = int(SR*d)
                place((np.sin(2*np.pi*f*t_(d)) + 0.3*np.sin(2*np.pi*2*f*t_(d)))*env(n,0.004,curve=3.5)*0.55, bar*4*beat + k*beat)
    def comp(place, beat, bars):
        for bar in range(bars):
            ch = [note(n) for n in prog[bar%4][1]]
            for k in (1, 3):
                place(piano(ch, 0.45)*0.11, bar*4*beat + k*beat)
            if bar % 2: place(piano(ch, 0.3)*0.07, bar*4*beat + 2.66*beat)
    def ride(place, beat, bars):
        for bar in range(bars):
            for k in range(4):
                place(hp(noise(0.25),5000)*env(int(SR*0.25),0.001,curve=6)*0.10, bar*4*beat + k*beat)
                if k % 2 == 1:
                    place(hp(noise(0.12),5000)*env(int(SR*0.12),0.001,curve=7)*0.07, bar*4*beat + k*beat + beat*0.66)
            place(kick(0.2, 90, 45)*0.35, bar*4*beat)
    return render(112, 8, [bass, comp, ride])

# 5) Конструктор: F–C–Dm–Bb, 126 BPM, маримба, хлопки, прыгучий бас
def brick():
    chords = [(41,[65,69,72]),(36,[64,67,72]),(38,[62,65,69]),(34,[62,65,70])]
    def bass(place, beat, bars):
        for bar in range(bars):
            r = chords[bar%4][0]
            for k, step in enumerate([0,0,7,0,12,0,7,5]):
                f = note(r+step); d = beat/2*0.7
                place(pluck(f, d, 'tri', 900, 6)*0.5, bar*4*beat + k*beat/2)
    def mar(place, beat, bars):
        pat = [0,1,2,1,2,1,0,2, 1,2,0,1,2,2,1,0]
        for bar in range(bars):
            ch = chords[bar%4][1]
            for k in range(16):
                if k % 4 == 3 and bar % 2: continue
                place(marimba(note(ch[pat[k]]), 0.35)*0.16, bar*4*beat + k*beat/4)
    def toy(place, beat, bars):
        for bar in range(0, bars, 2):
            place(bell(note(chords[bar%4][1][2]+12), 0.8)*0.05, bar*4*beat + 3.5*beat)
    return render(126, 8, [drums(kick_beats=(0,2), snare_beats=(1,3), hats=8, kv=0.75, sv=0.4, hv=0.18, sn=clap), bass, mar, toy])

for name, fn in [('classic', classic), ('scifi', scifi), ('popart', popart), ('artdeco', artdeco), ('brick', brick)]:
    save('music_%s.wav' % name, fn(), 0.7)
print('ok')
