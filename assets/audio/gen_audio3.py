"""Процедурный звук v7 (плейсхолдеры, заменяются файлами дизайнера с теми же именами):
  * music/drive_<мир>.ogg — слой «напряжения» к музыке мира: тот же темп и длина (8 тактов),
    играет синхронно с основной петлёй, громкость меняется в игре (комбо, события);
  * ambient/amb_<мир>.ogg — тихий фон мира (гул, тиканье, цех), бесшовная петля 8 с;
  * sfx/*.wav — притяжение, отталкивание, появление, Perfect Run, обрыв комбо, пауза/продолжение.
Запуск из этой папки: python3 gen_audio3.py   (нужны numpy и ffmpeg для .ogg)"""
import numpy as np, wave, os, subprocess, sys

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
rng = np.random.default_rng(23)


def t_(d): return np.arange(int(SR * d)) / SR
def env(n, a=0.005, curve=4.0, r=None):
    t = np.arange(n) / SR
    e = np.minimum(1, t / max(a, 1e-4)); dur = n / SR
    e = e * (np.exp(-curve * t / dur) if r is None else np.clip(1 - (t - (dur - r)) / r, 0, 1) ** 2)
    return e
def chirp(f0, f1, d, shape='sine'):
    t = t_(d); f = f0 * (f1 / f0) ** (t / d); ph = 2 * np.pi * np.cumsum(f) / SR
    if shape == 'sine': return np.sin(ph)
    if shape == 'tri': return 2 / np.pi * np.arcsin(np.sin(ph))
    if shape == 'saw': return 2 * ((ph / (2 * np.pi)) % 1) - 1
    if shape == 'sq': return np.sign(np.sin(ph))
def tone(f, d, shape='sine'): return chirp(f, f * 1.0001, d, shape)
def lp(x, cutoff):
    # однополюсный ФНЧ как свёртка с экспоненциальным ядром (быстро на numpy, cutoff — число)
    a = 1 - np.exp(-2 * np.pi * float(cutoff) / SR)
    n = int(min(len(x), max(8, np.ceil(np.log(1e-4) / np.log(1 - a)))))
    h = a * (1 - a) ** np.arange(n)
    return np.convolve(x, h)[:len(x)]
def hp(x, c): return x - lp(x, c)
def noise(d): return rng.uniform(-1, 1, int(SR * d))
def note(m): return 440 * 2 ** ((m - 69) / 12)


def save_wav(path, x, gain=0.9, fade=True):
    x = np.asarray(x, float); x = x / (np.max(np.abs(x)) + 1e-9) * gain
    if fade:
        f = min(len(x), 96); x[-f:] *= np.linspace(1, 0, f)
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype('<i2').tobytes())


def save_ogg(path, x, gain=0.7):
    tmp = path + '.tmp.wav'
    save_wav(tmp, x, gain, fade=False)
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'libvorbis', '-q:a', '3', path], check=True)
    os.remove(tmp)


# --- Петли --------------------------------------------------------------------------------
def render(bpm, bars, parts):
    beat = 60 / bpm
    L = int(SR * beat * 4 * bars)
    mix = np.zeros(L)
    def place(sig, at):
        s0 = int(at * SR) % L
        e = s0 + len(sig)
        if e <= L:
            mix[s0:e] += sig
        else:
            mix[s0:] += sig[:L - s0]
            mix[:e - L] += sig[L - s0:]
    for part in parts:
        part(place, beat, bars)
    return mix

def kick(d=0.25, f0=150, f1=45): return chirp(f0, f1, d) * env(int(SR * d), 0.001, curve=6)
def hat(d=0.04): return hp(noise(d), 7000) * env(int(SR * d), 0.0005, curve=10)
def ohat(d=0.16): return hp(noise(d), 6000) * env(int(SR * d), 0.001, curve=5)
def snare(d=0.16): return (hp(noise(d), 1500) * 0.7 + 0.3 * np.sin(2 * np.pi * 200 * t_(d))) * env(int(SR * d), 0.001, curve=8)
def clap(d=0.14):
    x = hp(noise(d), 1200) * env(int(SR * d), 0.001, curve=9)
    for k in (1, 2):
        o = int(SR * 0.011 * k); x[o:] += 0.6 * x[:-o]
    return x
def shaker(d=0.06): return hp(noise(d), 4500) * env(int(SR * d), 0.01, curve=6)
def pluck(f, d, shape='saw', cutoff=2200, curve=7):
    return lp(chirp(f, f, d, shape), cutoff) * env(int(SR * d), 0.002, curve=curve)
def bell(f, d=0.6):
    tt = t_(d)
    return (np.sin(2 * np.pi * f * tt) + 0.5 * np.sin(2 * np.pi * f * 2.76 * tt) + 0.2 * np.sin(2 * np.pi * f * 5.4 * tt)) * env(int(SR * d), 0.002, curve=6)
def marimba(f, d=0.3):
    tt = t_(d)
    return (np.sin(2 * np.pi * f * tt) + 0.3 * np.sin(2 * np.pi * f * 4 * tt) * np.exp(-30 * tt)) * env(int(SR * d), 0.001, curve=8)


def perc(kicks=(), snares=(), hats=16, hv=0.18, sv=0.3, kv=0.5, sn=snare, opens=(), shake=False):
    def part(place, beat, bars):
        for bar in range(bars):
            b0 = bar * 4 * beat
            for k in kicks: place(kick() * kv, b0 + k * beat)
            for k in snares: place(sn() * sv, b0 + k * beat)
            for h in range(hats):
                place((shaker() if shake else hat()) * hv * (1.0 if h % 2 else 0.55), b0 + h * beat * 4 / hats)
            for k in opens: place(ohat() * hv * 0.8, b0 + k * beat)
            if bar % 4 == 3:  # сбивка в конце фразы
                for k in range(4): place(sn() * sv * (0.5 + 0.15 * k), b0 + 3 * beat + k * beat / 4)
    return part

def arp(chords, octave, shape, vol, steps=16, seq=(0, 1, 2, 1), cutoff=2600, length=0.9):
    def part(place, beat, bars):
        for bar in range(bars):
            ch = chords[bar % 4][1]
            for k in range(steps):
                f = note(ch[seq[k % len(seq)] % len(ch)] + octave)
                d = beat * 4 / steps * length
                place(pluck(f, d, shape, cutoff) * vol, bar * 4 * beat + k * beat * 4 / steps)
    return part


WORLDS = {
    # мир: (bpm, аккорды как в gen_audio.py, слои напряжения)
    'classic': (120, [(45, [57, 60, 64]), (41, [53, 57, 60]), (48, [60, 64, 67]), (43, [55, 59, 62])],
                lambda ch: [perc(kicks=(0, 1, 2, 3), snares=(1, 3), hats=16, opens=(0.5, 1.5, 2.5, 3.5)),
                            arp(ch, 12, 'saw', 0.13, 16, (0, 2, 1, 2, 0, 2, 1, 0))]),
    'scifi': (96, [(38, [62, 65, 69]), (34, [58, 62, 65]), (41, [60, 65, 69]), (36, [60, 64, 67])],
              lambda ch: [perc(kicks=(0, 1.5, 2.5), snares=(1, 3), hats=16, hv=0.12, sv=0.22),
                          arp(ch, 24, 'tri', 0.11, 16, (0, 1, 2, 1, 2, 0), 4000, 0.7)]),
    'popart': (150, [(48, [60, 64, 67]), (43, [59, 62, 67]), (45, [60, 64, 69]), (41, [60, 65, 69])],
               lambda ch: [perc(kicks=(0, 1, 2, 3), snares=(1, 3), hats=16, sn=clap, sv=0.35, hv=0.2),
                           arp(ch, 24, 'sq', 0.07, 16, (0, 1, 2, 3, 2, 1), 3500, 0.6)]),
    'artdeco': (112, [(38, [53, 57, 60, 65]), (43, [53, 59, 62, 65]), (36, [52, 55, 59, 64]), (45, [55, 61, 64, 67])],
                lambda ch: [perc(kicks=(0, 2), snares=(1, 3), hats=12, hv=0.14, sv=0.2, shake=True),
                            arp(ch, 12, 'tri', 0.12, 8, (0, 1, 2, 3, 2, 1, 0, 3), 3000, 0.8)]),
    'brick': (126, [(41, [65, 69, 72]), (36, [64, 67, 72]), (38, [62, 65, 69]), (34, [62, 65, 70])],
              lambda ch: [perc(kicks=(0, 1, 2, 3), snares=(1, 3), hats=16, sn=clap, sv=0.3, hv=0.16, shake=True),
                          lambda place, beat, bars: [place(marimba(note(ch[bar % 4][1][k % 3] + 12), 0.2) * 0.14,
                                                          bar * 4 * beat + k * beat / 4)
                                                    for bar in range(bars) for k in range(16)]]),
}


# --- Фон миров (8 с, бесшовно) --------------------------------------------------------------
def loopable(x, xf=0.5):
    """Склеить конец с началом кроссфейдом — петля без щелчка."""
    n = int(SR * xf)
    head, body, tail = x[:n], x[n:-n], x[-n:]
    k = np.linspace(0, 1, n)
    return np.concatenate([tail * (1 - k) + head * k, body])

def amb_classic(d=8.5):
    t = t_(d)
    hum = 0.5 * np.sin(2 * np.pi * 50 * t) + 0.25 * np.sin(2 * np.pi * 100 * t) + 0.1 * np.sin(2 * np.pi * 150 * t)
    hum *= 0.8 + 0.2 * np.sin(2 * np.pi * 0.25 * t)
    crack = np.zeros_like(t)
    for _ in range(14):
        i = rng.integers(0, len(t) - 3000)
        crack[i:i + 3000] += hp(noise(3000 / SR), 3000) * env(3000, 0.0005, curve=12) * rng.uniform(0.2, 0.6)
    return hum * 0.5 + crack + lp(noise(d), 400) * 0.25

def amb_scifi(d=8.5):
    t = t_(d)
    drone = sum(np.sin(2 * np.pi * f * t + p) for f, p in [(55, 0), (82.4, 1), (110.3, 2), (164.6, 0.5)])
    drone *= 0.6 + 0.4 * np.sin(2 * np.pi * 0.12 * t)
    shimmer = np.zeros_like(t)
    for k in range(6):
        i = int(SR * (k * 1.4 + 0.3))
        b = bell(note(84 + [0, 3, 7, 10, 12, 7][k]), 1.2) * 0.12
        shimmer[i:i + len(b)] += b[:len(t) - i]
    return drone * 0.25 + shimmer + lp(noise(d), 300) * 0.3

def amb_popart(d=8.5):
    # тихий «город»: фоновый гул, редкие гудки и «поп»-пузыри
    t = t_(d)
    base = lp(noise(d), 500) * 0.5
    pops = np.zeros_like(t)
    for _ in range(9):
        i = rng.integers(0, len(t) - 6000)
        f = rng.uniform(500, 900)
        pops[i:i + 6000] += chirp(f, f * 1.8, 6000 / SR) * env(6000, 0.002, curve=10) * 0.25
    for _ in range(2):
        i = rng.integers(0, len(t) - 20000)
        pops[i:i + 20000] += tone(rng.uniform(300, 420), 20000 / SR, 'sq') * env(20000, 0.01, curve=3) * 0.05
    return base + pops

def amb_artdeco(d=8.0):
    # тиканье часов (тик-так раз в 0.5 с) + тёплый «зал»
    t = t_(d)
    x = lp(noise(d), 250) * 0.35
    for k in range(int(d * 2)):
        i = int(SR * k * 0.5)
        f = 2600 if k % 2 == 0 else 2100
        c = (hp(noise(0.02), 2000) * 0.6 + np.sin(2 * np.pi * f * t_(0.02))) * env(int(SR * 0.02), 0.0005, curve=9)
        x[i:i + len(c)] += c * 0.35
    return x

def amb_brick(d=8.0):
    # цех: гул моторов, шипение, мерный лязг конвейера
    t = t_(d)
    x = (np.sin(2 * np.pi * 60 * t) * 0.3 + (2 * ((t * 90) % 1) - 1) * 0.08) * (0.8 + 0.2 * np.sin(2 * np.pi * 1.0 * t))
    x = lp(x, 600) + hp(noise(d), 5000) * 0.05
    for k in range(4):
        i = int(SR * (k * 2.0 + 0.4))
        c = (np.sin(2 * np.pi * 420 * t_(0.25)) + 0.6 * np.sin(2 * np.pi * 1130 * t_(0.25))) * env(int(SR * 0.25), 0.001, curve=9)
        x[i:i + len(c)] += c * 0.25
    return x

AMB = {'classic': amb_classic, 'scifi': amb_scifi, 'popart': amb_popart, 'artdeco': amb_artdeco, 'brick': amb_brick}


# --- Новые звуки -------------------------------------------------------------------------------
def sfx_all(out):
    # Притяжение: мягкий нарастающий магнитный гул
    d = 0.32; x = (tone(110, d, 'saw') * 0.4 + tone(220, d) * 0.6) * np.sin(np.pi * t_(d) / d) ** 2
    x = lp(x, 1400) * (0.6 + 0.4 * np.sin(2 * np.pi * 18 * t_(d)))
    save_wav(os.path.join(out, 'attract.wav'), x, 0.6)
    # Отталкивание: упругий «пом» вниз + щелчок
    d = 0.2; x = chirp(700, 180, d, 'tri') * env(int(SR * d), 0.001, curve=7)
    x[:500] += hp(noise(500 / SR), 3000) * 0.6
    save_wav(os.path.join(out, 'repel.wav'), x, 0.7)
    # Появление шара: восходящий свип + искры
    d = 0.6; x = chirp(200, 1600, d, 'tri') * np.sin(np.pi * t_(d) / d) ** 1.5 * 0.6
    x += hp(noise(d), 6000) * env(int(SR * d), 0.2, curve=4) * 0.3
    save_wav(os.path.join(out, 'respawn.wav'), x, 0.7)
    # Perfect Run: блестящий мажорный аккорд-колокольчик
    d = 1.4; n = int(SR * d); x = np.zeros(n)
    for i, m in enumerate([72, 76, 79, 84, 88]):
        b = bell(note(m), d - i * 0.06) * (1.0 - i * 0.1)
        o = int(SR * i * 0.06); x[o:o + len(b)] += b[:n - o]
    save_wav(os.path.join(out, 'perfect.wav'), x, 0.75)
    # Обрыв комбо: нисходящий «вау»
    d = 0.35; x = chirp(520, 160, d, 'sq') * env(int(SR * d), 0.002, curve=4)
    save_wav(os.path.join(out, 'combo_break.wav'), lp(x, 1800), 0.5)
    # Пауза / продолжение: два коротких тона вниз / вверх
    for name, (a, b) in {'pause': (880, 587), 'resume': (587, 880)}.items():
        d = 0.08; x = np.concatenate([tone(a, d, 'tri') * env(int(SR * d), 0.002, curve=5),
                                      tone(b, d * 1.4, 'tri') * env(int(SR * d * 1.4), 0.002, curve=5)])
        save_wav(os.path.join(out, name + '.wav'), x, 0.5)


if __name__ == '__main__':
    only = sys.argv[1:] or ['music', 'ambient', 'sfx']
    if 'music' in only:
        for w, (bpm, ch, layers) in WORLDS.items():
            x = render(bpm, 8, layers(ch))
            save_ogg(os.path.join(HERE, 'music', 'drive_%s.ogg' % w), x, 0.6)
            print('drive', w, len(x), 'samples')
    if 'ambient' in only:
        os.makedirs(os.path.join(HERE, 'ambient'), exist_ok=True)
        for w, fn in AMB.items():
            save_ogg(os.path.join(HERE, 'ambient', 'amb_%s.ogg' % w), loopable(fn()), 0.6)
            print('ambient', w)
    if 'sfx' in only:
        sfx_all(os.path.join(HERE, 'sfx'))
        print('sfx ok')
