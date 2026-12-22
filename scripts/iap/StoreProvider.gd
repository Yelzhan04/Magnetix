class_name StoreProvider
extends RefCounted
## Интерфейс платформенного магазина (App Store / Google Play). Эта базовая реализация —
## «покупки недоступны»: SDK не подключён, товары и цены в игре не показываются.
##
## Подключение (после согласования): наследник переопределяет методы и вызывает сигналы.
## Цена берётся только из магазина. status: "purchased", "deferred" (ждёт одобрения),
## "cancelled", "failed"; error — см. StoreService.ERRORS.

signal products_loaded(products: Array)                          # [{id, price_text}]
signal products_failed(error: String)
signal purchase_updated(product_id: String, status: String, transaction_id: String, error: String)
signal restore_finished(purchases: Array, error: String)         # [{id, transaction_id}]


func is_supported() -> bool:
	return false


func fetch(_ids: Array) -> void:
	pass


func purchase(_product_id: String) -> void:
	pass


func restore() -> void:
	pass


## Сообщить магазину, что товар выдан (после сохранения), иначе он придёт снова.
func finish(_transaction_id: String) -> void:
	pass


## Проверка покупки перед выдачей. Настоящий провайдер проверяет чек (лучше на сервере).
func verify(_product_id: String, transaction_id: String) -> bool:
	return transaction_id != ""
