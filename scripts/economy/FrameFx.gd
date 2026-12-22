class_name FrameFx
extends RefCounted
## Рамка картинки «Поделиться» (и её предпросмотр в магазине). ci — любой холст.


static func paint(ci, rect: Rect2, it: Dictionary) -> void:
	var c1: Color = it["c1_c"]
	var c2: Color = it["c2_c"]
	var fx := str(it.get("fx", ""))
	var u := rect.size.x / 100.0
	match fx:
		"gold":
			_border(ci, rect.grow(-0.6 * u), c1, 1.4 * u)
			_border(ci, rect.grow(-2.8 * u), c2, 0.5 * u)
			for p in _corners(rect.grow(-3.2 * u)):
				ci.draw_circle(p, 2.0 * u, c1, true, -1.0, true)
				ci.draw_circle(p, 0.9 * u, c2, true, -1.0, true)
		"holo":
			for i in 5:
				_border(ci, rect.grow(-(0.6 + i * 0.9) * u), c1.lerp(c2, float(i % 2)).lerp(Color("ff7ad9"), i / 8.0), 0.7 * u)
		_:
			_border(ci, rect.grow(-0.8 * u), c1, 1.0 * u)
			var r := rect.grow(-2.6 * u)
			var l := 14.0 * u
			for p in _corners(r):
				var dx := l if p.x < r.get_center().x else -l
				var dy := l if p.y < r.get_center().y else -l
				ci.draw_line(p, p + Vector2(dx, 0), c2, 1.2 * u, true)
				ci.draw_line(p, p + Vector2(0, dy), c2, 1.2 * u, true)


static func _corners(r: Rect2) -> Array[Vector2]:
	return [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]


static func _border(ci, r: Rect2, c: Color, w: float) -> void:
	var pts := _corners(r)
	for i in 4:
		ci.draw_line(pts[i], pts[(i + 1) % 4], c, w, true)
