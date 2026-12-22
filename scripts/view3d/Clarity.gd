class_name Clarity
extends RefCounted
## Язык опасности. Декор приглушает шейдер (shaders/calm.gdshaderinc), а здесь — цвет опасности
## каждого мира и тонкая кромка вокруг главной детали препятствия.
## Цвета N и S опасности не используют: красный и синий остаются только за полюсами.

const HOT := {"neon": "ff8a1a", "space": "ff9a3d", "toon": "ffe14d", "deco": "ff5a2a", "plastic": "ff6a1a"}

static var _rims := {}


static func hot(kind: String) -> Color:
	return Color(HOT[kind])


## Светящаяся кромка: та же деталь, чуть больше и вывернутая наизнанку. Это ещё один вызов отрисовки,
## поэтому обводится одна деталь на препятствие, а на двух самых слабых ступенях — ни одной.
## В комиксе у моделей уже есть чёрный контур: он там читается лучше светлого.
static func rim(part: GeometryInstance3D, kind: String) -> void:
	if kind == "toon":
		return
	var st := Stage3D.current
	if st and st.auto_level >= Stage3D.LEVELS.size() - 2:
		return
	if not _rims.has(kind):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = hot(kind)
		m.cull_mode = BaseMaterial3D.CULL_FRONT
		m.grow = true
		m.grow_amount = 0.03
		_rims[kind] = m
	part.material_overlay = _rims[kind]
