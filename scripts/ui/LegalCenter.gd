class_name LegalCenter
extends Control
## Настройки → «Правовая информация»: список документов и необязательные разрешения.

signal closed


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var st := UIKit.st()
	var v := UIKit.center_panel(self, 620)
	var title := UIKit.label(Loc.t("LEGAL_TITLE"), 38, 900, st.ui_title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.fit_text(title)
	v.add_child(title)
	for d in Legal.documents():
		var id := str(d["id"])
		var b := UIKit.button(Legal.title(id), 27)
		b.name = "Doc_" + id
		b.custom_minimum_size = Vector2(0, 82)
		b.pressed.connect(func() -> void: open(self, id))
		v.add_child(b)
	# Необязательные разрешения: по одному переключателю, изменить можно в любой момент
	if Legal.optional_consents().is_empty():
		_note(v, Loc.t("LEGAL_NO_OPTIONAL"))
	else:
		add_consents(v)
	if not Legal.is_final():
		_note(v, Loc.t("LEGAL_DRAFT"), Color("ffb347") if st.ui_text.get_luminance() > 0.5 else Color("8a4f00"))
	else:
		for d in Legal.documents():
			var rec := Legal.acceptance(d["id"])
			if not rec.is_empty():
				_note(v, "%s: %s" % [Legal.title(d["id"]), Loc.t("LEGAL_ACCEPTED", {"v": rec["version"], "date": rec["date"]})])
	var back := UIKit.button(Loc.t("BTN_DONE"), 32, true)
	back.custom_minimum_size = Vector2(0, 84)
	back.pressed.connect(func() -> void:
		closed.emit()
		queue_free())
	v.add_child(back)


static func _note(v: Container, text: String, col: Color = Color(0, 0, 0, 0)) -> void:
	var l := UIKit.label(text, 20, 600, Color(UIKit.st().ui_text, 0.75) if col.a == 0.0 else col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)


static func add_consents(v: Container) -> void:
	for kind in Legal.optional_consents():
		v.add_child(UIKit.big_toggle(Loc.t("CONSENT_" + str(kind).to_upper()), Legal.consent(kind), func(on: bool) -> void:
			Legal.set_consent(kind, on)))


## Открыть документ на весь экран поверх parent.
static func open(parent: Node, id: String) -> LegalViewer:
	var w := LegalViewer.new()
	w.doc_id = id
	parent.add_child(w)
	return w
