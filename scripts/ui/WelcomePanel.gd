class_name WelcomePanel
extends Control
## Первый запуск: язык (уже выбран по устройству, можно сменить) и одна кнопка «Продолжить».
## Условия появляются здесь, только когда документы действуют (Legal.is_final), и ещё раз после
## их существенного изменения. Политика конфиденциальности — отдельной строкой для ознакомления,
## необязательные разрешения — отдельными выключенными переключателями.


## Нужно ли показывать: новый игрок или есть непринятые условия.
static func needed() -> bool:
	var args := OS.get_cmdline_user_args()
	if "--qa-welcome" in args:
		return true
	if "--qa-save" in args or "--qa-journey" in args or "--autoplay" in args or "--test" in args:
		return false
	return not Legal.pending().is_empty() or SaveManager.is_new_player()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var st := UIKit.st()
	var pending := Legal.pending()
	var fresh := SaveManager.is_new_player() or pending.is_empty()
	var v := UIKit.center_panel(self, 600)
	v.add_theme_constant_override("separation", 18)
	var t := UIKit.label(Loc.t("WELCOME_TITLE" if fresh else "WELCOME_UPDATED"), 42, 900, st.ui_title)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.fit_text(t)
	v.add_child(t)
	if fresh:
		_text(v, Loc.t("WELCOME_LANG"), 24)
	var lb := UIKit.button(Loc.info(Loc.lang())["name"], 30)
	lb.name = "Language"
	lb.custom_minimum_size = Vector2(0, 84)
	lb.pressed.connect(func() -> void: add_child(LanguagePanel.new()))
	var globe := UIKit.Icon.new("globe", st.ui_accent, 44)
	lb.add_child(globe.pin(Vector2(20, -1)))
	v.add_child(lb)
	var go_text := Loc.t("BTN_CONTINUE")
	if not pending.is_empty():
		_text(v, Loc.t("WELCOME_TERMS", {"button": go_text}), 22)
		for id in pending:
			_link(v, id)
	if Legal.is_final():
		_text(v, Loc.t("WELCOME_PRIVACY"), 22)
		_link(v, "privacy")
		LegalCenter.add_consents(v)
	var go := UIKit.button(go_text, 34, true)
	go.name = "Continue"
	go.custom_minimum_size = Vector2(0, 92)
	go.pressed.connect(func() -> void:
		Legal.accept_pending()
		SaveManager.data["welcome_done"] = true
		SaveManager.save_game()
		queue_free())
	v.add_child(go)


func _text(v: Container, text: String, size: int) -> void:
	var l := UIKit.label(text, size, 600, Color(UIKit.st().ui_text, 0.88))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)


func _link(parent: Container, id: String) -> void:
	var b := UIKit.button(Legal.title(id), 22)
	b.custom_minimum_size = Vector2(0, 64)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void: LegalCenter.open(self, id))
	parent.add_child(b)
