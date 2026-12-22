class_name StorePanel
extends VBoxContainer
## Вкладка «Покупки» магазина. Открывается только при подключённом платформенном магазине.
## Цены — строкой из магазина, состояния — из Store; сама панель ничего не выдаёт.


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	Store.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	for c in get_children():
		c.queue_free()
	for p in Store.products():
		var id := str(p["id"])
		var state := Store.state(id)
		var g: Dictionary = p["grants"]
		var title := Loc.t(str(p["name"]), {"n": int(g.get("coins", 0)),
				"name": Catalog.title(Catalog.item(str(g["items"][0]))) if g.has("items") else ""})
		var b := UIKit.button("", 24, state == Store.State.AVAILABLE)
		b.custom_minimum_size = Vector2(0, 78)
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		var right := Store.price_text(id)
		match state:
			Store.State.OWNED: right = Loc.t("IAP_OWNED")
			Store.State.PURCHASING: right = Loc.t("IAP_PURCHASING")
			Store.State.DEFERRED: right = Loc.t("IAP_DEFERRED")
			Store.State.UNAVAILABLE: right = Loc.t("IAP_UNAVAILABLE")
		b.text = "%s  ·  %s" % [title, right]
		b.disabled = state not in [Store.State.AVAILABLE, Store.State.ERROR]
		b.pressed.connect(Store.buy.bind(id))
		UIKit.fit_text(b)
		add_child(b)
		if Store.last_error.has(id):
			_note(Loc.t("IAP_ERR_" + str(Store.last_error[id])), Color("ff7b8a"))
	var restore := UIKit.button(Loc.t("IAP_RESTORE"), 24)
	restore.custom_minimum_size = Vector2(0, 70)
	restore.disabled = Store.restoring
	restore.pressed.connect(Store.restore)
	add_child(restore)
	if Store.restore_error != "":
		_note(Loc.t("IAP_ERR_" + (Store.restore_error if Store.restore_error in Store.ERRORS else "unknown")), Color("ff7b8a"))


func _note(text: String, col: Color) -> void:
	var l := UIKit.label(text, 19, 700, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(l)
