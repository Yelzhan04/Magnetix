class_name ArtPack
extends RefCounted
## v9: свои рисунки вместо нарисованных кодом.
## Положите файл с тем же именем, что в паке графики (папка art_pack/), в папку проекта
##   art/<мир>/…   — только для этого мира (classic, scifi, popart, artdeco, brick)
##   art/common/…  — для всех миров
## Например art/common/icons/icon_heart.svg — своё сердце во всех мирах. Подходят .svg и .png.
## Если файла нет — игра рисует кодом, как раньше. Что именно можно заменить — в art/README.md.

const ROOT := "res://art"

static var _cache := {}
## Выключить свои рисунки (рисовать всё кодом) — для тестов и выгрузки пака.
static var disabled := false
static var _sb_cache := {}


## Своя картинка для элемента (rel — путь как в паке, например "icons/icon_heart.svg") или null.
static func texture(rel: String) -> Texture2D:
	if disabled:
		return null
	var world := TrackStyles.current().id
	var key := world + "|" + rel
	if _cache.has(key):
		return _cache[key]
	var t: Texture2D = null
	var base := rel.get_basename()
	for dir in [world, "common"]:
		for ext in ["svg", "png"]:
			var p := "%s/%s/%s.%s" % [ROOT, dir, base, ext]
			if ResourceLoader.exists(p):
				t = load(p) as Texture2D
				if t:
					break
		if t:
			break
	_cache[key] = t
	return t


static func has(rel: String) -> bool:
	return texture(rel) != null


## Нарисовать картинку, вписав её в r с сохранением пропорций (по центру).
static func draw_fit(ci, tex: Texture2D, r: Rect2, modulate: Color = Color.WHITE) -> void:
	var ts := tex.get_size()
	var k := minf(r.size.x / maxf(1.0, ts.x), r.size.y / maxf(1.0, ts.y))
	var sz := ts * k
	ci.draw_texture_rect(tex, Rect2(r.get_center() - sz * 0.5, sz), false, modulate)


## Фон кнопки/панели из картинки: растягивается по «9 частям» (углы не тянутся).
## margin — ширина нетянущейся рамки, px (по умолчанию под скругление 30 px). [ДОГАДКА]
static func stylebox(rel: String, content: StyleBox = null, margin: float = 32.0) -> StyleBoxTexture:
	var tex := texture(rel)
	if tex == null:
		return null
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	var ts := tex.get_size()
	var m := minf(margin, minf(ts.x, ts.y) * 0.45)
	sb.texture_margin_left = m
	sb.texture_margin_right = m
	sb.texture_margin_top = m
	sb.texture_margin_bottom = m
	if content:
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			sb.set_content_margin(side, content.get_content_margin(side))
	return sb


## 3D-спрайт из картинки (бонусы, сферы, кристаллы): всегда повёрнут к камере.
static func sprite3d(tex: Texture2D, size: float) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(size, size * tex.get_size().y / maxf(1.0, tex.get_size().x))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Сбросить кэш (например, после смены мира в тестах).
static func clear_cache() -> void:
	_cache.clear()
	_sb_cache.clear()
