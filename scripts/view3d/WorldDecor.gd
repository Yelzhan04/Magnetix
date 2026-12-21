class_name WorldDecor
extends RefCounted
## Geometry is cached per theme. The same indexed surface is reused along
## the road, including in endless mode. Each section is culled separately.
const Builder := preload("res://scripts/view3d/DistrictMesh.gd")
const CHUNK := 16.0


## idx0 — номер первого куска (бесконечный забег достраивает декор кусками дальше).
## Возвращает номер следующего куска. У каждого куска meta "y1" — где он кончается (для уборки).
static func build(th: Theme3D, parent: Node3D, y0: float, y1: float, idx0: int = 0) -> int:
	var hq := Stage3D.current == null or Stage3D.current.high_quality
	var y := y0
	var idx := idx0
	while y < y1:
		var root := Node3D.new()
		root.name = "Decor%d" % idx
		root.set_meta("kind", "Decor")
		root.set_meta("y1", minf(y + CHUNK, y1))
		parent.add_child(root)
		var key := (idx % 3) + (0 if hq else 3)
		if not th.districts.has(key):
			th.districts[key] = Builder.new().district(th.kind, idx % 3, hq)
		var part := MeshInstance3D.new()
		part.mesh = th.districts[key]
		part.material_override = th.scenery
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.position.y = y
		part.scale.y = minf(CHUNK, y1-y) / CHUNK
		part.extra_cull_margin = 1.0
		root.add_child(part)
		y += CHUNK
		idx += 1
	return idx
