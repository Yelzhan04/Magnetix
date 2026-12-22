class_name LanguagePanel
extends Control
## Выбор языка: «Автоматически» и все языки, каждое название — своим письмом.
## Для игры (по умолчанию) выбор применяется сразу; для документа — задать picked и doc_lang.

signal closed
signal picked(code: String)

## Не пусто — выбираем язык документа (без «Автоматически»), текущий — doc_lang.
var doc_lang := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var v := UIKit.center_panel(self, 620)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 12)
	head.add_child(UIKit.Icon.new("globe", UIKit.st().ui_accent, 48))
	head.add_child(UIKit.label(Loc.t("LANG_DOC_TITLE" if doc_lang != "" else "LANG_TITLE"), 38, 900, UIKit.st().ui_title))
	v.add_child(head)
	var cur := doc_lang if doc_lang != "" else Loc.setting()
	if doc_lang == "":
		v.add_child(_row(Loc.AUTO, Loc.t("LANG_AUTO"), Loc.lang(), cur == Loc.AUTO))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	v.add_child(grid)
	for l in Loc.languages():
		grid.add_child(_row(l["code"], l["name"], l["code"], cur == l["code"]))
	var back := UIKit.button(Loc.t("BTN_DONE"), 32, true)
	back.custom_minimum_size = Vector2(0, 84)
	back.pressed.connect(close)
	v.add_child(back)


func _row(code: String, text: String, font_code: String, on: bool) -> Button:
	var b := UIKit.button(text, 28, on)
	b.name = "Lang_" + code
	b.custom_minimum_size = Vector2(0, 80)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.add_theme_font_override("font", UIKit.st().font(800, font_code))
	if on:
		b.add_child(UIKit.Icon.new("check", b.get_theme_color("font_color"), 34).pin(Vector2(16, -1), true))
	b.pressed.connect(func() -> void:
		if doc_lang != "":
			picked.emit(code)
			close()
		elif code != Loc.setting():
			Loc.set_language(code))
	return b


func close() -> void:
	closed.emit()
	queue_free()
