extends Node
## Autoload Store: товары за деньги, состояния покупки, восстановление, защита от повторной
## выдачи. Без подключённого магазина всё «недоступно»: кнопок, цен и «успешных» покупок нет.

signal changed

const PATH := "res://data/shop/products.json"
enum State { UNAVAILABLE, AVAILABLE, PURCHASING, DEFERRED, OWNED, ERROR }
const ERRORS := ["cancelled", "network", "not_allowed", "invalid_product", "verification", "unknown"]

var provider: StoreProvider
var restoring := false
var restore_error := ""
var last_error := {}     # product_id → вид ошибки
var _products: Array = []
var _prices := {}        # product_id → цена строкой от магазина
var _saved := true       # последняя выдача записана на диск
var _pending := {}       # product_id → State


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		_products = parsed.get("products", [])
	set_provider(StoreProvider.new())


func set_provider(p: StoreProvider) -> void:
	provider = p
	_prices.clear()
	_pending.clear()
	last_error.clear()
	restoring = false
	p.products_loaded.connect(func(list: Array) -> void:
		for x in list:
			_prices[str(x["id"])] = str(x["price_text"])
		changed.emit())
	p.products_failed.connect(func(error: String) -> void:
		last_error[""] = error
		changed.emit())
	p.purchase_updated.connect(_on_purchase)
	p.restore_finished.connect(_on_restore)
	if p.is_supported():
		p.fetch(products().map(func(x: Dictionary) -> String: return str(x["id"])))


func supported() -> bool:
	return provider.is_supported()


## Товары на продажу. Отложенные (hold) не показываются и не покупаются, но восстановятся.
func products() -> Array:
	return _products.filter(func(x: Dictionary) -> bool: return not bool(x.get("hold", false)))


func product(id: String) -> Dictionary:
	for x in _products:
		if x["id"] == id:
			return x
	return {}


func price_text(id: String) -> String:
	return str(_prices.get(id, ""))


func has_entitlement(name: String) -> bool:
	return name in SaveManager.data["iap"]["entitlements"]


## Постоянный товар уже выдан.
func owned(id: String) -> bool:
	var p := product(id)
	if p.is_empty() or p["type"] != "non_consumable":
		return false
	var g: Dictionary = p["grants"]
	if g.has("entitlement") and not has_entitlement(str(g["entitlement"])):
		return false
	for item in g.get("items", []):
		if not Cosmetics.owns(str(item)):
			return false
	return has_entitlement("product:" + id) or g.has("entitlement") or not g.has("coins")


func state(id: String) -> int:
	if owned(id):
		return State.OWNED
	if not supported() or not _prices.has(id) or bool(product(id).get("hold", false)):
		return State.UNAVAILABLE
	if _pending.has(id):
		return _pending[id]
	return State.ERROR if last_error.has(id) else State.AVAILABLE


func buy(id: String) -> bool:
	if state(id) not in [State.AVAILABLE, State.ERROR]:
		return false
	last_error.erase(id)
	_pending[id] = State.PURCHASING
	Analytics.track("purchase_start", {"product_id": id})
	changed.emit()
	provider.purchase(id)
	return true


func restore() -> bool:
	if not supported() or restoring:
		return false
	restoring = true
	restore_error = ""
	changed.emit()
	provider.restore()
	return true


func _on_purchase(id: String, status: String, transaction_id: String, error: String) -> void:
	match status:
		"purchased":
			_pending.erase(id)
			if product(id).is_empty():
				last_error[id] = "invalid_product"
			elif not provider.verify(id, transaction_id):
				last_error[id] = "verification"
			else:
				if _grant(id, transaction_id, false):
					Analytics.track("purchase_success", {"product_id": id})
				if _saved:   # не записали на диск — магазин пришлёт покупку снова
					provider.finish(transaction_id)
		"deferred":
			_pending[id] = State.DEFERRED
		"cancelled":
			_pending.erase(id)
		_:
			_pending.erase(id)
			last_error[id] = error if error in ERRORS else "unknown"
	changed.emit()


func _on_restore(purchases: Array, error: String) -> void:
	restoring = false
	restore_error = error
	for x in purchases:
		var id := str(x.get("id", ""))
		var tx := str(x.get("transaction_id", ""))
		# восстанавливаются только постоянные товары: монеты повторно не выдаются
		if str(product(id).get("type", "")) == "non_consumable" and provider.verify(id, tx):
			_grant(id, tx, true)
			if _saved:
				provider.finish(tx)
	changed.emit()


## Выдать купленное один раз на транзакцию. true — что-то выдано впервые.
func _grant(id: String, transaction_id: String, restored: bool) -> bool:
	var iap: Dictionary = SaveManager.data["iap"]
	var seen: bool = transaction_id in iap["transactions"]
	var p := product(id)
	_saved = true
	if seen and (p["type"] == "consumable" or owned(id)):
		return false
	var g: Dictionary = p["grants"]
	var first: bool = not has_entitlement("product:" + id)
	if g.has("entitlement") and not has_entitlement(str(g["entitlement"])):
		iap["entitlements"].append(str(g["entitlement"]))
	for item in g.get("items", []):
		SaveManager.grant_item(str(item))
	# монеты даются только в момент покупки: восстановление (в том числе после переустановки)
	# их не повторяет, а из постоянного набора они выдаются один раз
	var coins := int(g.get("coins", 0))
	if p["type"] == "non_consumable":
		if first:
			iap["entitlements"].append("product:" + id)
		else:
			coins = 0
	if not seen:
		iap["transactions"].append(transaction_id)
	if coins > 0 and not restored:
		SaveManager.earn(coins, "iap")
	_saved = SaveManager.save_game()
	return true
