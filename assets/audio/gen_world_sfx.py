"""Голоса миров: далёкие звуки (far_*), знак перехода в мир (world_*) и пробуждение механизма.
Далёкие звуки глухие (низкий срез) и с отражениями, поэтому не путаются с близкими предупреждениями.
Запуск: python3 gen_world_sfx.py sfx"""
import sys
import numpy as np
from scipy.signal import butter, sosfilt
import wave, os
SR = 22050
OUT = sys.argv[1]
rng = np.random.default_rng(77)

def t_(d): return np.arange(int(SR*d))/SR
def filt(x, lo, hi):
    if lo: x = sosfilt(butter(2, lo, 'high', fs=SR, output='sos'), x)
    return sosfilt(butter(2, hi, 'low', fs=SR, output='sos'), x)
def noise(d): return rng.normal(0, .3, int(SR*d))
def bell(n, peak=.4):
    u = np.arange(n)/n
    return np.where(u < peak, np.sin(u/peak*np.pi/2)**2, np.cos((u-peak)/(1-peak)*np.pi/2)**2)
def sweep(f0, f1, d): return np.sin(2*np.pi*np.cumsum(f0*(f1/f0)**(t_(d)/d))/SR)
def note(m): return 440*2**((m-69)/12)
def mix(d, *parts):
    out = np.zeros(int(SR*d))
    for off, x in parts:
        i = int(off*SR); x = x[:len(out)-i]; out[i:i+len(x)] += x
    return out
def space(x, times, fb=.55, hi=1800):
    """Отражения: каждое следующее тише и глуше."""
    out = x.copy()
    for k, dt in enumerate(times):
        i = int(dt*SR)
        if i < len(x): out[i:] += filt(x, 0, hi/(1+.35*k))[:len(x)-i]*fb**(k+1)
    return out
def save(name, x, gain):
    x = x/(np.max(np.abs(x))+1e-9)*gain
    n = int(SR*.15) if len(x) > SR*.5 else 100
    x[-n:] *= np.linspace(1, 0, n)
    with wave.open(os.path.join(OUT, name+'.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x*32767).astype('<i2').tobytes())

# --- Далёкие звуки ---
d = 3.4; n = int(SR*d); t = t_(d)                          # Neon City: поезд проходит за домами
clack = mix(d, *[(o+j, filt(noise(.09)*np.exp(-t_(.09)*45), 120, 900)*2) for o in np.arange(.5, 2.7, .42) for j in (0, .1)])
horn = sum(np.sin(2*np.pi*f*t*(1-.012*t/d)) for f in (311, 370, 466))*bell(n, .3)*(t < 1.9)*.16
save('far_classic', space(filt(noise(d), 60, 420)*bell(n, .5)*2.2+clack*bell(n, .5)+filt(horn, 200, 1100), [.13, .31, .5]), .55)
d = 3.2                                                    # Quantum World: эхо портала
ping = mix(d, *[(o, sweep(f, f*.5, .9)*bell(int(SR*.9), .08)*a) for o, f, a in [(0, 620, 1), (.55, 465, .6), (1.15, 348, .36)]])
save('far_scifi', space(filt(ping, 90, 1300), [.21, .47, .8, 1.2], .62, 1500), .42)
d = 2.8; n = int(SR*d); t = t_(d)                          # Chaos Arena: трибуны за ареной
crowd = sum(filt(noise(d), f*.8, f*1.25)*(1+.5*np.sin(2*np.pi*r*t+p)) for f, r, p in [(420, 3.1, 0), (640, 4.3, 1), (900, 5.7, 2), (1250, 6.9, 4)])
save('far_popart', space(filt(crowd, 200, 1500)*bell(n, .35), [.11, .26]), .42)
d = 3.6; t = t_(d)                                         # Golden Empire: башенный колокол, два удара
def toll(f): return sum(np.sin(2*np.pi*f*r*t_(2.6))*a*np.exp(-t_(2.6)*k) for r, a, k in [(.5, .7, 1.1), (1, 1, 1.6), (1.19, .6, 2.1), (1.5, .4, 2.6), (2, .5, 3.2), (2.7, .2, 5)])*np.minimum(1, t_(2.6)/.012)
save('far_artdeco', space(filt(mix(d, (0, toll(262)), (1.25, toll(262)*.75)), 80, 1300), [.17, .37]), .46)
d = 2.6                                                    # Chaos Factory: большой пресс в соседнем цехе
def slam(a): return (sweep(92, 38, .5)*np.exp(-t_(.5)*7)*1.4+filt(noise(.5)*np.exp(-t_(.5)*13), 200, 1700)*3)*a
chain = filt(noise(.5), 700, 1500)*bell(int(SR*.5), .7)*(.5+.5*np.sign(np.sin(2*np.pi*17*t_(.5))))*.25
save('far_brick', space(mix(d, (.0, chain), (.52, slam(1)), (1.5, slam(.45))), [.16, .33, .55], .55, 1300), .55)

# --- Переход в мир: общий подъём воздуха и свой знак мира (первые 0,4 с — сам портал) ---
def air(d, lo, hi): return filt(noise(d), lo, hi)*bell(int(SR*d), .28)
def pl(f, d, k=5, h=.3): return (np.sin(2*np.pi*f*t_(d))+h*np.sin(4*np.pi*f*t_(d)))*np.exp(-k*t_(d)/d)*np.minimum(1, t_(d)/.004)
D = 1.3
save('world_classic', space(mix(D, (0, air(.8, 300, 5000)*1.3), (0, sweep(110, 440, .4)*bell(int(SR*.4), .8)*.6),
    *[(.34+i*.07, pl(note(m), .5)*.55) for i, m in enumerate([57, 64, 69, 76])]), [.16, .3], .35, 4000), .6)
save('world_scifi', space(mix(D, (0, air(1., 200, 2600)), (0, sweep(900, 130, .5)*bell(int(SR*.5), .3)*.6),
    *[(.36+i*.11, pl(note(m), .7, 4, .1)*.5) for i, m in enumerate([62, 69, 74])]), [.13, .27, .43], .5, 3000), .55)
save('world_popart', mix(D, (0, sweep(160, 900, .26)*bell(int(SR*.26), .85)*.8), (.26, (filt(noise(.3), 200, 5000)*2.4+sweep(240, 60, .3)*1.4)*np.exp(-t_(.3)*14)),
    *[(.36+i*.08, np.tanh(2.5*pl(note(m), .3))*.34) for i, m in enumerate([72, 76, 79, 84])]), .6)
save('world_artdeco', space(mix(D, (0, air(.7, 500, 6000)*.7), *[(.04*i, filt(noise(.03)*np.exp(-t_(.03)*120), 900, 6000)*1.5) for i in range(8)],
    (.34, pl(note(57), .9, 4)*.6), (.34, pl(note(69)*1.003, .9, 4)*.5), (.5, pl(note(73), .75, 4)*.4)), [.19], .3, 4000), .58)
save('world_brick', space(mix(D, (0, filt(noise(.34), 300, 2600)*bell(int(SR*.34), .8)*1.3), (.32, slam(1.5)[:int(SR*.5)]),
    (.33, pl(233, .7, 5, .6)*.4), (.33, pl(620, .5, 7)*.4)), [.14, .28], .42, 2000), .62)

# --- Механизм просыпается: щелчок реле и короткий разгон ---
d = .5; n = int(SR*d)
save('mech_wake', mix(d, (0, filt(noise(.03)*np.exp(-t_(.03)*160), 600, 5000)*2), (.03, sweep(130, 330, .42)*bell(int(SR*.42), .7)*.5+filt(noise(.42), 300, 1400)*bell(int(SR*.42), .7)*.5)), .34)
