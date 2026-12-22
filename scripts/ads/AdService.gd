extends Node
## Autoload Ads: добровольная реклама за награду. Состояния, дневные лимиты и выдача награды.
## Сеть подключается через set_provider(); без неё всё «недоступно» и кнопок нет.

signal state_changed(placement: String, state: int)

enum State { UNAVAILABLE, IDLE, LOADING, READY, SHOWING, REWARDED, DISMISSED, ERROR, OFFLINE }

## Точки показа и сколько наград в день (0 — без дневного лимита, ограничено самим местом).
const PLACEMENTS := {
	"double_coins": 5,    # удвоить монеты после победы
	"continue_run": 3,    # одно продолжение INFINITE RUN за забег
	"quest_bonus": 3,     # ещё раз награда дневного задания
	"shop_gift": 3,       # бесплатные монеты в магазине
}
const SHOP_GIFT := 40

var provider: AdProvider
var _state := {}
var _token := 0
var _show := {}   # текущий показ: {placement, token, grant, key, rewarded, done}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_provider(AdProvider.new())


func set_provider(p: AdProvider) -> void:
	provider = p
	_state.clear()
	_show = {}
	p.loaded.connect(func(pl: String) -> void:
		if state(pl) == State.LOADING:
			_move(pl, State.READY))
	p.load_failed.connect(func(pl: String, reason: String) -> void:
		if state(pl) == State.LOADING:
			_move(pl, State.OFFLINE if reason == "offline" else State.ERROR))
	p.reward_confirmed.connect(_on_reward)
	p.closed.connect(_on_closed)
	p.show_failed.connect(func(pl: String, token: int, reason: String) -> void:
		if _current(pl, token):
			_show["done"] = true
			_move(pl, State.OFFLINE if reason == "offline" else State.ERROR))


func state(placement: String) -> int:
	return _state.get(placement, State.IDLE if provider.is_supported() else State.UNAVAILABLE)


func _move(placement: String, s: int) -> void:
	_state[placement] = s
	state_changed.emit(placement, s)


func _day() -> Dictionary:
	var a: Dictionary = SaveManager.data["ads"]
	var today := TimeGuard.today()
	if int(a.get("day", -1)) != today:
		a["day"] = today
		a["count"] = {}
	return a


func left_today(placement: String) -> int:
	return int(PLACEMENTS.get(placement, 0)) - int((_day()["count"] as Dictionary).get(placement, 0))


## Можно ли показывать кнопку: сеть подключена, лимит не выбран, ключ ещё не награждён.
func can_offer(placement: String, key: String = "") -> bool:
	return provider.is_supported() and placement in PLACEMENTS and left_today(placement) > 0 \
			and (key == "" or not key in SaveManager.data["ads"].get("keys", []))


## Начать загрузку ролика.
func load_ad(placement: String) -> void:
	if not provider.is_supported():
		_move(placement, State.UNAVAILABLE)
		return
	if state(placement) in [State.LOADING, State.READY, State.SHOWING]:
		return
	if not provider.is_online():
		_move(placement, State.OFFLINE)
		return
	_move(placement, State.LOADING)
	provider.load_ad(placement)


## Показать готовый ролик. grant вызывается не больше одного раза и только после
## подтверждения сети. key не даёт наградить дважды за одно и то же (забег, задание).
func show_ad(placement: String, grant: Callable, key: String = "") -> bool:
	if state(placement) != State.READY or not can_offer(placement, key):
		return false
	_token += 1
	_show = {"placement": placement, "token": _token, "grant": grant, "key": key, "rewarded": false, "done": false}
	_move(placement, State.SHOWING)
	provider.show_ad(placement, _token)
	return true


func _current(placement: String, token: int) -> bool:
	return not _show.is_empty() and _show["placement"] == placement and int(_show["token"]) == token and not _show["done"]


func _on_reward(placement: String, token: int) -> void:
	# Подтверждение может прийти и после закрытия ролика — награда всё равно одна
	if _show.is_empty() or _show["placement"] != placement or int(_show["token"]) != token or _show["rewarded"]:
		return
	_show["rewarded"] = true
	var a := _day()
	(a["count"] as Dictionary)[placement] = int((a["count"] as Dictionary).get(placement, 0)) + 1
	if str(_show["key"]) != "":
		var keys: Array = a.get("keys", [])
		keys.append(_show["key"])
		while keys.size() > 64:
			keys.pop_front()
		a["keys"] = keys
	SaveManager.save_game()
	Analytics.track("reward_completed", {"placement": placement})
	var grant: Callable = _show["grant"]
	if grant.is_valid():
		grant.call()
	if _show["done"]:
		_move(placement, State.REWARDED)


func _on_closed(placement: String, token: int) -> void:
	if not _current(placement, token):
		return
	_show["done"] = true
	_move(placement, State.REWARDED if _show["rewarded"] else State.DISMISSED)


## Кнопка с роликом для окон игры: сама загружает, показывает состояние и выдаёт награду.
## Возвращает null, если предлагать нечего (так всегда, пока сеть не подключена).
func offer_button(placement: String, text: String, grant: Callable, key: String = "") -> Button:
	if not can_offer(placement, key):
		return null
	Analytics.track("reward_offer", {"placement": placement})
	var b := UIKit.button(text, 24)
	b.custom_minimum_size = Vector2(0, 68)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	var update := func(pl: String, s: int) -> void:
		if pl != placement or not is_instance_valid(b):
			return
		b.disabled = s in [State.LOADING, State.SHOWING, State.REWARDED]
		match s:
			State.LOADING: b.text = Loc.t("AD_LOADING")
			State.OFFLINE: b.text = Loc.t("AD_OFFLINE")
			State.ERROR: b.text = Loc.t("AD_ERROR")
			State.DISMISSED: b.text = Loc.t("AD_DISMISSED")
			State.REWARDED: b.text = Loc.t("AD_REWARDED")
			_: b.text = text
	state_changed.connect(update)
	b.tree_exiting.connect(func() -> void: state_changed.disconnect(update))
	b.pressed.connect(func() -> void:
		if state(placement) == State.READY:
			show_ad(placement, grant, key)
		else:
			load_ad(placement))
	if state(placement) != State.READY:
		_state.erase(placement)
		load_ad(placement)
	update.call_deferred(placement, state(placement))
	return b
