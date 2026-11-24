extends Control
## Магазин скинов: 12 скинов шара, живое 3D-превью выбранного, покупка за монеты и выбор.
## Скины меняют только внешний вид (ядро, свечение, частицы, эффект переключения, появление).

const PARTICLES := {"spark": "искры", "ember": "угольки", "flake": "снежинки", "bubble": "пузыри",
	"star": "звёзды", "bolt": "молнии", "glitter": "блёстки", "void": "тёмная материя",
	"glitch": "глитч", "pixel": "пиксели"}
const SWITCH_FX := {"ring": "волна", "double": "двойная волна", "nova": "вспышка", "shards": "осколки",
	"implode": "схлопывание"}

var _preview: SkinPreview
var _name: Label
var _info: Label
var _action: Button
var _tiles: Array[SkinTile] = []
var _selected := ""


## Подложка превью: мягкое свечение цвета текущей полярности под шаром.
class PreviewGlow extends Control:
	var preview: SkinPreview

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5 + Vector2(0, 30)
		var col := preview.glow_color if preview else Color.WHITE
		draw_texture_rect(Magnetism.glow_texture(), Rect2(c - Vector2(190, 120), Vector2(380, 240)), false, Color(col, 0.35))


## Плитка скина: шар в цветах скина, цена или отметка «выбран».
class SkinTile extends Button:
	var skin: Dictionary
	var selected := false
	var st: TrackStyle
	var _t := randf() * 6.0

	func _init(s: TrackStyle, sk: Dictionary) -> void:
		st = s
		skin = sk
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(150, 176)
		for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sname, StyleBoxEmpty.new())

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var sb := UIKit.panel_style(st.ui_accent if selected else Color(st.ui_border, 0.5), 22)
		sb.bg_color = Color(st.ui_bg, 0.9)
		if selected:
			sb.set_border_width_all(maxi(4, st.ui_border_width + 2))
		draw_style_box(sb, r)
		var owned := SaveManager.owns_skin(skin["id"])
		var c := Vector2(size.x * 0.5, 70)
		var glow: Color = skin["glow_c"]
		var core: Color = skin["core_c"]
		var pulse := 0.85 + 0.15 * sin(_t * 3.0)
		draw_texture_rect(Magnetism.glow_texture(), Rect2(c - Vector2(66, 66), Vector2(132, 132)), false, Color(glow, 0.55 * pulse))
		draw_circle(c, 34, glow.darkened(0.35))
		draw_circle(c, 28, glow)
		draw_circle(c, 17, core)
		draw_circle(c + Vector2(-9, -10), 6, Color(1, 1, 1, 0.75))
		draw_arc(c, 42, _t * 2.0, _t * 2.0 + PI * 1.3, 24, Color(glow.lightened(0.3), 0.9), 4.0, true)
		if not owned:
			draw_circle(c, 36, Color(0, 0, 0, 0.35))
			UIKit.draw_icon(self, "lock", Rect2(c - Vector2(16, 16), Vector2(32, 32)), Color(1, 1, 1, 0.85))
		var f := st.font(800)
		var fs := int(20 * st.font_size_scale)
		var nm := str(skin["name"])
		var ns := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(f, Vector2((size.x - ns.x) * 0.5, 136), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, st.ui_text)
		if SaveManager.current_skin() == skin["id"]:
			UIKit.draw_icon(self, "check", Rect2(size.x - 40, 8, 32, 32), st.ui_accent)
		elif not owned:
			var price := str(int(skin.get("price", 0)))
			var ps := f.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var x0 := (size.x - ps.x - 26) * 0.5
			draw_string(f, Vector2(x0, 164), price, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("ffd34d"))
			UIKit.draw_icon(self, "coin", Rect2(x0 + ps.x + 4, 146, 22, 22), Color("ffc535"))
		else:
			var own := "есть"
			var os := f.get_string_size(own, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(f, Vector2((size.x - os.x) * 0.5, 164), own, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(st.ui_text, 0.55))


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var st := TrackStyles.current()
	UIKit.menu_background(self)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 32
	box.offset_right = -32
	box.offset_top = 56
	box.offset_bottom = -30
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	UIKit.top_bar(box, "СКИНЫ ШАРА", _back)

	var holder := PreviewGlow.new()
	holder.custom_minimum_size = Vector2(380, 340)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(holder)
	_preview = SkinPreview.new(Vector2(380, 340))
	holder.preview = _preview
	holder.add_child(_preview)
	_name = UIKit.label("", 40, 900, st.ui_title)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_name)
	_info = UIKit.label("", 22, 600, Color(st.ui_text, 0.75))
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_info)
	_action = UIKit.button("", 32, true)
	_action.custom_minimum_size = Vector2(440, 88)
	_action.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_action.pressed.connect(_on_action)
	box.add_child(_action)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for sk in Skins.all():
		var tile := SkinTile.new(st, sk)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.pressed.connect(_select.bind(str(sk["id"])))
		grid.add_child(tile)
		_tiles.append(tile)
	_select.call_deferred(SaveManager.current_skin())


func _select(id: String) -> void:
	var first := _selected == ""
	_selected = id
	for t in _tiles:
		t.selected = t.skin["id"] == id
	var sk := Skins.by_id(id)
	_name.text = str(sk["name"])
	_info.text = "Частицы: %s  ·  Переключение: %s" % [PARTICLES.get(sk.get("particles", ""), "искры"),
			SWITCH_FX.get(sk.get("switch_fx", ""), "волна")]
	if not first:
		AudioManager.play("ui_tap", -4.0)
	_preview.show_skin(sk)
	_refresh_action()


func _refresh_action() -> void:
	var sk := Skins.by_id(_selected)
	var price := int(sk.get("price", 0))
	if SaveManager.current_skin() == _selected:
		_action.text = "ВЫБРАН"
		_action.disabled = true
	elif SaveManager.owns_skin(_selected):
		_action.text = "ВЫБРАТЬ"
		_action.disabled = false
	elif SaveManager.coins() >= price:
		_action.text = "КУПИТЬ ЗА %d" % price
		_action.disabled = false
	else:
		_action.text = "НУЖНО %d МОНЕТ" % price
		_action.disabled = true


func _on_action() -> void:
	var sk := Skins.by_id(_selected)
	if not SaveManager.owns_skin(_selected):
		if not SaveManager.buy_skin(_selected, int(sk.get("price", 0))):
			_refresh_action()
			return
		AudioManager.play("powerup", -2.0)
		Vfx.confetti(_preview.ball.global_position, 60)
	SaveManager.select_skin(_selected)
	AudioManager.play("star", -4.0)
	_preview.show_skin(sk)
	_refresh_action()


func _back() -> void:
	GameManager.close_skins()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		_back()
