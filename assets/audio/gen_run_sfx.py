"""Звуки режима INFINITE RUN: перестроение, вираж, магнитный прыжок, новый этап, смена мира, ворота,
перегрузка, рекорд, авария, падение, ветер скорости. Всё синтезируется кодом, как и остальные звуки игры.
Запуск: python3 gen_run_sfx.py sfx"""
import sys, wave, os
import numpy as np
SR = 44100
OUT = sys.argv[1]
rng = np.random.default_rng(23)

def t_(d): return np.arange(int(SR*d))/SR
def env(n, a=0.005, curve=4.0):
    t = np.arange(n)/SR
    return np.minimum(1, t/max(a, 1e-4))*np.exp(-curve*t/(n/SR))
def bell(n, peak=0.4):
    u = np.arange(n)/n
    return np.where(u < peak, np.sin(u/peak*np.pi/2)**2, np.cos((u-peak)/(1-peak)*np.pi/2)**2)
def chirp(f0, f1, d, shape='sine'):
    t = t_(d); ph = 2*np.pi*np.cumsum(f0*(f1/f0)**(t/d))/SR
    if shape == 'sine': return np.sin(ph)
    if shape == 'tri': return 2/np.pi*np.arcsin(np.sin(ph))
    return 2*((ph/(2*np.pi)) % 1)-1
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
def save(name, x, gain=0.8, sr=SR, loop=False):
    x = x/(np.max(np.abs(x))+1e-9)*gain
    if not loop:
        f = 160; x[-f:] *= np.linspace(1, 0, f)
    if sr != SR: x = x[::SR//sr]
    with wave.open(os.path.join(OUT, name+'.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes((x*32767).astype('<i2').tobytes())
def chord(ms, d, a=0.004, curve=4.0, shape='tri'):
    n = int(SR*d); return sum(chirp(note(m), note(m)*1.0005, d, shape) for m in ms)*env(n, a, curve)

d = 0.16; n = int(SR*d)                       # смена полосы: короткий магнитный «свист»
save('run_lane', band(noise(d), 900, np.linspace(2600, 6500, n))*bell(n, .3)*1.4 + chirp(320, 620, d)*env(n, .008, 5)*.35, .5)
d = 0.75; n = int(SR*d)                       # вираж: воздух проходит мимо
save('run_turn', band(noise(d), 260, 500+1900*bell(n, .45))*bell(n, .45), .5)
d = 0.8; n = int(SR*d)                        # магнитный прыжок
save('run_jump', mix((0, chirp(90, 900, .42, 'saw')*env(int(SR*.42), .01, 2.5)*.35), (0, chirp(180, 1500, .5)*env(int(SR*.5), .01, 3)*.7),
     (.1, band(noise(.7), 700, 4200)*bell(int(SR*.7), .3)*.7)), .7)
save('run_stage', mix((0, chord([60, 67], .3)), (.11, chord([64, 71], .3)), (.22, chord([67, 74, 79], .75, curve=3.4)),
     (0, chirp(120, 60, .35)*env(int(SR*.35), .002, 5)*1.8)), .72)
d = 1.5; n = int(SR*d)                        # портал в другой мир
u = np.linspace(0, 1, n)
save('run_world', band(noise(d), 200, 400+5200*u**2)*bell(n, .72)*1.3 + chirp(110, 660, d)*bell(n, .72)*.5
     + np.sin(2*np.pi*(440+6*np.sin(2*np.pi*7*t_(d)))*t_(d))*bell(n, .8)*.2, .75)
save('run_gate', mix((0, chirp(240, 960, .16, 'tri')*env(int(SR*.16), .003, 3)), (.06, chord([76, 83], .42, curve=5)*.7)), .55)
save('run_over', mix((0, chirp(110, 880, .6, 'saw')*bell(int(SR*.6), .85)*.35), (.45, chord([67, 74, 79, 86], .9, curve=3)),
     (.45, chirp(160, 40, .5)*env(int(SR*.5), .002, 4)*2.2)), .8)
save('run_record', mix(*[(i*.1, chord([m, m+7], .32 if i < 4 else 1.0, curve=3.2)) for i, m in enumerate([67, 71, 74, 79, 83])]), .7)
d = .9; n = int(SR*d)                         # авария
save('run_crash', lp(noise(d), np.geomspace(6000, 160, n))*env(n, .001, 6)*1.6 + chirp(210, 32, d)*env(n, .001, 4)*1.3
     + band(noise(d), 2400, 7000)*env(n, .001, 16)*.8, .92)
d = 1.0; n = int(SR*d)                        # падение с трассы
save('run_fall', chirp(760, 70, d, 'tri')*bell(n, .15)*.8 + band(noise(d), 300, np.linspace(3000, 500, n))*bell(n, .5)*.5, .6)
d = .3; n = int(SR*d)                         # удар бортом
save('run_bump', chirp(260, 90, d)*env(n, .001, 6)+band(noise(d), 700, 3200)*env(n, .001, 12)*.7, .75)
sec = 2.0; over = .4                          # ветер скорости: петля без шва, 22 кГц
x = band(noise(sec+over), 220, 1500); k = int(SR*over); m = int(SR*sec)
fade = np.sqrt(np.linspace(0, 1, k)); y = x[:m].copy(); y[:k] = y[:k]*fade + x[m:m+k]*np.sqrt(1-fade**2)
save('run_wind', y, .7, 22050, True)

# --- Хрупкие предметы: у каждого мира свой материал --------------------------------------------
def pings(freqs, d, curve=6.0, spread=.02):
    return mix(*[(rng.uniform(0, spread), chirp(f, f*.997, d)*env(int(SR*d), .001, curve*rng.uniform(.8, 1.4))) for f in freqs])
d = .42                                       # неон: энергетический барьер гаснет с треском
save('run_break_neon', mix((0, chirp(2400, 180, .3, 'saw')*env(int(SR*.3), .001, 5)*.5), (0, band(noise(d), 1800, 7000)*env(int(SR*d), .001, 9)*1.6),
     (.03, chirp(900, 90, .3)*env(int(SR*.3), .002, 5))), .6)
save('run_break_space', mix((0, pings([1760, 2637, 3520, 4699, 5274], .6)*.4), (0, band(noise(.2), 3000, 9000)*env(int(SR*.2), .001, 10)*1.2),
     (.07, pings([2093, 3136, 4186], .5)*.3)), .55)                       # кристаллы
save('run_break_toon', mix((0, chirp(520, 130, .16, 'tri')*env(int(SR*.16), .001, 4)*1.2), (0, band(noise(.14), 500, 3200)*env(int(SR*.14), .001, 7)*1.6),
     (.09, chirp(700, 1300, .12)*env(int(SR*.12), .004, 4)*.6)), .6)       # картонный «бум»
save('run_break_deco', mix((0, band(noise(.3), 2400, 9500)*env(int(SR*.3), .001, 9)*1.7), *[(rng.uniform(.01, .2), pings([rng.uniform(2500, 6500)], .28, 7)*.35) for _ in range(9)]), .55)   # витраж
save('run_break_plastic', mix((0, pings([233, 391, 587, 913, 1420], .55, 5)*.5), (0, band(noise(.12), 700, 5000)*env(int(SR*.12), .001, 7)*1.3)), .62)   # лист металла

# --- Редкие события: короткий вступительный знак каждого -------------------------------------------
d = 1.3; n = int(SR*d); u = np.linspace(0, 1, n)
save('run_event_neon', mix((0, band(noise(d), 300, 600+7000*u**2)*bell(n, .8)), *[(.1*i, chord([57+m], .5, curve=4, shape='saw')*.35) for i, m in enumerate([0, 7, 12, 19, 24, 31])],
     (.62, chord([69, 76, 81], .66, curve=3.5)*.7)), .68)
save('run_event_space', mix((0, np.sin(2*np.pi*(220*(1+.6*u)+30*np.sin(2*np.pi*5*u*d))*t_(d))*bell(n, .6)*.7), (0, chirp(1400, 90, d)*bell(n, .3)*.35),
     (.5, chord([74, 81, 88], .8, .12, 2.5, 'sine')*.4)), .66)
save('run_event_toon', mix((0, chirp(90, 40, .45)*env(int(SR*.45), .001, 4)*1.8), (0, lp(noise(.6), 1500)*env(int(SR*.6), .001, 5)*3.0),
     *[(.28+.1*i, chord([67+m], .22, curve=5, shape='tri')*.55) for i, m in enumerate([0, 4, 7, 12])]), .72)
save('run_event_deco', mix(*[(.085*i, chord([62+m, 74+m], .6, curve=4)*.4) for i, m in enumerate([0, 4, 7, 9, 12, 16, 19])], (.6, pings([1174, 1760, 2349, 3520], .7, 4)*.25)), .64)
k = chirp(110, 45, .4)*env(int(SR*.4), .001, 4)*1.8
save('run_event_plastic', mix((0, k), (.02, band(noise(.4), 200, 2600)*env(int(SR*.4), .001, 5)*1.4), (.45, k*.9), (.47, pings([311, 466, 830], .6, 4)*.4),
     (.1, np.sign(np.sin(2*np.pi*(440+110*np.sin(2*np.pi*2.2*t_(1.0)))*t_(1.0)))*bell(int(SR*1.0), .5)*.18)), .72)
save('run_check', mix((0, chord([76], .2, curve=5)), (.09, chord([83, 88], .5, curve=4)*.8), (0, band(noise(.5), 1200, 6000)*bell(int(SR*.5), .3)*.3)), .5)   # отметка 500 м
save('run_stamp', mix((0, chirp(150, 45, .25)*env(int(SR*.25), .001, 5)*1.6), (0, band(noise(.2), 300, 3000)*env(int(SR*.2), .001, 8)*1.2), (.02, pings([420, 690], .3, 7)*.3)), .55)  # удар пресса вдали
