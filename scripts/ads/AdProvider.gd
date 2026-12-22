class_name AdProvider
extends RefCounted
## Интерфейс рекламной сети (rewarded). Эта базовая реализация — «рекламы нет»: SDK не
## подключён, поэтому кнопки с роликами в игре не показываются.
##
## Подключение SDK (после отдельного согласования): наследник переопределяет методы и вызывает
## сигналы. token — номер показа, его нужно вернуть без изменений.
## Награда выдаётся ТОЛЬКО после reward_confirmed, то есть после подтверждения самой сети.

signal loaded(placement: String)
signal load_failed(placement: String, reason: String)   # reason: "offline" или любое другое
signal reward_confirmed(placement: String, token: int)
signal closed(placement: String, token: int)
signal show_failed(placement: String, token: int, reason: String)


func is_supported() -> bool:
	return false


func is_online() -> bool:
	return true


func load_ad(_placement: String) -> void:
	pass


func show_ad(_placement: String, _token: int) -> void:
	pass
