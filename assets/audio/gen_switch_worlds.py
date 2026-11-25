"""v8: свой звук смены полярности в каждом мире (плейсхолдеры, заменяются файлами с теми же именами).
switch_n_<мир>.wav — к синему (N), switch_s_<мир>.wav — к красному (S). Классика — общий switch_n/s.
Запуск: python3 gen_switch_worlds.py sfx"""
import numpy as np, wave, sys, os
SR = 44100
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(23)

def t_(d): return np.arange(int(SR*d))/SR
def env(n, a=0.005, curve=4.0):
    t = np.arange(n)/SR
    e = np.minimum(1, t/max(a,1e-4)); dur = n/SR
    return e*np.exp(-curve*t/dur)
def chirp(f0, f1, d, shape='sine'):
    t = t_(d); f = f0*(f1/f0)**(t/d); ph = 2*np.pi*np.cumsum(f)/SR
    if shape=='sine': return np.sin(ph)
    if shape=='tri': return 2/np.pi*np.arcsin(np.sin(ph))
    if shape=='saw': return 2*((ph/(2*np.pi))%1)-1
    if shape=='sq': return np.sign(np.sin(ph))
def lp(x, cutoff):
    a = 1-np.exp(-2*np.pi*cutoff/SR); y = np.zeros_like(x); s = 0.0
    for i in range(len(x)):
        s += a*(x[i]-s); y[i] = s
    return y
def hp(x, c): return x - lp(x, c)
def bp(x, lo, hi): return hp(lp(x, hi), lo)
def noise(d): return rng.uniform(-1,1,int(SR*d))
def pad(x, n): return np.concatenate([x, np.zeros(max(0, n-len(x)))])[:n]
def save(name, x, gain=0.8):
    x = np.asarray(x, float); x = x/(np.max(np.abs(x))+1e-9)*gain
    f = min(len(x), 96); x[-f:] *= np.linspace(1,0,f)
    with wave.open(os.path.join(OUT, name+'.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x*32767).astype('<i2').tobytes())
def note(m): return 440*2**((m-69)/12)

# Sci-Fi: мерцающий «варп» — FM-чирп с хорусом и искрами сверху
for name, (f0, f1) in {'n': (480, 1500), 's': (1400, 420)}.items():
    d = 0.24; n = int(SR*d); t = t_(d)
    car = chirp(f0, f1, d)
    mod = np.sin(2*np.pi*(f0*1.5)*t + 2.2*np.sin(2*np.pi*37*t))
    x = (car*(0.7+0.3*mod) + 0.5*chirp(f0*1.007, f1*1.007, d, 'tri'))*env(n, 0.004, 4.5)
    sp = np.zeros(n)
    for k in range(6):
        i = int(n*k/7); m = int(SR*0.03)
        sp[i:i+m] += np.sin(2*np.pi*(3000+400*k)*t_(0.03))*env(m, 0.001, 6)[:len(sp[i:i+m])]
    save('switch_%s_scifi' % name, x + 0.25*sp, 0.75)

# Поп-арт: мультяшный «пум» — быстрый спад высоты + свисток-«фьють»
for name, (a, b) in {'n': (note(79), note(91)), 's': (note(84), note(72))}.items():
    d = 0.2; n = int(SR*d)
    pop = chirp(a*2.2, a, 0.05, 'sine')*env(int(SR*0.05), 0.001, 3)
    whistle = chirp(a, b, d, 'tri')*env(n, 0.01, 3.5)*(1+0.25*np.sin(2*np.pi*22*t_(d)))
    x = pad(pop, n)*0.9 + 0.6*whistle
    save('switch_%s_popart' % name, x, 0.75)

# Ар-деко: колокольчик (неровные обертоны), N — выше, S — ниже
for name, (m1, m2) in {'n': (88, 95), 's': (81, 76)}.items():
    d = 0.42; n = int(SR*d); x = np.zeros(n)
    for f, amp, c in [(note(m1), 1.0, 5), (note(m1)*2.76, 0.35, 8), (note(m2), 0.55, 6), (note(m2)*2.4, 0.2, 9)]:
        x += amp*np.sin(2*np.pi*f*t_(d))*env(n, 0.002, c)
    x[:int(SR*0.006)] += 0.3*hp(noise(0.006), 4000)
    save('switch_%s_artdeco' % name, x, 0.6)

# Фабрика: лязг металла + сервопривод вверх/вниз
for name, (f0, f1) in {'n': (380, 820), 's': (780, 340)}.items():
    d = 0.22; n = int(SR*d)
    clank_n = int(SR*0.09)
    clank = bp(noise(0.09), 900, 5000)*env(clank_n, 0.0008, 7)
    ring = (np.sin(2*np.pi*1730*t_(0.09)) + 0.6*np.sin(2*np.pi*2410*t_(0.09)))*env(clank_n, 0.0008, 6)
    servo = lp(chirp(f0, f1, d, 'saw'), 2600)*env(n, 0.02, 2.5)
    x = pad(0.8*clank + 0.5*ring, n) + 0.45*servo
    save('switch_%s_brick' % name, x, 0.75)
print('ok')
