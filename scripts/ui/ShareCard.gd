class_name ShareCard
extends RefCounted
## v8: «Поделиться результатом» — картинка с итогом забега (720×900, PNG).
## Сверху снимок трассы в момент финиша, ниже — мир, режим, главный результат, звёзды и
## короткая статистика, внизу — адрес игры (в браузере).
##  * Браузер: системное меню «Поделиться» (телефон), иначе файл скачивается.
##  * ПК: файл в папке данных игры (shares/) и папка открывается.
##  * Телефон (приложение): файл в папке данных игры — системное меню требует плагина. [ДОГАДКА]

const W := 720
const H := 900


class _Card extends Control:
	var info: Dictionary = {}
	var snap: Texture2D
	var st: TrackStyle

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var top := st.sky_top
		var bot := st.sky_bottom
		var n := 40
		for i in n:
			ci.draw_rect(Rect2(0, H * i / float(n), W, H / float(n) + 1.0), top.lerp(bot, i / float(n - 1)))
		# Снимок трассы (обрезка по центру), снизу уходит в фон
		var sr := Rect2(36, 120, W - 72, 430)
		if snap:
			var ts := snap.get_size()
			var k := maxf(sr.size.x / ts.x, sr.size.y / ts.y)
			var src := Rect2((ts - sr.size / k) * 0.5, sr.size / k)
			src.position.y = clampf(ts.y * 0.42 - src.size.y * 0.5, 0.0, ts.y - src.size.y)
			ci.draw_texture_rect_region(snap, sr, src)
		else:
			st.draw_preview(ci, sr.grow(-60), 1.0)
		var fade := PackedColorArray([Color(bot, 0.0), Color(bot, 0.0), Color(bot, 0.95), Color(bot, 0.95)])
		UIKit.fill_poly_grad(ci, PackedVector2Array([sr.position + Vector2(0, sr.size.y * 0.45), sr.position + Vector2(sr.size.x, sr.size.y * 0.45),
				sr.end, Vector2(sr.position.x, sr.end.y)]), fade)
		var frame := StyleBoxFlat.new()
		frame.draw_center = false
		frame.set_border_width_all(4)
		frame.border_color = Color(st.ui_accent, 0.8)
		frame.set_corner_radius_all(22)
		frame.anti_aliasing = true
		ci.draw_style_box(frame, sr)
		# Логотип
		var brand := preload("res://assets/fonts/RussoOne-Regular.ttf")
		_center(ci, brand, "MAGNETIXX", 86, 64, Color.WHITE, 7, Color("2160aa"))
		var f9 := st.font(900)
		var f7 := st.font(700)
		var title_c := Color.WHITE
		_center(ci, f7, str(info.get("world", "")) + "  ·  " + str(info.get("line", "")), 596, 28, title_c, 6, Color(0, 0, 0, 0.6))
		# Главный результат
		_center(ci, f9, str(info.get("big", "")), 684, 92, Color("ffd34d"), 12, Color(0, 0, 0, 0.65))
		_center(ci, f7, str(info.get("big_label", "")), 722, 24, Color(1, 1, 1, 0.85), 5, Color(0, 0, 0, 0.6))
		var stars := int(info.get("stars", -1))
		var y := 736.0
		if stars >= 0:
			for i in 3:
				UIKit.draw_icon(ci, "star" if i < stars else "star_empty", Rect2(W * 0.5 - 87 + i * 60, y, 54, 54), Color("ffd34d"), 1.0, 0.3)
			y += 58
		var badge := str(info.get("badge", ""))
		if badge != "":
			_center(ci, f9, badge, y + 28, 30, Color("29ffd1"), 6, Color(0, 0, 0, 0.6))
			y += 36
		# Статистика строкой
		var parts: Array[String] = []
		for s in info.get("stats", []):
			parts.append("%s %s" % [s[0], s[1]])
		# v9: звёзды + надпись (PERFECT RUN) больше не наезжают на статистику и адрес
		var stats_y := maxf(y + 26, 838.0)
		_center(ci, f7, "   ".join(parts), stats_y, 24, Color(1, 1, 1, 0.9), 5, Color(0, 0, 0, 0.6))
		var url := str(info.get("url", ""))
		_center(ci, f7, (Loc.t("SHARE_CHALLENGE") + "  " + url) if url != "" else Loc.t("SHARE_CHALLENGE"), maxf(884.0, stats_y + 30), 22, Color(st.ui_accent.lightened(0.3), 0.95), 5, Color(0, 0, 0, 0.6))
		var frame_item := Cosmetics.look("frame")   # купленная рамка
		if not frame_item.is_empty():
			FrameFx.paint(ci, Rect2(0, 0, W, H), frame_item)

	func _center(ci, f: Font, text: String, baseline: float, fs: int, c: Color, outline: int = 0, oc: Color = Color.BLACK) -> void:
		while fs > 14 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > W - 60:
			fs -= 1
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p := Vector2((W - w) * 0.5, baseline)
		if outline > 0:
			ci.draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, oc)
		ci.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


## Нарисовать карточку. parent — любой узел в дереве (на время отрисовки). Корутина: await.
static func render(parent: Node, info: Dictionary, snap: Image) -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var card := _Card.new()
	card.info = info
	card.st = TrackStyles.current()
	if snap and not snap.is_empty():
		card.snap = ImageTexture.create_from_image(snap)
	card.size = Vector2(W, H)
	vp.add_child(card)
	parent.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img


## Снимок экрана игры, уменьшенный (для карточки). В headless — пусто.
static func grab(vp: Viewport) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var img := vp.get_texture().get_image()
	if img == null or img.is_empty():
		return null
	var k := 960.0 / maxf(1.0, img.get_height())
	if k < 1.0:
		img.resize(maxi(1, int(img.get_width() * k)), 960, Image.INTERPOLATE_BILINEAR)
	return img


## Адрес игры в браузере (подпись на карточке).
static func game_url() -> String:
	if not OS.has_feature("web"):
		return ""
	var host: Variant = JavaScriptBridge.eval("location.host", true)
	return str(host) if host != null and not str(host).begins_with("localhost") and not str(host).begins_with("127.") else ""


## Отдать картинку: "shared" (браузер — меню «Поделиться» или скачивание) или путь к файлу.
static func share(img: Image, text: String) -> String:
	var name := "magnetix_%d.png" % int(Time.get_unix_time_from_system())
	if OS.has_feature("web"):
		var b64 := Marshalls.raw_to_base64(img.save_png_to_buffer())
		var js := """(function(b64, name, text){
	var bin = atob(b64); var arr = new Uint8Array(bin.length);
	for (var i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);
	var file = new File([arr], name, {type: 'image/png'});
	function download(){ var a = document.createElement('a'); a.href = URL.createObjectURL(file); a.download = name;
		document.body.appendChild(a); a.click(); setTimeout(function(){ URL.revokeObjectURL(a.href); a.remove(); }, 2000); }
	try {
		if (navigator.canShare && navigator.canShare({files: [file]})) {
			navigator.share({files: [file], text: text}).catch(function(e){ if (!e || e.name !== 'AbortError') download(); });
			return;
		}
	} catch (e) {}
	download();
})(%s, %s, %s)""" % [JSON.stringify(b64), JSON.stringify(name), JSON.stringify(text)]
		JavaScriptBridge.eval(js, true)
		return "shared"
	DirAccess.make_dir_recursive_absolute("user://shares")
	var path := "user://shares/" + name
	img.save_png(path)
	var abs_path := ProjectSettings.globalize_path(path)
	if OS.has_feature("pc"):
		OS.shell_show_in_file_manager(abs_path)
	return abs_path
