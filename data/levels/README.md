# Уровни Magnetix

У каждой из пяти трасс свои уровни. Список — в `index.json`:

```json
{ "styles": { "classic": [ {"id": "classic_01", "file": "classic_01.json", "title": "Неоновый старт"} ] } }
```

`id` — ключ прогресса в сохранении (звёзды, рекорд, открытие следующего уровня).
Уровень открывается, когда пройден предыдущий уровень той же трассы.

Оси: `x` поперёк трассы (стены коридора x = 0…40 и 680…720, шар у левой стены — x = 64,
у правой — x = 656), `y` вниз; шар летит вверх (`forward: [0, -1]`).

## Формат 2 — уровень из блоков (основной)

```json
{
  "version": 2,
  "level_id": "classic_01",
  "title": "Неоновый старт",
  "style": "classic",
  "player": {"start": [360, 0], "forward": [0, -1], "speed": 320, "starting_polarity": "N"},
  "blocks": [
    {"block": "start_runway"},
    {"block": "spikes_alternate", "mirror": true},
    {"block": "coin_arc_bonus", "params": {"bonus": "health"}},
    {"block": "orb_gate", "swap": true},
    {"block": "event_zone", "events": [{"type": "coin_rush", "from": 150, "to": 1850}]}
  ],
  "events": []
}
```

- Блоки идут друг за другом в порядке списка. Финиш и финишная прямая ставятся автоматически
  через 200 px после последнего блока.
- `mirror` — отразить блок слева направо; `swap` — поменять цвета стен (синие ↔ красные).
- `params` — подставляются в блок вместо значений вида `"$имя"`.
- `events` у блока — событие на отрезке этого блока (`from`/`to` от начала блока, по умолчанию — весь блок).
  `events` уровня — то же, но `from`/`to` от старта уровня.
  Типы: `energy_storm`, `magnetic_chaos`, `laser_rush`, `coin_rush`, `gravity_shift`.

## Блоки (`data/blocks/*.json`)

```json
{
  "length": 1500,
  "params": {"len": 220},
  "walls":   [ {"side": "L", "type": "blue", "from": 0, "to": 1500},
               {"side": "L", "type": "blue", "from": 200, "to": 480, "crumble": true, "delay": 0.5, "respawn": 3.0} ],
  "objects": [ {"type": "spikes", "pos": [40, 420], "size": ["$len", 34], "rotation": 90} ]
}
```

Координаты в блоке: `[x, d]`, где `d` — расстояние вперёд от начала блока.

| type | что это | основные поля |
|---|---|---|
| `blue` / `red` / `neutral` | магнитная поверхность | `size`, `rotation`, `strength` |
| `crumble` | исчезающий блок (трескается после касания) | `pole`, `size`, `delay`, `respawn` |
| `spikes` | шипы (−1 HP). `rotation: 90` — на левой стене, `-90` — на правой | `size: [длина, высота]` |
| `laser` | A) вращающийся лазер | `length`, `arms`, `speed`, `accel`, `max_speed`, `off`, `warn`, `on`, `angle`, `dir` |
| `electric` | B) электрическая стена | `width`, `angle`, `off`, `warn`, `on` |
| `crusher` | C) пресс | `sides` (`left`/`right`/`both`), `height`, `period`, `close_gap`, `open_gap` |
| `blades` | D) вращающиеся лезвия | `radius`, `blades`, `speed`, `dir`, `move_amp`, `move_period` |
| `trap` | E) магнитная ловушка | `range`, `strength`, `off`, `warn`, `on` |
| `platform` | F) движущаяся платформа | `size`, `pole`, `axis` (`x`/`y`), `amp`, `period`, `phase` |
| `spike_wall` | G) шипованная стена (смертельно) | `size`, `facing`, `axis`, `amp`, `period` |
| `gate` | I) энерговорота | `need` (сколько энергосфер), `width` |
| `tunnel` | J) гравитационный тоннель | `length` |
| `plaser` | полярный луч: свой цвет безопасен, цвет меняется по кругу | `pole`, `cycle`, `sweep`, `sweep_period` |
| `drone` | дрон-охотник: смена полюса сбивает прицел | `length` |
| `echo` | эхо-мина: взрывается, если сменить полюс внутри круга | `radius` |
| `heat` | горячая стена: после `limit` секунд выходят шипы | `side`, `length`, `limit` |
| `letter` | падающая буква: своя отскакивает, чужая остаётся | `pole`, `trigger`, `warn` |
| `bumper` | бампер: толкает к стене своего полюса, не ранит | `left`, `radius`, `power` |
| `scales` | весы: полюс шара опускает чашу со своей буквой | `left` (буква левой чаши) |
| `hand` | стрелка часов: ходит скачками по 8 делениям | `length`, `step`, `dir`, `at` |
| `sorter` | лента с ящиками N/S: свой слетает, чужой ранит | `length`, `speed`, `trigger`, `crates` (`[расстояние, L/R/B, полюс]`) |
| `ladle` | ковш: заливает полосу после предупреждения | `length`, `trigger`, `warn` |
| `coin` / `orb` / `crystal` | монета / энергосфера / редкий кристалл | `pos` |
| `coins` | группа монет | `shape` (`line`/`arc`/`zigzag`), `from`, `to`, `count`, `center`, `radius`, `from_deg`, `to_deg`, `waves` |
| `powerup` | бонус | `kind`: `health`, `shield`, `magnet`, `speed`, `slowmo`, `double`, `phase`, `pulse` |

У всех препятствий есть `phase` (сдвиг цикла, с), `lethal` (мгновенное поражение), `reason` (текст причины).

## Формат 1 (старый, поддерживается)

```json
{
  "version": 1, "level_id": 1, "name": "Название",
  "player": { "start": [360, 0], "forward": [0, -1], "speed": 320, "starting_polarity": "N" },
  "surfaces": [ { "type": "blue|red|neutral", "pos": [x, y], "size": [w, h], "rotation": 0, "strength": 1.0 } ],
  "hazards":  [ { "type": "spikes", "pos": [x, y], "size": [length, height], "rotation": 90 } ],
  "finish":   { "pos": [x, y], "size": [w, h] }
}
```

## Проверка

- Ошибки формата выводятся в консоль Godot с указанием поля; уровень не запускается.
- `godot --headless --path . -- --test` — автотесты (формат и сборка всех уровней и блоков, покрытие).
- `godot --headless --path . --fixed-fps 60 -- --autoplay --style=classic --level-index=1` — бот проходит уровень
  и печатает итог (`AUTOPLAY: FINISHED ...` / `DIED ...`).
