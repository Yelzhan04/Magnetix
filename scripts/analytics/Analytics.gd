extends Node
## Autoload Analytics: список событий и их параметров. Правила:
##  * без согласия игрока событие отбрасывается (не копится на потом);
##  * уходят только параметры из списка ниже — лишнее вырезается;
##  * никаких имён, почты, идентификаторов устройства и точного местоположения. session_id —
##    случайное число на один запуск, нигде не сохраняется.

const EVENTS := {
	"app_open": {},
	"session_start": {},
	"session_end": {"duration_s": TYPE_INT},
	"level_start": {"level_id": TYPE_STRING, "world": TYPE_STRING, "mode": TYPE_STRING},
	"level_complete": {"level_id": TYPE_STRING, "mode": TYPE_STRING, "stars": TYPE_INT, "time_s": TYPE_INT, "coins": TYPE_INT},
	"level_fail": {"level_id": TYPE_STRING, "mode": TYPE_STRING, "reason": TYPE_STRING, "progress_pct": TYPE_INT},
	"run_start": {"world": TYPE_STRING, "weekly": TYPE_BOOL},
	"run_end": {"meters": TYPE_INT, "coins": TYPE_INT, "reason": TYPE_STRING, "continued": TYPE_BOOL},
	"coin_earn": {"source": TYPE_STRING, "amount": TYPE_INT, "balance": TYPE_INT},
	"coin_spend": {"sink": TYPE_STRING, "amount": TYPE_INT, "balance": TYPE_INT},
	"skin_purchase": {"item_id": TYPE_STRING, "category": TYPE_STRING, "rarity": TYPE_STRING, "price": TYPE_INT},
	"collection_complete": {"collection_id": TYPE_STRING},
	"reward_offer": {"placement": TYPE_STRING},
	"reward_completed": {"placement": TYPE_STRING},
	"purchase_start": {"product_id": TYPE_STRING},
	"purchase_success": {"product_id": TYPE_STRING},
}
## Вид согласия в legal.json → optional_consents. Согласие действует, пока не сменилась старшая
## версия политики конфиденциальности (Legal.consent): перед подключением сервиса её меняют.
const CONSENT := "analytics"

var sink: AnalyticsSink
var _session := 0
var _started := 0
var _active := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_session = rng.randi()
	track("app_open")
	_begin()


func consent() -> bool:
	return Legal.consent(CONSENT)


## Отправить событие. false — отброшено (нет согласия, получателя или события в списке).
func track(event: String, params: Dictionary = {}) -> bool:
	if not EVENTS.has(event):
		push_warning("[Analytics] неизвестное событие " + event)
		return false
	if sink == null or not consent():
		return false
	var clean := {}
	var schema: Dictionary = EVENTS[event]
	for key in schema:
		if params.has(key):
			match int(schema[key]):
				TYPE_INT: clean[key] = int(params[key])
				TYPE_BOOL: clean[key] = bool(params[key])
				_: clean[key] = str(params[key]).left(64)
	sink.send({"event": event, "params": clean, "session_id": _session,
			"app_version": str(ProjectSettings.get_setting("application/config/version", "")),
			"platform": OS.get_name(), "ts": int(Time.get_unix_time_from_system())})
	return true


func _begin() -> void:
	if _active:
		return
	_active = true
	_started = Time.get_ticks_msec()
	track("session_start")


func _end() -> void:
	if not _active:
		return
	_active = false
	track("session_end", {"duration_s": (Time.get_ticks_msec() - _started) / 1000})


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST:
			_end()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			_begin()
