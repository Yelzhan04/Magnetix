"""Процедурные звуки расширения (бонусы, урон, препятствия, интерфейс). Плейсхолдеры — заменяются звуками дизайнера с теми же именами.
Запуск: python3 gen_sfx2.py sfx"""
import numpy as np, wave, sys, os
SR = 44100
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(11)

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
def tone(f, d, shape='sine'): return chirp(f, f*1.0001, d, shape)
def lp(x, cutoff):
    c = np.broadcast_to(np.asarray(cutoff,float), x.shape); a = 1-np.exp(-2*np.pi*c/SR)
    y = np.zeros_like(x); s = 0.0
    for i in range(len(x)):
        s += a[i]*(x[i]-s); y[i] = s
    return y
def hp(x, c): return x - lp(x, c)
def noise(d): return rng.uniform(-1,1,int(SR*d))
def mix(*parts):
    n = max(len(p[1]) + int(p[0]*SR) for p in parts); out = np.zeros(n)
    for off, x in parts:
        i = int(off*SR); out[i:i+len(x)] += x
    return out
def save(name, x, gain=0.9):
    x = np.asarray(x, float); x = x/(np.max(np.abs(x))+1e-9)*gain
    f = min(len(x), 96); x[-f:] *= np.linspace(1,0,f)
    with wave.open(os.path.join(OUT, name+'.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x*32767).astype('<i2').tobytes())
def note(m): return 440*2**((m-69)/12)

# Монета: два звонких тона вверх
d=0.09; a = tone(note(88), d, 'sq')*0.25 + tone(note(88), d)*env(int(SR*d),0.001,6)
b = tone(note(95), 0.22)*env(int(SR*0.22),0.001,6) + 0.2*tone(note(95), 0.22, 'sq')*env(int(SR*0.22),0.001,9)
save('coin', mix((0, a*env(len(a),0.001,3)), (0.06, b)), 0.6)
# Энергосфера: мягкий восходящий «вжух» с хорусом
d=0.35; n=int(SR*d)
x = (chirp(400, 900, d)+0.6*chirp(404, 910, d)+0.4*chirp(800, 1800, d, 'tri'))*env(n,0.01,4)
save('orb', x, 0.6)
# Кристалл: колокольчики (неровные обертоны)
d=0.9; n=int(SR*d); x=np.zeros(n)
for i,(f,a) in enumerate([(note(91),1),(note(91)*2.76,0.4),(note(98),0.7),(note(98)*2.4,0.25)]):
    x += a*np.sin(2*np.pi*f*t_(d))*env(n,0.001,5+i)
save('crystal', mix((0,x),(0.07,x*0.5)), 0.6)
# Аптечка: мажорное трезвучие вверх
x = mix(*[(i*0.07, tone(note(m),0.3,'tri')*env(int(SR*0.3),0.003,5)) for i,m in enumerate([72,76,79,84])])
save('health', x, 0.6)
# Щит: «вжух» вверх + звон
d=0.5; n=int(SR*d)
x = chirp(200,1200,d,'saw')*env(n,0.02,3)*0.3 + np.sin(2*np.pi*1320*t_(d))*env(n,0.2,4)*0.5
x = lp(x, 3500)
save('shield', x, 0.6)
# Разбитый щит: стеклянный хруст
d=0.45; n=int(SR*d)
x = hp(noise(d),3000)*env(n,0.001,8) + 0.4*np.sin(2*np.pi*2400*t_(d))*env(n,0.001,12)*np.sin(2*np.pi*37*t_(d))
save('shield_break', x, 0.7)
# Урон: глухой удар + скрежет вниз
d=0.35; n=int(SR*d)
x = chirp(300,60,d,'saw')*env(n,0.001,6)*0.6 + lp(noise(d),900)*env(n,0.001,10)
save('damage', x, 0.85)
# Разбитое сердце в HUD
d=0.25; n=int(SR*d)
x = chirp(900,300,d,'tri')*env(n,0.001,7) + 0.4*hp(noise(d),2500)*env(n,0.001,14)
save('heart_break', x, 0.6)
# Взрыв шара
d=1.2; n=int(SR*d); t=t_(d)
x = lp(noise(d), 4000*np.exp(-t*4)+80)*env(n,0.002,4) + chirp(120,30,d)*env(n,0.002,5)*0.9
save('explosion', x, 0.95)
# Победа: фанфара
seq = [(0,72),(0.12,76),(0.24,79),(0.36,84),(0.55,84),(0.62,88),(0.75,91)]
x = mix(*[(o, (tone(note(m),0.45,'saw')*0.3+tone(note(m),0.45))*env(int(SR*0.45),0.005,4)) for o,m in seq])
x = lp(x, 5000)
save('victory', x, 0.7)
# Поражение: нисходящие тоны
seq = [(0,67),(0.22,63),(0.44,60),(0.66,55)]
x = mix(*[(o, tone(note(m),0.5,'tri')*env(int(SR*0.5),0.01,3)) for o,m in seq])
save('game_over', x, 0.6)
# Бонус подобран: арпеджио вверх
x = mix(*[(i*0.05, tone(note(m),0.18,'sq')*0.35*env(int(SR*0.18),0.002,6)) for i,m in enumerate([79,83,86,91,95])])
save('powerup', lp(x, 6000), 0.55)
# Звезда на экране победы
d=0.5; x = (tone(note(96),d)+0.5*tone(note(103),d))*env(int(SR*d),0.001,6)
save('star', x, 0.5)
# Предупреждение лазера: пульсирующий писк
d=0.4; n=int(SR*d); t=t_(d)
x = np.sin(2*np.pi*1600*t)*(0.5+0.5*np.sign(np.sin(2*np.pi*12*t)))*env(n,0.005,2)
save('laser_warn', x, 0.35)
# Лазер включился
d=0.5; n=int(SR*d)
x = (chirp(2000,900,d,'saw')*0.4 + np.sin(2*np.pi*110*t_(d))*0.5)*env(n,0.003,4)
save('laser_on', lp(x,6000), 0.5)
# Электрический разряд
d=0.35; n=int(SR*d); t=t_(d)
buzz = np.sign(np.sin(2*np.pi*60*t))*0.4 + hp(noise(d),1500)*(rng.random(n) > 0.6)
save('zap', buzz*env(n,0.002,5), 0.55)
# Удар пресса
d=0.45; n=int(SR*d)
x = chirp(140,40,d)*env(n,0.001,6) + lp(noise(d),600)*env(n,0.001,12)*0.8 + 0.25*np.sin(2*np.pi*900*t_(d))*env(n,0.001,30)
save('crusher', x, 0.85)
# Лезвия: свист
d=0.3; n=int(SR*d); t=t_(d)
x = lp(noise(d), 2500+1500*np.sin(2*np.pi*14*t))*env(n,0.02,3)
save('blade', x, 0.4)
# Врата открываются
d=0.8; n=int(SR*d)
x = chirp(90,220,d,'saw')*env(n,0.05,2)*0.5 + np.sin(2*np.pi*660*t_(d))*env(n,0.3,4)*0.4
save('gate_open', lp(x,3000), 0.6)
# Рассыпающийся блок
d=0.5; n=int(SR*d)
x = lp(noise(d),1800)*env(n,0.002,5)*(rng.random(n)>0.7) + chirp(200,70,d)*env(n,0.001,8)*0.5
save('crumble', x, 0.6)
# Энергоимпульс
d=0.7; n=int(SR*d); t=t_(d)
x = chirp(80,40,d)*env(n,0.002,4) + lp(noise(d), 3000*np.exp(-t*5)+100)*env(n,0.002,5)*0.6
x = mix((0, x), (0, 0.4*chirp(400,1600,0.25,'tri')*env(int(SR*0.25),0.002,4)))
save('pulse', x, 0.8)
# Ускорение
d=0.5; n=int(SR*d); t=t_(d)
x = lp(noise(d), 300+5000*(t/d))*env(n,0.05,2) + chirp(200,800,d,'saw')*0.2*env(n,0.05,3)
save('speed', x, 0.6)
# Замедление времени: падающий тон
d=0.7; n=int(SR*d)
x = (chirp(900,150,d,'tri')+0.5*chirp(906,152,d,'tri'))*env(n,0.01,2)
save('slowmo', lp(x,2500), 0.55)
# Фазовый сдвиг
d=0.5; n=int(SR*d); t=t_(d)
x = np.sin(2*np.pi*(500+200*np.sin(2*np.pi*9*t))*t)*env(n,0.02,3)
save('phase', x, 0.5)
# Магнит для монет
d=0.45; n=int(SR*d); t=t_(d)
x = np.sin(2*np.pi*220*t)*np.sin(2*np.pi*7*t)*env(n,0.02,2) + 0.4*chirp(300,900,d)*env(n,0.02,4)
save('magnet', x, 0.55)
# Комбо (высота меняется в игре)
d=0.18; x = (tone(note(84),d,'sq')*0.3 + tone(note(91),d))*env(int(SR*d),0.001,6)
save('combo', x, 0.5)
# Near Miss: короткий свист рядом
d=0.25; n=int(SR*d); t=t_(d)
x = lp(noise(d), 1200+5000*np.sin(np.pi*t/d))*np.sin(np.pi*t/d)**2 + 0.3*chirp(1800,2600,d)*env(n,0.01,6)
save('near_miss', x, 0.55)
# Сирена события
d=0.9; n=int(SR*d); t=t_(d)
x = np.sin(2*np.pi*(600+300*np.sin(2*np.pi*2.2*t))*t)*env(n,0.05,1.5)*0.6
save('alarm', x, 0.45)
# Открыть меню / пауза
d=0.12; x = (tone(note(79),d)+0.5*tone(note(86),d))*env(int(SR*d),0.002,5)
save('ui_open', x, 0.45)
