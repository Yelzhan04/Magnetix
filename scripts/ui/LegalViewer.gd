class_name LegalViewer
extends Control
## Документ на весь экран: версия и дата, выбор языка документа, прокрутка. Всегда тёмный фон и
## спокойный шрифт (Exo 2), какой бы мир ни был выбран: текст длинный, его нужно читать.

signal closed

const TEXT := Color(0.88, 0.91, 0.97)

var doc_id := "privacy"
var lang := ""
var _body: VBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 5
	if lang == "":
		lang = Legal.best_language(doc_id, Loc.lang())
	_build()


func _font(w: int, code: String = "") -> Font:
	return TrackStyles.all()[0].font(w, code)


func _label(text: String, size: int, w: int, col: Color, code: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", _font(w, code))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if code != "":
		l.language = code
	return l


func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.045, 0.085)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 32
	box.offset_right = -32
	box.offset_top = 56
	box.offset_bottom = -30
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	box.add_child(bar)
	var back := UIKit.icon_button("back")
	back.name = "Back"
	back.pressed.connect(close)
	bar.add_child(back)
	var t := _label(Legal.title(doc_id), 34, 900, Color("ffe08a"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(t)
	var doc := Legal.document(doc_id)
	var when := Loc.t("LEGAL_EFFECTIVE", {"date": Legal.effective_date()}) if Legal.is_final() else Loc.t("LEGAL_NOT_EFFECTIVE")
	box.add_child(_label("%s  ·  %s" % [Loc.t("LEGAL_VERSION", {"v": doc.get("version", "")}), when], 21, 600, Color(TEXT, 0.7)))
	var lb := UIKit.button(Loc.t("LEGAL_LANG_BUTTON", {"lang": Loc.info(lang)["name"]}), 24)
	lb.name = "DocLang"
	lb.add_theme_font_override("font", _mixed_font())
	lb.custom_minimum_size = Vector2(0, 66)
	lb.pressed.connect(_pick_language)
	box.add_child(lb)
	if not Legal.is_final():
		box.add_child(_banner(Loc.t("LEGAL_DRAFT")))
	elif not Legal.is_reviewed(lang):
		box.add_child(_banner(Loc.t("LEGAL_DRAFT_TRANSLATION")))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	UIKit.drag_scroll(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 14)
	# Направление письма — по языку документа, а не игры
	_body.layout_direction = Control.LAYOUT_DIRECTION_RTL if bool(Loc.info(lang).get("rtl", false)) else Control.LAYOUT_DIRECTION_LTR
	scroll.add_child(_body)
	for p in Legal.paragraphs(doc_id, lang):
		match p["kind"]:
			"h1":
				pass   # название уже в шапке
			"h2":
				_body.add_child(_label(p["text"], 27, 800, Color("8fd3ff"), lang))
			"li":
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 12)
				var dot := _label("•", 23, 800, Color("8fd3ff"), lang)
				dot.autowrap_mode = TextServer.AUTOWRAP_OFF
				dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				row.add_child(dot)
				var li := _label(p["text"], 23, 500, TEXT, lang)
				li.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(li)
				_body.add_child(row)
			_:
				_body.add_child(_label(p["text"], 23, 500, TEXT, lang))
	if doc_id == "credits":
		_add_licenses()
	if doc_id == "deletion":
		var del := UIKit.button(Loc.t("DEL_BUTTON"), 28)
		del.name = "Delete"
		del.custom_minimum_size = Vector2(0, 84)
		del.add_theme_color_override("font_color", Color("ff6b81"))
		del.pressed.connect(_confirm_delete)
		box.add_child(del)
	var url := Legal.web_url(doc_id, lang)
	if url != "":
		var web := UIKit.button(Loc.t("LEGAL_OPEN_WEB"), 26)
		web.custom_minimum_size = Vector2(0, 70)
		web.pressed.connect(func() -> void: OS.shell_open(url))
		box.add_child(web)


## Полные тексты лицензий: их требуют сами лицензии. Тексты движка берутся из движка (его версия
## и состав всегда совпадают со сборкой), шрифтов — из assets/fonts/*OFL*.txt. Не переводятся.
func _add_licenses() -> void:
	_license_button("Godot Engine — MIT License", func() -> Array[String]:
		return [Engine.get_license_text()] as Array[String])
	_license_button("Godot Engine — third-party components", func() -> Array[String]:
		var out: Array[String] = []
		for c in Engine.get_copyright_info():
			var s := "%s\n" % c["name"]
			for part in c["parts"]:
				s += "© %s\n%s\n" % ["\n© ".join(part["copyright"]), part["license"]]
			out.append(s)
		var texts := Engine.get_license_info()
		for k in texts:
			out.append("%s\n\n%s" % [k, texts[k]])
		return out)
	_license_button("Fonts — SIL Open Font License 1.1", func() -> Array[String]:
		var out: Array[String] = []
		for f in DirAccess.get_files_at("res://assets/fonts"):
			if f.ends_with(".txt"):
				out.append(FileAccess.get_file_as_string("res://assets/fonts/" + f))
		return out)


## Кнопка раскрывает текст под собой (создаётся только по нажатию — он большой).
func _license_button(text: String, texts: Callable) -> void:
	var b := UIKit.button(text, 22)
	b.name = "License%d" % _body.get_child_count()
	b.custom_minimum_size = Vector2(0, 64)
	b.add_theme_font_override("font", _font(700, "en"))
	_body.add_child(b)
	var box := VBoxContainer.new()
	box.layout_direction = Control.LAYOUT_DIRECTION_LTR
	box.add_theme_constant_override("separation", 18)
	box.visible = false
	_body.add_child(box)
	b.pressed.connect(func() -> void:
		if box.get_child_count() == 0:
			for t: String in texts.call():
				box.add_child(_label(t.strip_edges(), 17, 500, Color(TEXT, 0.8), "en"))
		box.visible = not box.visible)


## На кнопке языка встречаются два письма: язык игры и название языка документа.
func _mixed_font() -> Font:
	var f := (_font(800) as FontVariation).duplicate() as FontVariation
	var extra := Loc.script_font(lang)
	if extra != null:
		var fb: Array[Font] = f.fallbacks.duplicate()
		fb.append(extra)
		f.fallbacks = fb
	return f


func _banner(text: String) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.45, 0.27, 0.02, 0.55)
	sb.border_color = Color("ffb347")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(14)
	pc.add_theme_stylebox_override("panel", sb)
	pc.add_child(_label(text, 20, 700, Color("ffd9a0")))
	return pc


func _pick_language() -> void:
	var p := LanguagePanel.new()
	p.doc_lang = lang
	p.picked.connect(func(code: String) -> void:
		lang = Legal.best_language(doc_id, code)
		_build.call_deferred())
	add_child(p)


func _confirm_delete() -> void:
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(o)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	var v := UIKit.center_panel(o, 580)
	var t := UIKit.label(Loc.t("DEL_CONFIRM_TITLE"), 38, 900, Color("ff6b81"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.fit_text(t)
	v.add_child(t)
	var d := UIKit.label(Loc.t("DEL_CONFIRM_TEXT"), 24, 600)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var no := UIKit.button(Loc.t("DEL_NO"), 28, true)
	var yes := UIKit.button(Loc.t("DEL_YES"), 28)
	yes.name = "DeleteYes"
	for b: Button in [no, yes]:
		b.custom_minimum_size = Vector2(0, 84)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
	no.pressed.connect(o.queue_free)
	yes.pressed.connect(func() -> void:
		SaveManager.wipe()
		GameManager.go_to_menu())


func close() -> void:
	closed.emit()
	queue_free()
