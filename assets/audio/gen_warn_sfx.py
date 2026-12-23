"""Предупреждения об опасностях, свои звуки событий уровня и тихие механизмы.
Все предупреждения сведены к близкой громкости (loud), чтобы ни одно не терялось в музыке.
Каждая опасность узнаётся на слух: лазер — ровный писк (laser_warn, gen_sfx2.py), мина — три быстрых
сигнала вверх, динамит — шипящий фитиль, электричество — треск с гудением, груз — свист сверху вниз.
Запуск: python3 gen_warn_sfx.py sfx"""
import sys, wave, os
import numpy as np
SR = 44100
OUT = sys.argv[1]
rng = np.random.default_rng(41)

def t_(d): return np.arange(int(SR*d))/SR
def env(n, a=0.004, curve=4.0):
    t = np.arange(n)/SR
    return np.minimum(1, t/a)*np.exp(-curve*t/(n/SR))
def bell(n, peak=0.4):
    u = np.arange(n)/n
    return np.where(u < peak, np.sin(u/peak*np.pi/2)**2, np.cos((u-peak)/(1-peak)*np.pi/2)**2)
def tone(f0, f1, d, shape='sine'):
    t = t_(d); ph = 2*np.pi*np.cumsum(f0*(f1/f0)**(t/d))/SR
    if shape == 'sine': return np.sin(ph)
    if shape == 'tri': return 2/np.pi*np.arcsin(np.sin(ph))
    return np.tanh(3*np.sin(ph))                         # мягкий меандр
def lp(x, cutoff):
    c = np.broadcast_to(np.asarray(cutoff, float), x.shape); a = 1-np.exp(-2*np.pi*c/SR)
    y = np.zeros_like(x); s = 0.0
    for i in range(len(x)):
        s += a[i]*(x[i]-s); y[i] = s
    return y
def band(x, lo, hi): return lp(lp(x, hi), hi)-lp(x, lo)
def noise(d): return rng.uniform(-1, 1, int(SR*d))
def note(m): return 440*2**((m-69)/12)
def mix(*parts):
    n = max(len(p[1])+int(p[0]*SR) for p in parts); out = np.zeros(n)
    for off, x in parts:
        i = int(off*SR); out[i:i+len(x)] += x
    return out
def hit(f, d, curve=6.0, shape='sine', f1=None): return tone(f, f1 or f, d, shape)*env(int(SR*d), .002, curve)
def loudness(x):
    """Громкость самого громкого места на средних частотах, дБ (окно 80 мс, 22 кГц)."""
    y = band(np.concatenate([x, np.zeros(2000)]), 350, 6500); n = int(SR/2*.08)
    return 10*np.log10(np.convolve(y*y, np.ones(n)/n, 'same').max()+1e-12)
def save(name, x, gain, loud=None):
    x = lp(x, 9500.0)[::2]                               # 22 кГц: вдвое меньше файл
    if loud is not None:                                 # предупреждение: плотнее, но не выше gain
        x = x/np.max(np.abs(x)); src = x
        for g in np.geomspace(1, 60, 60):
            x = np.tanh(g*src)*gain
            if loudness(x) >= loud: break
    x = x/(np.max(np.abs(x))+1e-9)*gain
    x[-120:] *= np.linspace(1, 0, 120)
    with wave.open(os.path.join(OUT, name+'.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR//2)
        w.writeframes((x*32767).astype('<i2').tobytes())

# --- Предупреждения: короткие, на середине частот, слышны поверх музыки ---
save('warn_mine', mix(*[(i*.075, hit(f, .07, 3, 'soft')) for i, f in enumerate([880, 1109, 1397])]), .42)
d = .42; n = int(SR*d)
save('warn_tnt', band(noise(d), 2600, 8000)*bell(n, .75)*(.7+.3*np.sign(np.sin(2*np.pi*31*t_(d))))*1.3 + mix((0, hit(196, .1, 5, 'tri')), (.2, hit(196, .1, 5, 'tri')), (d-.01, np.zeros(441)))[:n]*.8, .5, -17)
d = .36; n = int(SR*d); crack = (rng.random(n) < .004)*rng.uniform(-1, 1, n)
save('warn_electric', tone(100, 100, d, 'soft')*(.6+.4*np.sin(2*np.pi*23*t_(d)))*bell(n, .5)*.5 + band(np.convolve(crack, np.exp(-np.arange(200)/40), 'same'), 1200, 7000)*bell(n, .6)*2.4, .46, -13)
save('warn_flip', mix((0, hit(587, .1, 4, 'tri')), (.1, hit(392, .14, 4, 'tri'))), .4, -18)     # стена сейчас сменит полюс
d = .5; n = int(SR*d)
save('warn_cargo', tone(1500, 520, d)*bell(n, .25) + tone(1510, 523, d, 'tri')*bell(n, .25)*.4, .42)

# --- Механизмы: тихие щелчки и ход, в игре звучат только рядом с шаром ---
save('mech_tick', mix((0, hit(1900, .035, 7)*.7), (0, band(noise(.03), 1500, 6000)*env(int(SR*.03), .0005, 7)*1.2), (.002, hit(620, .06, 7)*.5)), .4)
save('mech_gear', mix(*[(i*.045, band(noise(.04), 700, 3600)*env(int(SR*.04), .0005, 7)*1.3 + hit(430-30*i, .04, 6)*.5) for i in range(4)]), .42, -20)
save('mech_crane', mix((0, (tone(233, 233, .3, 'soft')+tone(294, 294, .3, 'soft'))*bell(int(SR*.3), .3))), .34)
d = .34; n = int(SR*d)
save('mech_slide', band(noise(d), 260, 1300)*bell(n, .5)*1.3 + tone(84, 120, d, 'tri')*bell(n, .5)*.6, .34)
save('mech_clank', mix((0, hit(310, .3, 7, 'tri')), (0, hit(743, .26, 8)*.6), (0, hit(1187, .2, 9)*.4), (0, band(noise(.06), 900, 5000)*env(int(SR*.06), .0005, 7))), .42)

# --- События уровня: свой короткий знак у каждого, общий мягкий конец ---
def horn(ms, d): return sum(tone(note(m), note(m), d, 'soft') for m in ms)*bell(int(SR*d), .2)*.4
d = .95; n = int(SR*d)
save('ev_storm', lp(noise(d), np.geomspace(3800, 140, n))*env(n, .002, 3)*2.2 + hit(70, d, 3)*.9 + mix((.05, band(noise(.16), 2500, 8000)*env(int(SR*.16), .001, 6)), (.22, band(noise(.1), 2500, 8000)*env(int(SR*.1), .001, 6)), (d-.01, np.zeros(441)))[:n], .62)
save('ev_laser', mix(*[(i*.14, tone(1800, 420, .13, 'soft')*env(int(SR*.13), .002, 3)) for i in range(4)], (.5, horn([64, 71], .4))), .5)
d = .9; n = int(SR*d)
save('ev_chaos', tone(180, 720, d, 'tri')*(.5+.5*np.sin(2*np.pi*np.cumsum(np.linspace(4, 18, n))/SR))*bell(n, .7) + tone(720, 180, d, 'tri')*bell(n, .4)*.6, .52)
d = 1.0; n = int(SR*d)
save('ev_gravity', tone(420, 38, d)*bell(n, .25) + tone(210, 30, d, 'tri')*bell(n, .4)*.7 + lp(noise(d), 300)*bell(n, .6)*1.5, .66)
save('ev_time', mix(*[(o, hit(f, .09, 6)+hit(f*2.7, .09, 14)*.3) for o, f in [(0, 1175), (.16, 880), (.36, 1175), (.62, 880)]], (.1, tone(660, 330, .8)*bell(int(SR*.8), .5)*.35)), .5)
save('ev_overload', mix((0, horn([45, 57], .28)*1.4), (.34, horn([45, 57], .28)*1.4), (.3, band(noise(.5), 400, 3000)*bell(int(SR*.5), .3)*.8), (.62, hit(95, .3, 5, 'tri', 50)*1.2)), .6)
save('ev_bonus', mix(*[(i*.075, hit(note(m), .3, 4, 'tri')+hit(note(m+12), .3, 7)*.4) for i, m in enumerate([67, 71, 74, 79, 83, 86])]), .52)
save('ev_end', mix((0, hit(note(74), .3, 4, 'tri')), (.1, hit(note(69), .34, 4, 'tri')), (.2, hit(note(62), .5, 4, 'tri'))), .4)
