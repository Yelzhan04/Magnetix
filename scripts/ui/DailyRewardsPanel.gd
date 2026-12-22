class_name DailyRewardsPanel
extends Control
## Окно «Подарок дня»: семь дней по кругу, серия, анимация получения, возврат серии.

signal closed

var _cells: Array[DayCell] = []
var _streak: Label
var _note: Label
var _claim: Button
var _restore: Button
var _coins: UIKit.CoinCounter
var _v: VBoxContainer


class DayCell extends Control:
	var day := 0               # 0..6
	var state := 0             # 0 — впереди, 1 — получено, 2 — можно забрать
	var _t := 0.0

	func _init(d: int, w: float) -> void:
		day = d
		custom_minimum_size = Vector2(w, 130)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		if state == 2:
			queue_redraw()

	func _draw() -> void:
		_paint(self)

	func _paint(ci) -> void:
		var st := UIKit.st()
		var big := day == 6
		var gold := Color("ffd34d")
		var col: Color = gold if state == 2 or big else st.ui_accent
		var sb := UIKit.panel_style(col if state == 2 else Color(col, 0.45), 18)
		sb.bg_color = Color("3c3025") if state == 2 else (Color("0d2a26") if state == 1 else Color("091328"))
		if state == 2:
			sb.set_border_width_all(4)
			sb.shadow_color = Color(gold, 0.35 + 0.25 * sin(_t * 5.0))
			sb.shadow_size = 12
		ci.draw_style_box(sb, Rect2(Vector2.ZERO, size))
		var f := st.font(900)
		var head := Loc.t("GIFT_DAY", {"n": day + 1})
		var hs := Loc.fit(f, head, 18, size.x - 12.0, 10)
		ci.draw_string(f, Vector2((size.x - Loc.text_width(f, head, hs)) * 0.5, 28), head, HORIZONTAL_ALIGNMENT_LEFT, -1, hs, Color(st.ui_text, 0.85))
		var c := Vector2(size.x * 0.5, 66)
		if state == 1:
			UIKit.draw_icon(ci, "check", Rect2(c - Vector2(24, 24), Vector2(48, 48)), Color("2fe08a"))
		else:
			var s := 30.0 if big else 24.0
			if big:
				UIKit.draw_icon(ci, "crown", Rect2(c - Vector2(56, 22), Vector2(44, 44)), gold)
				c.x += 22
			UIKit.draw_icon(ci, "coin", Rect2(c - Vector2(s, s), Vector2(s, s) * 2.0), Color("ffc535"))
		var amount := Loc.num("+%d" % int(DailyRewards.REWARDS[day]))
		var fs := 22
		ci.draw_string(f, Vector2((size.x - f.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) * 0.5, 118), amount,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, gold if state != 1 else Color(gold, 0.55))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_v = UIKit.center_panel(self, 660)
	UIKit.ribbon_window(_v, Loc.t("GIFT_TITLE"), _close)
	_coins = UIKit.CoinCounter.new(34)
	_coins.alignment = BoxContainer.ALIGNMENT_CENTER
	_v.add_child(_coins)
	_streak = UIKit.label("", 24, 900, Color("29ffd1"))
	_streak.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_v.add_child(_streak)
	var widths := [[0, 1, 2, 3], [4, 5, 6]]
	for row_days in widths:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		_v.add_child(row)
		for d in row_days:
			var cell := DayCell.new(d, 290.0 if d == 6 else 140.0)
			row.add_child(cell)
			_cells.append(cell)
	_note = UIKit.label("", 20, 700, Color(UIKit.st().ui_text, 0.8))
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(580, 56)
	_v.add_child(_note)
	_restore = UIKit.button("", 26)
	_restore.custom_minimum_size = Vector2(0, 68)
	_restore.pressed.connect(func() -> void:
		if DailyRewards.restore():
			AudioManager.play("shield_break", -6.0, 1.4)
			_refresh())
	_v.add_child(_restore)
	_claim = UIKit.button("", 32, true)
	_claim.custom_minimum_size = Vector2(0, 86)
	_claim.pressed.connect(_on_claim)
	_v.add_child(_claim)
	_refresh()


func _refresh() -> void:
	var s := DailyRewards.state()
	for cell in _cells:
		cell.state = 1 if cell.day < int(s["claimed"]) else (2 if s["claimable"] and cell.day == int(s["slot"]) else 0)
		cell.queue_redraw()
	_streak.text = Loc.t("GIFT_STREAK", {"n": int(s["streak"])})
	_restore.visible = s["restorable"]
	if _restore.visible:
		_restore.text = Loc.t("GIFT_RESTORE", {"n": DailyRewards.RESTORE_PRICE})
		_restore.disabled = SaveManager.coins() < DailyRewards.RESTORE_PRICE
	_claim.disabled = not s["claimable"]
	_claim.text = Loc.t("GIFT_CLAIM", {"n": int(DailyRewards.REWARDS[int(s["slot"])])}) if s["claimable"] else Loc.t("GIFT_TOMORROW")
	if TimeGuard.rolled_back():
		_note.text = Loc.t("GIFT_CLOCK")
	elif s["missed"]:
		_note.text = Loc.t("GIFT_LOST", {"n": int(s["lost_streak"])})
	else:
		_note.text = Loc.t("GIFT_WEEK_ITEM" if not Cosmetics.owns(DailyRewards.WEEK_ITEM) else "GIFT_WEEK_COINS",
				{"n": DailyRewards.WEEK_EXTRA, "name": Catalog.title(Catalog.item(DailyRewards.WEEK_ITEM))})


func _on_claim() -> void:
	var got := DailyRewards.claim()
	if got.is_empty():
		return
	var cell := _cells[int(got["slot"])]
	AudioManager.play("powerup", -3.0)
	AudioManager.vibrate(25)
	_fly_coins(cell.global_position + cell.size * 0.5, 14 if int(got["slot"]) < 6 else 34)
	cell.pivot_offset = cell.size * 0.5
	var tw := cell.create_tween()
	tw.tween_property(cell, "scale", Vector2(1.18, 1.18), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(cell, "scale", Vector2.ONE, 0.2)
	_refresh()
	if got["item"] != "":
		AudioManager.play("perfect", -4.0)
		_note.text = Loc.t("GIFT_NEW_ITEM", {"name": Catalog.title(Catalog.item(str(got["item"])))})


## Монеты разлетаются из ячейки и слетаются к счётчику.
func _fly_coins(from: Vector2, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in count:
		var coin := UIKit.Icon.new("coin", Color("ffc535"), 40)
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(coin)
		coin.global_position = from - Vector2(20, 20)
		var spread := from + Vector2(rng.randf_range(-130, 130), rng.randf_range(-110, 60))
		var tw := coin.create_tween()
		tw.tween_property(coin, "global_position", spread, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.015 * i)
		tw.tween_property(coin, "global_position", _coins.global_position + _coins.size * 0.5 - Vector2(20, 20), 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		if i % 4 == 0:
			tw.tween_callback(func() -> void: AudioManager.play("coin", -10.0, 1.0 + i * 0.01))
		tw.tween_callback(coin.queue_free)


func _close() -> void:
	closed.emit()
	queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_close()
