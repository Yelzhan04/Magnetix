@tool
class_name TrackStyles
extends RefCounted
## Реестр стилей трассы и текущий выбранный стиль.

const IDS := ["classic", "scifi", "popart", "artdeco", "brick"]

static var _all: Array[TrackStyle] = []
static var _current: TrackStyle


static func all() -> Array[TrackStyle]:
	if _all.is_empty():
		_all = [ClassicStyle.new(), SciFiStyle.new(), PopArtStyle.new(), ArtDecoStyle.new(), BrickStyle.new()]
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
