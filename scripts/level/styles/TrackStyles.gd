@tool
class_name TrackStyles
extends RefCounted
## Реестр стилей трассы и текущий выбранный стиль.

const IDS := ["classic", "scifi", "popart", "artdeco", "brick"]

const ACCENTS := ["4deaff", "ca99ff", "ffb544", "ffda75", "ff9344"]
const NAMES := ["Неоновый город", "Квантовый мир", "Арена хаоса", "Империя золота", "Фабрика хаоса"]

static var _all: Array[TrackStyle] = []
static var _current: TrackStyle


static func all() -> Array[TrackStyle]:
	if _all.is_empty():
		_all = [ClassicStyle.new(), SciFiStyle.new(), PopArtStyle.new(), ArtDecoStyle.new(), BrickStyle.new()]
		for i in _all.size():
			var style := _all[i]
			style.title = NAMES[i]
			style.font_path = "res://assets/fonts/Exo2.ttf"
			style.font_variable = true
			style.font_size_scale = 1.0
			style.ui_bg = Color("101d35f5")
			style.ui_border = Color("405779")
			style.ui_border_width = 2
			style.ui_radius = 22
			style.ui_text = Color("eff7ff")
			style.ui_accent = Color(ACCENTS[i])
			style.ui_title = style.ui_accent
			style.ui_accent_text = Color("061329")
			style.ui_outline = Color.TRANSPARENT
	return _all


static func by_id(id: String) -> TrackStyle:
	for s in all():
		if s.id == id:
			return s
	return all()[0]


static func current() -> TrackStyle:
	if _current == null:
		_current = all()[0]
	return _current


static func set_current(id: String) -> void:
	_current = by_id(id)
