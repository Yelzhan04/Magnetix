extends Node
## Пак графики для Figma: всё, что игра рисует кодом, — в SVG, по каждому миру.
## Запуск (нужен экран, не headless — 3D-картинки снимаются с экрана):
##   godot --path . --resolution 720x1280 -- --qa-save --export-art=/путь/к/папке
## Рисунки получаются тем же кодом, что рисует игру (через SvgPen), поэтому совпадают с игрой.
## Состав пака и правила имён — в README.md пака (пишется здесь же, _write_readme).

const WORLDS := ["classic", "scifi", "popart", "artdeco", "brick"]
const ICONS := ["heart", "heart_empty", "coin", "orb", "crystal", "gem", "star", "star_empty", "pause", "back",
	"lock", "check", "gear", "ball", "bolt", "fire", "flag", "crown", "shield",
	"health", "magnet", "speed", "slowmo", "double", "phase", "pulse"]
const POWERUPS := ["health", "shield", "magnet", "speed", "slowmo", "double", "phase", "pulse"]
const POWERUP_NAMES := {"health": "Аптечка", "shield": "Щит", "magnet": "Магнит", "speed": "Ускорение",
	"slowmo": "Замедление", "double": "Двойные очки", "phase": "Призрак", "pulse": "Импульс"}

const SHEET_W := 2200.0
const PAD := 64.0
const GAP := 36.0
const SCREEN := Vector2(720, 1280)

var out := ""
var st: TrackStyle
var th: Theme3D
var _dir := ""
var _sheet: SvgPen
var _cursor := Vector2.ZERO
var _row_h := 0.0
var _cap_col := Color.WHITE
var _stage: CanvasLayer
var _stage_root: Control
var _screens: SvgPen
var _screens_x := 0.0
var _game_img: Image
var _files := {}          # мир → [[путь, ш, в, описание]]
var _t := 0.6             # «момент времени» для анимированных рисунков
## true — то, что снимается сейчас, общее для всех миров (главное меню, магазин) и пишется в common/.
var _common := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--export-art="):
			out = a.trim_prefix("--export-art=")
	_run.call_deferred()


func _run() -> void:
	_stage = CanvasLayer.new()
	_stage.layer = 90
	get_tree().root.add_child(_stage)
	_stage_root = Control.new()
	_stage_root.size = SCREEN
	_stage_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_stage_root)
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--art-world="):   # QA: только один мир (быстрее)
			only = a.trim_prefix("--art-world=")
	for id in WORLDS:
		if only != "" and id != only:
			continue
		await _export_world(id)
	if only == "" or "--art-common" in OS.get_cmdline_user_args():
		await _export_common()
	_write_readme()
	print("ART: DONE %s" % out)
	get_tree().quit()


# --- Мир -------------------------------------------------------------------------------------

func _export_world(id: String) -> void:
	GameManager.select_style(id)
	st = TrackStyles.current()
	th = Theme3D.new(st)
	_dir = out.path_join(id)
	_files[id] = []
	_sheet = SvgPen.new()
	_cursor = Vector2(PAD, PAD)
	_row_h = 0.0
	var bg := _sheet_bg()
	_cap_col = Color(1, 1, 1, 0.8) if bg.get_luminance() < 0.5 else Color(0.05, 0.05, 0.1, 0.85)
	_sheet.caption("Magnetix · мир «%s» (%s) — пак графики" % [st.title, id], Vector2(PAD, PAD + 30), 40, _cap_col)
	_sheet.caption("Каждый элемент — отдельный файл в папке %s/ (имя под рисунком). Цвета и шрифты — в palette.svg." % id,
			Vector2(PAD, PAD + 66), 20, Color(_cap_col, 0.6))
	_cursor.y += 90

	_section("Палитра и шрифты — palette.svg")
	_asset("palette.svg", Vector2(1320, 560), _draw_palette, "palette.svg")

	_section("Значки — icons/ (128×128, цвета как в игре)")
	for kind in ICONS:
		var c := _icon_color(kind)
		var k: String = kind
		_asset("icons/icon_%s.svg" % k, Vector2(128, 128), func(ci) -> void:
			UIKit.draw_icon(ci, k, Rect2(0, 0, 128, 128), c), "icon_%s" % k)

	_section("Предметы — items/ (монета, сфера, кристалл; бонусы в корпусе мира, 160×160)")
	_asset("items/coin.svg", Vector2(128, 128), func(ci) -> void: _item(ci, "coin", Color("ffc535")), "coin")
	_asset("items/orb.svg", Vector2(128, 128), func(ci) -> void: _item(ci, "orb", th.c_special), "orb")
	_asset("items/crystal.svg", Vector2(128, 128), func(ci) -> void: _item(ci, "crystal", Color("6ffcff")), "crystal")
	for sub in POWERUPS:
		var s: String = sub
		_asset("items/powerup_%s.svg" % s, Vector2(160, 160), func(ci) -> void: _powerup(ci, s, Vector2(80, 80), 160.0),
				"powerup_%s (%s)" % [s, POWERUP_NAMES[s]])

	_section("Персонаж и трасса — characters/, track/ (2D-вид мира: превью карточек, справочник для 3D)")
	for p in [Magnetism.Pole.BLUE, Magnetism.Pole.RED]:
		var pole: int = p
		var letter := Magnetism.pole_letter(pole)
		_asset("characters/ball_%s.svg" % letter, Vector2(128, 128), func(ci) -> void:
			st.set_frame(ci, Transform2D(0.0, Vector2(64, 64)))
			st.draw_ball(ci, 44.0, st.pole_color(pole), letter, _t, Transform2D.IDENTITY)
			st.set_frame(ci, Transform2D.IDENTITY), "ball_%s" % letter)
	for p in [Magnetism.Pole.BLUE, Magnetism.Pole.RED]:
		var pole2: int = p
		var l2 := Magnetism.pole_letter(pole2)
		_asset("track/wall_%s.svg" % l2, Vector2(80, 480), func(ci) -> void:
			st.set_frame(ci, Transform2D(0.0, Vector2(40, 240)))
			st.draw_surface(ci, Vector2(40, 440), 0.0, pole2, 1.0, 0.0, _t)
			st.set_frame(ci, Transform2D.IDENTITY), "wall_%s" % l2)
	_asset("track/wall_neutral.svg", Vector2(80, 480), func(ci) -> void:
		st.set_frame(ci, Transform2D(0.0, Vector2(40, 240)))
		st.draw_surface(ci, Vector2(40, 440), 0.0, Magnetism.Pole.NEUTRAL, 0.0, 0.0, _t)
		st.set_frame(ci, Transform2D.IDENTITY), "wall_neutral")
	_asset("track/spikes.svg", Vector2(220, 80), func(ci) -> void:
		st.set_frame(ci, Transform2D(0.0, Vector2(110, 70)))
		st.draw_spikes(ci, Vector2(200, 50), 30.0, _t)
		st.set_frame(ci, Transform2D.IDENTITY), "spikes")
	_asset("track/finish.svg", Vector2(600, 160), func(ci) -> void:
		st.set_frame(ci, Transform2D(0.0, Vector2(300, 120)))
		st.draw_finish(ci, Vector2(560, 40), _t)
		st.set_frame(ci, Transform2D.IDENTITY), "finish")
	_asset("track/track_preview.svg", Vector2(320, 140), func(ci) -> void:
		st.draw_preview(ci, Rect2(0, 0, 320, 140), _t)
		st.set_frame(ci, Transform2D.IDENTITY), "track_preview (карточка мира)")
	_asset("track/world_bg.svg", Vector2(360, 640), func(ci) -> void:
		_sky_rect(ci, Rect2(0, 0, 360, 640))
		st.set_frame(ci, Transform2D(0.0, Vector2(0.5, 0.5), 0.0, Vector2.ZERO))
		st.draw_world_bg(ci, Vector2(360, 640), Vector2(360, 640), _t)
		st.set_frame(ci, Transform2D.IDENTITY), "world_bg (небо, сетка, пыль; 1:2)")

	_section("Эффекты — effects/ (свечения — радиальные градиенты)")
	_asset("effects/glow.svg", Vector2(160, 160), func(ci) -> void:
		ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(0, 0, 160, 160), false, Color(st.color_blue, 0.9)), "glow")
	_asset("effects/band.svg", Vector2(320, 80), func(ci) -> void:
		ci.draw_texture_rect(Magnetism.band_texture(), Rect2(0, 0, 320, 80), false, Color(st.color_blue, 0.9)), "band")
	for p in [Magnetism.Pole.BLUE, Magnetism.Pole.RED]:
		var pole3: int = p
		var l3 := Magnetism.pole_letter(pole3)
		_asset("effects/ball_glow_%s.svg" % l3, Vector2(240, 240), func(ci) -> void:
			st.set_frame(ci, Transform2D(0.0, Vector2(120, 120)))
			st.draw_ball_fx(ci, 26.0, st.pole_color(pole3), _t)
			st.draw_ball(ci, 26.0, st.pole_color(pole3), l3, _t, Transform2D.IDENTITY)
			st.set_frame(ci, Transform2D.IDENTITY), "ball_glow_%s" % l3)
	_asset("effects/wall_glow_N.svg", Vector2(160, 480), func(ci) -> void:
		st.set_frame(ci, Transform2D(0.0, Vector2(80, 240)))
		st.draw_surface(ci, Vector2(40, 440), 0.0, Magnetism.Pole.BLUE, 1.0, 0.6, _t)
		st.draw_surface_overlay(ci, Vector2(40, 440), Magnetism.Pole.BLUE, 1.0, 0.6, _t)
		st.draw_surface_fx(ci, Vector2(40, 440), Magnetism.Pole.BLUE, 1.0, 0.6, _t)
		st.set_frame(ci, Transform2D.IDENTITY), "wall_glow_N (стена тянет)")
	_asset("effects/spikes_glow.svg", Vector2(220, 100), func(ci) -> void:
		st.set_frame(ci, Transform2D(0.0, Vector2(110, 85)))
		st.draw_spikes(ci, Vector2(200, 50), 30.0, _t)
		st.draw_spikes_fx(ci, Vector2(200, 50), 30.0, _t)
		st.set_frame(ci, Transform2D.IDENTITY), "spikes_glow")
	_asset("effects/switch_ring.svg", Vector2(200, 200), func(ci) -> void:
		st.set_frame(ci, Transform2D(0.0, Vector2(100, 100)))
		st.draw_switch_ring(ci, 24.0, st.color_blue, 0.45, 0.9)
		st.draw_switch_ring(ci, 24.0, st.color_blue, 0.15, 0.6)
		st.set_frame(ci, Transform2D.IDENTITY), "switch_ring (переключение)")
	_asset("effects/field_mote.svg", Vector2(64, 64), func(ci) -> void:
		st.draw_field_mote(ci, Vector2(32, 32), st.color_blue, 1.0), "field_mote")
	_asset("effects/comic_burst.svg", Vector2(320, 200), func(ci) -> void:
		var cb := GameHUD.ComicBurst.new()
		cb.text = "WOW!"
		cb.size = Vector2(320, 200)
		cb._paint(ci)
		cb.free(), "comic_burst (слово-взрыв)")

	_section("Интерфейс — ui/ (кнопки, панели, HUD)")
	await _export_ui()

	_section("Карточки и плитки — ui/card_*, ui/skin_tile* (сняты с экранов игры)")
	_screens = SvgPen.new()
	_screens_x = PAD
	await _export_screens()
	_save_sheet()
	_screens.save(_dir.path_join("%s_screens.svg" % id), _screens_x, SCREEN.y + PAD * 2 + 40, _sheet_bg())
	_add("%s_screens.svg" % id, Vector2(_screens_x, SCREEN.y + PAD * 2 + 40), "все экраны мира на одном листе")


func _sheet_bg() -> Color:
	return st.sky_top.lerp(st.sky_bottom, 0.5).darkened(0.1) if st.sky_mode == 0 else st.sky_bottom.lerp(Color(0.5, 0.5, 0.5), 0.15)


func _icon_color(kind: String) -> Color:
	match kind:
		"heart", "heart_empty":
			return Color("ff3b5c")
		"coin":
			return Color("ffc535")
		"orb":
			return Color("b45cff")
		"crystal", "gem":
			return Color("6ffcff")
		"star", "star_empty", "flag":
			return Color("ffd34d")
		"fire":
			return Color("ff8a3d")
		"check":
			return Color("2bd96b")
		"bolt":
			return st.ui_accent
		"shield", "health", "magnet", "speed", "slowmo", "double", "phase", "pulse":
			return CollectibleManager.powerup_color(th, kind)
	return st.ui_text


# --- Лист мира: раскладка ------------------------------------------------------------------

func _section(title: String) -> void:
	_newline()
	_cursor.y += 20
	_sheet.base = Transform2D.IDENTITY
	_sheet.clear_transform()
	_sheet.caption(title, Vector2(PAD, _cursor.y + 30), 28, _cap_col)
	_sheet.draw_line(Vector2(PAD, _cursor.y + 46), Vector2(SHEET_W - PAD, _cursor.y + 46), Color(_cap_col, 0.25), 2.0)
	_cursor.y += 72


func _newline() -> void:
	if _cursor.x > PAD:
		_cursor = Vector2(PAD, _cursor.y + _row_h + GAP)
	_row_h = 0.0


## Место на листе под рисунок размера sz с подписью cap (подпись: имя файла и, во 2-й строке, пояснение).
func _slot(sz: Vector2, cap: String = "") -> Vector2:
	var w := maxf(sz.x, _cap_width(cap))
	if _cursor.x + w > SHEET_W - PAD and _cursor.x > PAD:
		_newline()
	var p := _cursor
	_cursor.x += w + GAP
	_row_h = maxf(_row_h, sz.y + 56)
	return p


static func _cap_lines(text: String) -> PackedStringArray:
	var i := text.find(" (")
	if i < 0:
		return PackedStringArray([text])
	return PackedStringArray([text.substr(0, i), text.substr(i + 1)])


static func _cap_width(text: String) -> float:
	var w := 0.0
	for l in _cap_lines(text):
		w = maxf(w, l.length() * 7.8)
	return w


func _caption(text: String, p: Vector2, sz: Vector2) -> void:
	_sheet.base = Transform2D.IDENTITY
	_sheet.clear_transform()
	_sheet.opacity = 1.0
	_sheet.draw_rect(Rect2(p, sz), Color(_cap_col, 0.18), false, 1.0)
	var lines := _cap_lines(text)
	for i in lines.size():
		_sheet.caption(lines[i], p + Vector2(0, sz.y + 22 + i * 19), 15, Color(_cap_col, 0.7 if i == 0 else 0.5))


## Один рисунок: свой файл + копия на общем листе мира.
func _asset(rel: String, sz: Vector2, draw: Callable, cap: String) -> void:
	var pen := SvgPen.new()
	pen.begin(rel.get_file().get_basename(), Rect2(Vector2.ZERO, sz))
	draw.call(pen)
	pen.clear_transform()
	pen.end()
	pen.save(_dir.path_join(rel), sz.x, sz.y)
	_add(rel, sz, cap)
	var p := _slot(sz, cap)
	_sheet.base = Transform2D(0.0, p)
	_sheet.clear_transform()
	_sheet.begin(rel.get_file().get_basename(), Rect2(Vector2.ZERO, sz))
	draw.call(_sheet)
	_sheet.clear_transform()
	_sheet.end()
	_caption(cap, p, sz)


## Узел интерфейса (как он выглядит в игре): свой файл + копия на листе.
func _ui(rel: String, node: Control, cap: String) -> void:
	var sz := node.size
	var inv := node.get_global_transform().affine_inverse()
	var pen := SvgPen.new()
	pen.root_xf = inv
	pen.capture(node)
	pen.save(_out_dir().path_join(rel), sz.x, sz.y)
	_add(rel, sz, cap)
	if _common:
		cap = "common/" + cap
	var p := _slot(sz, cap)
	_sheet.root_xf = Transform2D(0.0, p) * inv
	_sheet.capture(node)
	_sheet.root_xf = Transform2D.IDENTITY
	_caption(cap, p, sz)


func _out_dir() -> String:
	return out.path_join("common") if _common else _dir


func _add(rel: String, sz: Vector2, desc: String) -> void:
	var w := "common" if _common else (_dir.get_file() if _dir != "" else "common")
	if not _files.has(w):
		_files[w] = []
	_files[w].append([rel, int(sz.x), int(sz.y), desc])


func _save_sheet() -> void:
	_newline()
	var h := _cursor.y + PAD
	var id := _dir.get_file()
	_sheet.save(_dir.path_join("%s_sheet.svg" % id), SHEET_W, h, _sheet_bg())
	_add("%s_sheet.svg" % id, Vector2(SHEET_W, h), "общий лист мира: всё выше на одном холсте")


# --- Рисунки, которых в игре нет в 2D (бонусы, предметы, палитра) -----------------------------

func _draw_palette(ci) -> void:
	var rows := [
		["N — синий полюс", st.color_blue], ["S — красный полюс", st.color_red], ["Нейтраль", st.color_neutral],
		["Опасность (2D)", st.color_hazard], ["Чернила (буквы)", st.ink], ["Небо верх", st.sky_top],
		["Небо низ", st.sky_bottom], ["Дымка A", st.haze_a], ["Дымка B", st.haze_b],
		["Фон панели", st.ui_bg], ["Рамка панели", st.ui_border], ["Текст", st.ui_text],
		["Заголовок", st.ui_title], ["Акцент", st.ui_accent], ["Контур текста", st.ui_outline],
		["Особая энергия", th.c_special], ["Золото (монеты)", th.c_gold], ["Зелёный (здоровье)", th.c_green],
		["Металл 3D", th.c_metal], ["Отделка 3D", th.c_trim], ["Опасность 3D", th.c_hazard],
	]
	var f := st.font(700)
	var psb := UIKit.panel_style()
	psb.bg_color = Color(psb.bg_color, maxf(psb.bg_color.a, 0.96))   # непрозрачная подложка — подписи читаются на любом фоне
	var tc := Color(0.06, 0.06, 0.1) if psb.bg_color.get_luminance() > 0.5 else Color(1, 1, 1)
	ci.draw_style_box(psb, Rect2(0, 0, 1320, 560))
	for i in rows.size():
		var col := i % 7
		var row := i / 7
		var p := Vector2(24 + col * 184, 24 + row * 130)
		var c: Color = rows[i][1]
		ci.draw_rect(Rect2(p, Vector2(168, 64)), Color(c, 1.0))
		if c.a < 0.99:
			ci.draw_rect(Rect2(p + Vector2(84, 0), Vector2(84, 64)), c)
		ci.draw_rect(Rect2(p, Vector2(168, 64)), Color(tc, 0.25), false, 1.0)
		ci.draw_string(f, p + Vector2(0, 86), str(rows[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, tc)
		var hx := "#" + c.to_html(c.a < 0.99).to_upper()
		ci.draw_string(f, p + Vector2(0, 108), hx, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(tc, 0.65))
	var info := SvgPen.font_info(st.font(400))
	var y := 430.0
	ci.draw_string(f, Vector2(24, y), "Шрифт мира: %s (Google Fonts, OFL)" % info[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(tc, 0.7))
	var x := 24.0
	for wgt in [400, 700, 900]:
		var fw := st.font(wgt)
		var txt := "Magnetix %d" % wgt
		var fs := int(40 * st.font_size_scale)
		ci.draw_string(fw, Vector2(x, y + 60), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, st.ui_title if wgt == 900 else tc)
		x += fw.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 48
	ci.draw_string(f, Vector2(24, y + 104), "Выбери трассу · ИГРАТЬ · 0123456789", HORIZONTAL_ALIGNMENT_LEFT, -1, int(26 * st.font_size_scale), tc)


func _radial(stops: Array) -> GradientTexture2D:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for s in stops:
		offs.append(s[0])
		cols.append(s[1])
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


func _sky_rect(ci, r: Rect2) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([st.sky_top, st.sky_bottom])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = Vector2(0.5, 0.0)
	t.fill_to = Vector2(0.5, 1.0)
	ci.draw_texture_rect(t, r, false)


func _item(ci, kind: String, c: Color) -> void:
	if kind != "coin":
		ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(0, 0, 128, 128), false, Color(c, 0.55))
	UIKit.draw_icon(ci, kind, Rect2(24, 24, 80, 80), c)


static func _poly_circle(ctr: Vector2, r: float, n: int, rot: float = 0.0, sy: float = 1.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := rot + TAU * i / n
		pts.append(ctr + Vector2(cos(a), sin(a) * sy) * r)
	return pts


static func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.duplicate()
	q.append(p[0])
	return q


## Бонус в корпусе мира (как 3D-корпус из CollectibleManager, но плоский) + знак бонуса.
func _powerup(ci, sub: String, ctr: Vector2, s: float) -> void:
	var c := CollectibleManager.powerup_color(th, sub)
	var ink := Color(0.06, 0.04, 0.1)
	var glyph_c := c.lightened(0.35)
	var glyph_s := s * 0.5
	match th.kind:
		"space":
			ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(ctr - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(c, 0.7))
			var bub := _radial([[0.0, Color(c, 0.06)], [0.7, Color(c, 0.18)], [0.97, Color(c, 0.75)], [1.0, Color(c, 0.0)]])
			ci.draw_texture_rect(bub, Rect2(ctr - Vector2(s, s) * 0.36, Vector2(s, s) * 0.72), false)
			ci.draw_arc(ctr, s * 0.355, 0.0, TAU, 48, Color(c.lightened(0.4), 0.8), maxf(1.5, s * 0.012), true)
			ci.draw_circle(ctr + Vector2(-s * 0.13, -s * 0.15), s * 0.06, Color(1, 1, 1, 0.45))
			ci.draw_arc(ctr, s * 0.43, 0.0, TAU, 64, Color(c, 0.25), maxf(1.0, s * 0.008), true)
			for k in 3:
				var a := -PI * 0.5 + TAU * k / 3.0 + 0.4
				var p := ctr + Vector2(cos(a), sin(a) * 0.62) * s * 0.43
				ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(p - Vector2(s, s) * 0.08, Vector2(s, s) * 0.16), false, Color(c, 0.8))
				ci.draw_circle(p, s * 0.035, c.lightened(0.45))
		"toon":
			var outer := PackedVector2Array()
			var inner := PackedVector2Array()
			for i in 24:
				var a := -PI * 0.5 + TAU * i / 24.0
				outer.append(ctr + Vector2(cos(a), sin(a)) * s * (0.48 if i % 2 == 0 else 0.33))
				inner.append(ctr + Vector2(cos(a), sin(a)) * s * (0.42 if i % 2 == 0 else 0.285))
			ci.draw_colored_polygon(outer, ink)
			ci.draw_colored_polygon(inner, Color("fff27a"))
			ci.draw_circle(ctr, s * 0.25, ink)
			ci.draw_circle(ctr, s * 0.21, c)
			ci.draw_circle(ctr + Vector2(-s * 0.08, -s * 0.09), s * 0.04, Color(1, 1, 1, 0.8))
			glyph_c = ink
			glyph_s = s * 0.4
		"deco":
			ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(ctr - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(th.c_gold, 0.45))
			var gear := PackedVector2Array()
			var teeth := 12
			for i in teeth:
				var a0 := TAU * i / teeth
				var step := TAU / teeth
				gear.append(ctr + Vector2(cos(a0), sin(a0)) * s * 0.34)
				gear.append(ctr + Vector2(cos(a0 + step * 0.18), sin(a0 + step * 0.18)) * s * 0.43)
				gear.append(ctr + Vector2(cos(a0 + step * 0.5), sin(a0 + step * 0.5)) * s * 0.43)
				gear.append(ctr + Vector2(cos(a0 + step * 0.68), sin(a0 + step * 0.68)) * s * 0.34)
			ci.draw_colored_polygon(gear, th.c_gold)
			ci.draw_polyline(_closed(gear), th.c_gold.darkened(0.35), maxf(1.5, s * 0.012), true)
			ci.draw_circle(ctr, s * 0.3, Color(0.04, 0.035, 0.03))
			ci.draw_arc(ctr, s * 0.3, 0.0, TAU, 48, th.c_gold.lightened(0.2), maxf(1.5, s * 0.015), true)
			ci.draw_arc(ctr, s * 0.25, 0.0, TAU, 48, c, maxf(2.0, s * 0.025), true)
			for i in 8:
				var a := TAU * i / 8.0 + PI / 8.0
				ci.draw_line(ctr + Vector2(cos(a), sin(a)) * s * 0.255, ctr + Vector2(cos(a), sin(a)) * s * 0.29, Color(th.c_gold, 0.7), maxf(1.0, s * 0.008))
			glyph_s = s * 0.42
		"plastic":
			var body := Rect2(ctr - Vector2(s, s) * 0.36, Vector2(s, s) * 0.72)
			ci.draw_rect(Rect2(body.position + Vector2(0, s * 0.03), body.size), Color(0, 0, 0, 0.35))
			ci.draw_rect(body, Color(0.24, 0.26, 0.3))
			ci.draw_rect(body.grow(-s * 0.04), Color("f7c613"), false, s * 0.07)
			for k in 4:
				var x0 := body.position.x + s * 0.02 + k * s * 0.18
				ci.draw_line(Vector2(x0, body.end.y - s * 0.075), Vector2(x0 + s * 0.06, body.end.y - s * 0.005), ink, s * 0.03)
			ci.draw_rect(body.grow(-s * 0.1), Color(0.18, 0.2, 0.23))
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var bp := ctr + Vector2(sx, sy) * s * 0.29
					ci.draw_circle(bp, s * 0.04, Color(0.7, 0.72, 0.76))
					ci.draw_line(bp - Vector2(s * 0.025, 0), bp + Vector2(s * 0.025, 0), Color(0.3, 0.32, 0.36), maxf(1.0, s * 0.01))
			var lamp := Rect2(ctr + Vector2(-s * 0.12, -s * 0.43), Vector2(s * 0.24, s * 0.07))
			ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(lamp.get_center() - Vector2(s, s) * 0.18, Vector2(s, s) * 0.36), false, Color(c, 0.8))
			ci.draw_rect(lamp, c)
			glyph_s = s * 0.44
		_:
			ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(ctr - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(c, 0.7))
			var hexp := _poly_circle(ctr, s * 0.34, 6, PI / 6.0)
			var cols := PackedColorArray()
			for i in 6:
				cols.append(c.darkened(0.45) if hexp[i].y < ctr.y else c.darkened(0.72))
			ci.draw_polygon(hexp, cols)
			ci.draw_polyline(_closed(hexp), c, maxf(2.0, s * 0.03), true)
			ci.draw_polyline(_closed(_poly_circle(ctr, s * 0.46, 48, 0.0, 0.32)), Color(c.lightened(0.2), 0.85), maxf(1.5, s * 0.014), true)
	if sub == "shield":
		UIKit.draw_icon(ci, "shield", Rect2(ctr - Vector2(glyph_s, glyph_s) * 0.42, Vector2(glyph_s, glyph_s) * 0.84), glyph_c)
	else:
		UIKit.bonus_glyph(ci, sub, ctr, glyph_s, glyph_c)


# --- Интерфейс ------------------------------------------------------------------------------

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true).timeout


func _clear_stage() -> void:
	for ch in _stage_root.get_children():
		ch.queue_free()
	await _frames(2)


func _add_stage(c: Control, pos: Vector2, sz: Vector2 = Vector2.ZERO) -> Control:
	_stage_root.add_child(c)
	c.position = pos
	if sz != Vector2.ZERO:
		c.size = sz
	return c


func _export_ui() -> void:
	await _clear_stage()
	var btn := _add_stage(UIKit.button("ИГРАТЬ", 34), Vector2(20, 20), Vector2(420, 96))
	var acc := _add_stage(UIKit.button("ДАЛЕЕ", 34, true), Vector2(20, 140), Vector2(420, 96))
	var dis := UIKit.button("НЕДОСТУПНО", 34)
	dis.disabled = true
	_add_stage(dis, Vector2(20, 260), Vector2(420, 96))
	var ib := _add_stage(UIKit.icon_button("back"), Vector2(480, 20), Vector2(84, 84))
	var ib2 := _add_stage(UIKit.icon_button("gear", 76), Vector2(580, 20), Vector2(76, 76))
	var ib3 := _add_stage(UIKit.icon_button("ball", 76), Vector2(480, 140), Vector2(76, 76))
	UIKit.add_badge(ib3)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style())
	_add_stage(panel, Vector2(20, 380), Vector2(440, 240))
	var cpanel := PanelContainer.new()
	cpanel.add_theme_stylebox_override("panel", UIKit.panel_style(st.ui_accent, 34, maxf(st.ui_bg.a, 0.92)))
	_add_stage(cpanel, Vector2(20, 660), Vector2(440, 240))
	var bar_holder := VBoxContainer.new()
	_add_stage(bar_holder, Vector2(0, 940), Vector2(680, 84))
	UIKit.top_bar(bar_holder, "Заголовок", func() -> void: pass)
	var cc := _add_stage(UIKit.CoinCounter.new(32), Vector2(480, 260), Vector2(160, 48))
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 6)
	texts.add_child(UIKit.label("Заголовок экрана", 52, 900, st.ui_title))
	texts.add_child(UIKit.label("Обычный текст и кнопки", 30, 700))
	texts.add_child(UIKit.label("Подпись, подсказка", 22, 600, Color(st.ui_text, 0.7)))
	texts.add_child(UIKit.label("+10", 40, 900, Color("ffd34d")))
	texts.add_child(UIKit.label("КОМБО x3", 40, 900, Color("ffe14d")))
	_add_stage(texts, Vector2(20, 1040))
	var pol := GameHUD.PolarityIndicator.new()
	pol.set_pole(Magnetism.Pole.BLUE, true)
	_add_stage(pol, Vector2(460, 420), Vector2(250, 64))
	var pol2 := GameHUD.PolarityIndicator.new()
	pol2.set_pole(Magnetism.Pole.RED, true)
	_add_stage(pol2, Vector2(460, 500), Vector2(250, 64))
	var prog := GameHUD.ProgressFill.new()
	prog.value = 0.62
	prog.color = st.ui_accent
	_add_stage(prog, Vector2(460, 600), Vector2(240, 12))
	var share := GameHUD.ShareIcon.new()
	share.color = st.ui_text
	_add_stage(share, Vector2(600, 140), Vector2(60, 60))
	await _frames(3)
	await _wait(0.4)
	_ui("ui/button.svg", btn, "button (обычная)")
	_ui("ui/button_accent.svg", acc, "button_accent (главная)")
	_ui("ui/button_disabled.svg", dis, "button_disabled")
	_ui("ui/icon_button_back.svg", ib, "icon_button_back")
	_ui("ui/icon_button_gear.svg", ib2, "icon_button_gear")
	_ui("ui/icon_button_skins_badge.svg", ib3, "icon_button + badge")
	_ui("ui/coin_counter.svg", cc, "coin_counter")
	_ui("ui/share_icon.svg", share, "share_icon")
	_ui("ui/panel.svg", panel, "panel (окна, плашки)")
	_ui("ui/panel_center.svg", cpanel, "panel_center (пауза, итоги)")
	_ui("ui/hud_polarity_N.svg", pol, "hud_polarity_N")
	_ui("ui/hud_polarity_S.svg", pol2, "hud_polarity_S")
	_ui("ui/hud_progress.svg", prog, "hud_progress")
	_ui("ui/top_bar.svg", bar_holder, "top_bar (назад, заголовок, монеты)")
	_ui("ui/text_styles.svg", texts, "text_styles (размеры и цвета текста)")
	# Фоны без текста — их игра умеет брать из art/ вместо нарисованных кодом (см. art/README.md)
	for row in [["ui/button_bg.svg", btn, "normal", "button_bg (фон кнопки, для замены в игре)"],
			["ui/button_accent_bg.svg", acc, "normal", "button_accent_bg (для замены в игре)"],
			["ui/button_disabled_bg.svg", dis, "disabled", "button_disabled_bg (для замены в игре)"],
			["ui/panel_center_bg.svg", cpanel, "panel", "panel_center_bg (окна паузы и итогов, для замены в игре)"]]:
		var node: Control = row[1]
		var sbox: StyleBox = node.get_theme_stylebox(str(row[2]))
		var r := Rect2(Vector2.ZERO, node.size)
		_asset(str(row[0]), node.size, func(ci) -> void: ci.draw_style_box(sbox, r), str(row[3]))
	await _clear_stage()


# --- Экраны ---------------------------------------------------------------------------------

func _open(path: String) -> Node:
	get_tree().change_scene_to_file(path)
	await _frames(4)
	await _wait(1.6)
	return get_tree().current_scene


func _screen(name: String, node: Node, bg: Image = null, sz: Vector2 = SCREEN, cap: String = "") -> void:
	var pen := SvgPen.new()
	if node is Control:
		pen.root_xf = (node as Control).get_global_transform().affine_inverse()
	if bg:
		pen.begin("3d_scene_reference")
		pen._image(ImageTexture.create_from_image(bg), Rect2(Vector2.ZERO, sz), Color.WHITE)
		pen.end()
	pen.capture(node)
	pen.save(_out_dir().path_join("screens/%s.svg" % name), sz.x, sz.y)
	_add("screens/%s.svg" % name, sz, cap if cap != "" else name)
	var p := Vector2(_screens_x, PAD + 40)
	_screens.base = Transform2D.IDENTITY
	_screens.clear_transform()
	_screens.opacity = 1.0
	_screens.caption(("common/" if _common else "") + "screens/%s.svg" % name, Vector2(p.x, PAD + 20), 22, _cap_col)
	_screens.begin(name, Rect2(p, sz))
	if bg:
		_screens.base = Transform2D(0.0, p)
		_screens.begin("3d_scene_reference")
		_screens._image(ImageTexture.create_from_image(bg), Rect2(Vector2.ZERO, sz), Color.WHITE)
		_screens.end()
	_screens.root_xf = Transform2D(0.0, p) * pen.root_xf
	_screens.capture(node)
	_screens.root_xf = Transform2D.IDENTITY
	_screens.base = Transform2D.IDENTITY
	_screens.opacity = 1.0
	_screens.end()
	_screens_x += sz.x + PAD


## Найти первый узел с данным скриптом (внутренние классы экранов).
func _find(root: Node, script: Script, pred: Callable = Callable()) -> Control:
	for n in root.find_children("*", "", true, false):
		if n.get_script() == script and (not pred.is_valid() or pred.call(n)):
			return n as Control
	return null


func _export_screens() -> void:
	var TS := preload("res://scripts/ui/TrackSelect.gd")
	var LS := preload("res://scripts/ui/LevelSelect.gd")
	var SS := preload("res://scripts/ui/SkinShop.gd")
	# Главное меню всегда в оформлении «Классики» (TrackSelect сам ставит этот стиль) — оно общее, в common/.
	var hub := st.id == "classic"
	var sc := await _open(GameManager.MENU_SCENE)
	if hub:
		_common = true
		_screen("track_select", sc, null, SCREEN, "Главное меню: выбор трассы (всегда в стиле «Классики»)")
		var daily := _find(sc, TS.DailyCard)
		if daily:
			_ui("ui/card_daily.svg", daily, "карточка «Задание дня»")
		if sc.get("_title"):
			_ui("logo.svg", sc.get("_title"), "логотип MAGNETIX")
		_common = false
	var card := _find(sc, TS.TrackCard, func(n: Node) -> bool: return (n.get("style") as TrackStyle).id == st.id)
	if card:
		_ui("ui/card_world.svg", card, "карточка мира (в главном меню)")
		var was_l: bool = card.get("locked")
		var was_h: String = card.get("lock_hint")
		card.set("locked", true)
		card.set("lock_hint", "Пройди 2 уровня прошлого мира")
		card.queue_redraw()
		await _frames(2)
		_ui("ui/card_world_locked.svg", card, "карточка мира (закрыт)")
		card.set("locked", was_l)
		card.set("lock_hint", was_h)
	# Экраны мира — в его стиле (как при входе в мир из меню)
	GameManager.select_style(st.id)
	sc = await _open(GameManager.LEVELS_SCENE)
	_screen("level_select", sc, null, SCREEN, "Уровни мира")
	var lc := _find(sc, LS.LevelCard, func(n: Node) -> bool: return not n.get("locked"))
	if lc:
		_ui("ui/card_level.svg", lc, "карточка уровня")
	var lcl := _find(sc, LS.LevelCard, func(n: Node) -> bool: return n.get("locked"))
	if lcl == null and lc:   # в сохранении всё открыто — показываем закрытый вид на той же карточке
		lcl = lc
	if lcl:
		var was: bool = lcl.get("locked")
		lcl.set("locked", true)
		lcl.queue_redraw()
		await _frames(2)
		_ui("ui/card_level_locked.svg", lcl, "карточка уровня (закрыт)")
		lcl.set("locked", was)
	var ec := _find(sc, LS.EndlessCard)
	if ec:
		_ui("ui/card_endless.svg", ec, "карточка «Бесконечный забег»")
	# Загрузка уровня
	await Loading.cover(st, st.title, "Уровень 2 · Новая механика", false)
	Loading.set_progress(0.62, "Включаем свет")
	await _wait(0.8)
	_screen("loading", Loading, null, SCREEN, "Загрузка уровня")
	Loading.hide_now()
	await _game_screens()
	# Магазин скинов тоже всегда в одном оформлении — общий, в common/.
	if hub:
		_common = true
		sc = await _open(GameManager.SKINS_SCENE)
		await _wait(0.6)
		_screen("skin_shop", sc, null, SCREEN, "Магазин скинов (общий для всех миров)")
		var tile := _find(sc, SS.SkinTile, func(n: Node) -> bool: return n.get("selected"))
		if tile:
			_ui("ui/skin_tile_selected.svg", tile, "плитка скина (выбран)")
		var tile2 := _find(sc, SS.SkinTile, func(n: Node) -> bool: return not n.get("selected"))
		if tile2:
			_ui("ui/skin_tile.svg", tile2, "плитка скина")
		_common = false
	await _open(GameManager.MENU_SCENE)
	GameManager.select_style(st.id)


func _game_screens() -> void:
	GameManager.play_level(st.id, 1)
	for i in 600:
		await get_tree().process_frame
		var cs := get_tree().current_scene
		if cs and cs.scene_file_path == GameManager.GAME_SCENE and not Loading.is_active():
			break
	await _wait(1.8)
	var game := get_tree().current_scene
	var hud: GameHUD = game.get("hud")
	if hud == null:
		push_error("[ArtExport] нет HUD")
		return
	get_tree().paused = true
	hud.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_game_img = img.duplicate()
	img.resize(int(SCREEN.x / 2), int(SCREEN.y / 2), Image.INTERPOLATE_BILINEAR)
	hud.visible = true
	await _frames(2)
	_screen("game_hud", hud, img, SCREEN, "Игра: HUD (3D-сцена — картинкой для справки)")
	hud.show_pause()
	get_tree().paused = true
	await _wait(0.9)
	_screen("pause", hud, img, SCREEN, "Пауза")
	hud.close_overlay()
	get_tree().paused = true
	await _wait(0.4)
	var res := {"stars": 3, "coins": 82, "bonus_coins": 20, "score": 10485, "orbs": 1, "crystals": 1, "hp_lost": 0,
		"max_combo": 55, "near_misses": 3, "time": 18.9, "perfect": true, "bonuses": {}}
	hud.show_victory(res, true)
	await _wait(2.2)
	_screen("victory", hud, img, SCREEN, "Победа")
	hud.close_overlay()
	get_tree().paused = true
	await _wait(0.4)
	hud.show_game_over("Шар разбился о шипы", {"progress": 0.62, "score": 4200, "coins": 31, "max_combo": 12}, true)
	await _wait(1.2)
	_screen("game_over", hud, img, SCREEN, "Поражение")
	hud.close_overlay()
	# Карточка «Поделиться»
	var card := ShareCard._Card.new()
	card.info = {"world": st.title, "url": "magnetix.example", "line": "Уровень 2 · Новая механика", "big": "10485",
		"big_label": "ОЧКОВ", "stars": 3, "badge": "PERFECT RUN",
		"stats": [["Комбо", 55], ["Монеты", 82], ["Время", "19 с"]]}
	card.st = st
	var snap := _game_img.duplicate()
	snap.resize(540, 960, Image.INTERPOLATE_BILINEAR)
	card.snap = ImageTexture.create_from_image(snap)
	card.size = Vector2(ShareCard.W, ShareCard.H)
	_stage_root.add_child(card)
	await _frames(3)
	_screen("share_card", card, null, Vector2(ShareCard.W, ShareCard.H), "Картинка «Поделиться» (720×900)")
	card.queue_free()
	get_tree().paused = false


# --- Общее: логотип, скины -----------------------------------------------------------------

func _export_common() -> void:
	GameManager.select_style("classic")
	st = TrackStyles.current()
	th = Theme3D.new(st)
	_dir = out.path_join("common")
	_sheet = SvgPen.new()
	_cursor = Vector2(PAD, PAD)
	_row_h = 0.0
	_cap_col = Color(1, 1, 1, 0.8)
	_sheet.caption("Magnetix · общее для всех миров: скины шара", Vector2(PAD, PAD + 30), 40, _cap_col)
	_cursor.y += 70
	_section("Скины шара — skins/ (256×256; рядом _3d.png — как скин выглядит в игре)")
	var skins := Skins.all()
	for sk in skins:
		var k: Dictionary = sk
		_asset("skins/skin_%s.svg" % k["id"], Vector2(256, 256), func(ci) -> void: _skin(ci, k, Vector2(128, 128), 92.0),
				"skin_%s (%s)" % [k["id"], k["name"]])
	_save_sheet_named("skins_sheet.svg")
	# 3D-вид скинов (справка): то же превью, что в магазине
	await _clear_stage()
	var sp := SkinPreview.new(Vector2(320, 320))
	_stage_root.add_child(sp)
	await _frames(4)
	for sk in skins:
		sp.show_skin(sk)
		await _wait(2.0)
		await RenderingServer.frame_post_draw
		var img := sp.viewport.get_texture().get_image()
		var path := _dir.path_join("skins/skin_%s_3d.png" % sk["id"])
		img.save_png(path)
		_add("skins/skin_%s_3d.png" % sk["id"], Vector2(320, 320), "%s — 3D в игре (справка)" % sk["name"])
	sp.queue_free()
	# Шрифты (OFL) — чтобы Figma и браузер показали тексты как в игре
	DirAccess.make_dir_recursive_absolute(out.path_join("fonts"))
	for f in DirAccess.get_files_at("res://assets/fonts"):
		if f.get_extension() in ["ttf", "otf", "txt"] or f.begins_with("OFL"):
			var src := FileAccess.get_file_as_bytes("res://assets/fonts/" + f)
			if src.size() > 0:
				var fa := FileAccess.open(out.path_join("fonts/" + f), FileAccess.WRITE)
				fa.store_buffer(src)
				fa.close()


func _save_sheet_named(file: String) -> void:
	_newline()
	var h := _cursor.y + PAD
	_sheet.save(_dir.path_join(file), SHEET_W, h, Color(0.07, 0.08, 0.13))
	_add(file, Vector2(SHEET_W, h), "общий лист")


## Скин шара в 2D: свечение, тело (градиент ядро → цвет свечения), рисунок узора, блик.
## Узоры повторяют идею шейдера energy_core (pattern): 0 обычный … 13 пульсар.
func _skin(ci, sk: Dictionary, ctr: Vector2, r: float) -> void:
	var core := Color(str(sk.get("core", "ffffff")))
	var glow := Color(str(sk.get("glow", "19e6ff")))
	var pat := int(sk.get("pattern", 0))
	ci.draw_texture_rect(_radial([[0.0, Color(glow, 0.55)], [0.55, Color(glow, 0.18)], [1.0, Color(glow, 0.0)]]),
			Rect2(ctr - Vector2(r, r) * 1.38, Vector2(r, r) * 2.76), false)
	var body_mid := glow
	var body_edge := glow.darkened(0.55)
	if pat == 8:
		body_mid = Color(0.05, 0.02, 0.05)
		body_edge = Color(0.0, 0.0, 0.0)
	var body := GradientTexture2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 0.92, 0.995, 1.0])
	g.colors = PackedColorArray([core, body_mid, body_edge, body_edge, Color(body_edge, 0.0)])
	body.gradient = g
	body.fill = GradientTexture2D.FILL_RADIAL
	body.fill_from = Vector2(0.5, 0.5)   # по центру: градиент кончается ровно на краю шара, углы квадрата прозрачные
	body.fill_to = Vector2(1.0, 0.5)
	ci.draw_circle(ctr, r, body_edge)
	ci.draw_texture_rect(body, Rect2(ctr - Vector2(r, r), Vector2(r, r) * 2.0), false)
	var line := Color(core, 0.85)
	var w := r * 0.045
	match pat:
		1:  # плазма: вихри
			for k in 3:
				var pts := PackedVector2Array()
				for i in 28:
					var u := i / 27.0
					var a := TAU * k / 3.0 + u * 3.6
					pts.append(ctr + Vector2(cos(a), sin(a)) * r * (0.12 + 0.75 * u))
				ci.draw_polyline(pts, Color(core, 0.75), w * (1.4 - 0.4 * k / 3.0), true)
		2:  # огонь: языки пламени
			var fl := PackedVector2Array()
			for i in 15:
				var a := PI + PI * i / 14.0
				var rr := r * (0.92 if i % 2 == 0 else 0.62)
				fl.append(ctr + Vector2(cos(a) * r * 0.75, sin(a) * rr) + Vector2(0, r * 0.25))
			fl.append(ctr + Vector2(r * 0.6, r * 0.55))
			fl.append(ctr + Vector2(-r * 0.6, r * 0.55))
			ci.draw_colored_polygon(fl, Color(core, 0.55))
			ci.draw_circle(ctr + Vector2(0, r * 0.25), r * 0.32, Color(core, 0.85))
		3:  # лёд: снежинка и грани
			for k in 6:
				var a := TAU * k / 6.0
				var d := Vector2(cos(a), sin(a))
				ci.draw_line(ctr, ctr + d * r * 0.8, line, w)
				var m := ctr + d * r * 0.5
				ci.draw_line(m, m + d.rotated(0.7) * r * 0.2, line, w * 0.8)
				ci.draw_line(m, m + d.rotated(-0.7) * r * 0.2, line, w * 0.8)
			ci.draw_polyline(_closed(_poly_circle(ctr, r * 0.86, 6, PI / 6.0)), Color(core, 0.5), w * 0.8, true)
		4:  # токсик: пузыри
			for i in 9:
				var h := st.hash01(i * 31 + 7)
				var a := TAU * h * 3.0
				var p := ctr + Vector2(cos(a), sin(a)) * r * (0.15 + 0.6 * st.hash01(i * 17 + 3))
				var br := r * (0.07 + 0.12 * st.hash01(i * 13 + 1))
				ci.draw_circle(p, br, Color(core, 0.3))
				ci.draw_arc(p, br, 0.0, TAU, 16, Color(core, 0.85), w * 0.7, true)
		5:  # галактика: спиральные рукава и звёзды
			for k in 2:
				for i in 22:
					var u := i / 21.0
					var a := PI * k + u * 4.2
					var p := ctr + Vector2(cos(a), sin(a) * 0.75) * r * (0.1 + 0.78 * u)
					ci.draw_circle(p, r * (0.06 - 0.04 * u), Color(core, 0.9 - 0.5 * u))
			for i in 10:
				var p2 := ctr + Vector2(st.hash01(i * 7) - 0.5, st.hash01(i * 11 + 5) - 0.5) * r * 1.4
				ci.draw_circle(p2, r * 0.02, Color(1, 1, 1, 0.9))
		6:  # электро: молнии
			for k in 4:
				var a := TAU * k / 4.0 + 0.4
				var pts := PackedVector2Array([ctr + Vector2(cos(a), sin(a)) * r * 0.15])
				for i in 4:
					var u := (i + 1) / 4.0
					var off := (0.18 if i % 2 == 0 else -0.18)
					pts.append(ctr + Vector2(cos(a + off), sin(a + off)) * r * (0.15 + 0.72 * u))
				ci.draw_polyline(pts, Color(core, 0.95), w * 1.2, true)
			ci.draw_circle(ctr, r * 0.2, Color(core, 0.9))
		7:  # золото: металлический блеск и искра
			ci.draw_colored_polygon(PackedVector2Array([ctr + Vector2(-r * 0.9, -r * 0.1), ctr + Vector2(r * 0.2, -r * 0.92),
				ctr + Vector2(r * 0.55, -r * 0.72), ctr + Vector2(-r * 0.6, r * 0.38)]), Color(1, 1, 1, 0.25))
			_sparkle(ci, ctr + Vector2(r * 0.42, -r * 0.4), r * 0.28, Color(1, 1, 1, 0.95))
		8:  # чёрная дыра: аккреционный диск
			ci.draw_polyline(_closed(_poly_circle(ctr, r * 0.95, 64, 0.0, 0.32)).slice(0, 65), Color(glow, 0.9), w * 2.2, true)
			ci.draw_polyline(_closed(_poly_circle(ctr, r * 0.72, 64, 0.0, 0.26)), Color(glow.lightened(0.4), 0.8), w, true)
			ci.draw_circle(ctr, r * 0.36, Color(0, 0, 0))
			ci.draw_arc(ctr, r * 0.38, 0.0, TAU, 48, Color(glow, 0.9), w * 0.8, true)
		9:  # квант: орбиты и частицы
			for k in 3:
				var rot := TAU * k / 6.0
				var orb := PackedVector2Array()
				for i in 49:
					var a := TAU * i / 48.0
					orb.append(ctr + Vector2(cos(a) * r * 0.85, sin(a) * r * 0.3).rotated(rot))
				ci.draw_polyline(orb, Color(core, 0.75), w * 0.8, true)
				ci.draw_circle(ctr + Vector2(cos(1.0 + k) * r * 0.85, sin(1.0 + k) * r * 0.3).rotated(rot), r * 0.06, core)
			ci.draw_circle(ctr, r * 0.14, core)
		10:  # кибер: дорожки схемы
			for i in 7:
				var y := -0.6 + i * 0.2
				var x0 := -0.7 + 0.25 * st.hash01(i * 5)
				var x1 := x0 + 0.5 + 0.6 * st.hash01(i * 9 + 2)
				var a2 := ctr + Vector2(x0, y) * r
				var b2 := ctr + Vector2(x1, y) * r
				var c2 := b2 + Vector2(r * 0.12, r * 0.12 * (1 if i % 2 == 0 else -1))
				if (a2 - ctr).length() < r * 0.9 and (c2 - ctr).length() < r * 0.9:
					ci.draw_polyline(PackedVector2Array([a2, b2, c2]), Color(core, 0.8), w * 0.8, true)
					ci.draw_circle(c2, r * 0.035, core)
		11:  # алмаз: огранка
			var top := _poly_circle(ctr, r * 0.5, 8, PI / 8.0)
			var rim := _poly_circle(ctr, r * 0.92, 8, PI / 8.0)
			ci.draw_polyline(_closed(top), line, w * 0.8, true)
			for i in 8:
				ci.draw_line(top[i], rim[i], Color(core, 0.6), w * 0.7)
				ci.draw_line(top[i], rim[(i + 1) % 8], Color(core, 0.6), w * 0.7)
			ci.draw_colored_polygon(PackedVector2Array([top[5], top[6], top[7]]), Color(1, 1, 1, 0.35))
			_sparkle(ci, ctr + Vector2(r * 0.4, -r * 0.45), r * 0.22, Color(1, 1, 1, 0.95))
		12:  # радуга: цветные полосы
			var cols := [Color("ff4d6d"), Color("ffa62b"), Color("ffe14d"), Color("3dff86"), Color("29c5ff"), Color("8b5cff")]
			for i in cols.size():
				ci.draw_arc(ctr + Vector2(0, r * 0.35), r * (0.95 - i * 0.12), PI * 1.08, PI * 1.92, 32, Color(cols[i], 0.85), r * 0.1, true)
		13:  # пульсар: лучи и кольца
			for sgn in [-1.0, 1.0]:
				ci.draw_colored_polygon(PackedVector2Array([ctr, ctr + Vector2(-r * 0.22, sgn * r * 1.3), ctr + Vector2(r * 0.22, sgn * r * 1.3)]),
						Color(core, 0.45))
			for k in 2:
				ci.draw_arc(ctr, r * (0.45 + k * 0.22), 0.0, TAU, 48, Color(core, 0.6 - k * 0.2), w, true)
			ci.draw_circle(ctr, r * 0.22, core)
		_:  # обычный: кольцо и дуги
			ci.draw_arc(ctr, r * 0.55, 0.0, TAU, 48, Color(core, 0.55), w, true)
			for i in 3:
				var a0 := 0.5 + i * TAU / 3.0
				ci.draw_arc(ctr, r * 0.8, a0, a0 + 1.2, 16, Color(1, 1, 1, 0.6), w * 1.2, true)
	ci.draw_circle(ctr + Vector2(-r * 0.36, -r * 0.4), r * 0.16, Color(1, 1, 1, 0.5))
	ci.draw_circle(ctr + Vector2(-r * 0.42, -r * 0.46), r * 0.07, Color(1, 1, 1, 0.8))
	ci.draw_arc(ctr, r, 0.0, TAU, 64, Color(glow.lightened(0.45), 0.9), r * 0.035, true)


func _sparkle(ci, p: Vector2, s: float, c: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s * 0.18, -s * 0.18), p + Vector2(s, 0),
		p + Vector2(s * 0.18, s * 0.18), p + Vector2(0, s), p + Vector2(-s * 0.18, s * 0.18), p + Vector2(-s, 0),
		p + Vector2(-s * 0.18, -s * 0.18)]), c)


# --- README -----------------------------------------------------------------------------------

func _write_readme() -> void:
	var L := PackedStringArray()
	L.append("# Magnetix — пак графики (SVG) для Figma")
	L.append("")
	L.append("Всё, что игра рисует кодом, выгружено в SVG тем же кодом, что рисует игру, поэтому рисунки совпадают с игрой.")
	L.append("Как открыть в Figma, правила имён и размеров и как вернуть рисунки в игру — в «КАК ПОЛЬЗОВАТЬСЯ.md».")
	L.append("")
	var keys := []
	for w in WORLDS + ["common"]:
		if _files.has(w):
			keys.append(w)
	for w in keys:
		L.append("## %s" % w)
		L.append("")
		L.append("| Файл | Размер, px | Что это |")
		L.append("|---|---|---|")
		for row in _files[w]:
			L.append("| `%s/%s` | %d×%d | %s |" % [w, row[0], row[1], row[2], row[3]])
		L.append("")
	var f := FileAccess.open(out.path_join("СПИСОК_ФАЙЛОВ.md"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(L))
		f.close()
	# Инструкция (tools/art_pack_guide.md) — в корень пака
	var guide := FileAccess.get_file_as_string("res://tools/art_pack_guide.md")
	if guide != "":
		var g := FileAccess.open(out.path_join("КАК ПОЛЬЗОВАТЬСЯ.md"), FileAccess.WRITE)
		if g:
			g.store_string(guide)
			g.close()
