class_name Legal
extends RefCounted
## Юридические документы и согласия.
##   legal/legal.json          версии, дата, данные издателя, статус (draft / final);
##   legal/<язык>/<id>.md      тексты (простая разметка: #, ##, -, абзацы, {{ПОЛЕ}}).
## Пока документы — черновик, согласие не запрашивается и не записывается: принимать нечего.
## Согласия лежат в сохранении: {"terms": {"version", "date", "lang"}}; необязательные (аналитика,
## реклама) — отдельно, по одному переключателю, список optional_consents в legal.json.

const DIR := "res://legal/"

static var _cfg: Dictionary = {}


static func config() -> Dictionary:
	if _cfg.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "legal.json"))
		if d is Dictionary:
			_cfg = d
		else:
			push_error("[Legal] не удалось прочитать legal.json")
			_cfg = {"status": "draft", "documents": [], "fields": {}}
	return _cfg


static func documents() -> Array:
	return config().get("documents", [])


static func document(id: String) -> Dictionary:
	for d in documents():
		if d["id"] == id:
			return d
	return {}


static func title(id: String) -> String:
	return Loc.t("LEGAL_DOC_" + id.to_upper())


## Незаполненные поля (имена). Пусто — все сведения об издателе внесены.
static func blanks() -> Array[String]:
	var out: Array[String] = []
	var fields: Dictionary = config().get("fields", {})
	for k in fields:
		if str(fields[k]).strip_edges() == "":
			out.append(str(k))
	return out


## Документы действуют: статус final, все поля заполнены и указана дата.
static func is_final() -> bool:
	return str(config().get("status", "draft")) == "final" and blanks().is_empty() and effective_date() != ""


static func effective_date() -> String:
	return str(config().get("effective_date", "")).strip_edges()


## Перевод проверен юристом (исходный язык считается проверенным вместе со статусом final).
static func is_reviewed(lang: String) -> bool:
	return lang == str(config().get("source_language", "en")) or lang in (config().get("reviewed_languages", []) as Array)


## Язык документа: язык игры, если текст есть, иначе исходный.
static func best_language(id: String, lang: String) -> String:
	return lang if FileAccess.file_exists("%s%s/%s.md" % [DIR, lang, id]) else str(config().get("source_language", "en"))


## Абзацы документа: [{"kind": "h1" | "h2" | "li" | "p", "text": String}].
static func paragraphs(id: String, lang: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw := FileAccess.get_file_as_string("%s%s/%s.md" % [DIR, lang, id])
	if raw == "":
		push_error("[Legal] нет текста %s/%s.md" % [lang, id])
	for line in fill(raw).split("\n"):
		var s := line.strip_edges()
		if s == "":
			continue
		var kind := "p"
		if s.begins_with("## "):
			kind = "h2"
			s = s.substr(3)
		elif s.begins_with("# "):
			kind = "h1"
			s = s.substr(2)
		elif s.begins_with("- "):
			kind = "li"
			s = s.substr(2)
		out.append({"kind": kind, "text": Loc.breakable(s) if lang in ["ja", "zh_CN"] else s})
	return out


## Подставить сведения об издателе; пустые — видимой пометкой «не заполнено».
static func fill(text: String) -> String:
	var fields: Dictionary = config().get("fields", {})
	for k in fields:
		var v := str(fields[k]).strip_edges()
		if v == "":
			v = Loc.t("LEGAL_BLANK", {"field": Loc.t("LEGAL_FIELD_" + str(k))})
		text = text.replace("{{%s}}" % k, v)
	return text


## Адрес документа на сайте или "" (открываем только действующие документы).
static func web_url(id: String, lang: String) -> String:
	var base := str(config().get("website", "")).strip_edges()
	if base == "" or not is_final() or document(id).is_empty():
		return ""
	return "%s/%s/%s.html" % [base.trim_suffix("/"), lang, id]


# --- Принятие условий ----------------------------------------------------------------

static func _major(v: String) -> int:
	return int(v.split(".")[0])


## Документы, которые нужно принять сейчас (новые или существенно изменённые).
static func pending() -> Array[String]:
	var out: Array[String] = []
	if not is_final():
		return out
	for d in documents():
		if d.get("role", "") != "accept":
			continue
		var rec := acceptance(d["id"])
		if rec.is_empty() or _major(str(rec.get("version", "0"))) < _major(str(d["version"])):
			out.append(str(d["id"]))
	return out


## Запись о принятии {"version", "date", "lang"} или пустой словарь.
static func acceptance(id: String) -> Dictionary:
	return (SaveManager.data.get("legal", {}) as Dictionary).get(id, {})


## Игрок нажал кнопку принятия. Пишется только для действующих документов.
static func accept_pending() -> void:
	var ids := pending()
	if ids.is_empty():
		return
	var rec: Dictionary = SaveManager.data.get("legal", {})
	for id in ids:
		rec[id] = {"version": str(document(id)["version"]), "date": Time.get_date_string_from_system(), "lang": best_language(id, Loc.lang())}
	SaveManager.data["legal"] = rec
	SaveManager.save_game()


# --- Необязательные согласия --------------------------------------------------------------

## Виды согласий этой сборки ("analytics", "ads"). Пусто — таких модулей в игре нет.
static func optional_consents() -> Array:
	return config().get("optional_consents", [])


## Разрешено ли. По умолчанию — нет; модуль обязан спросить это перед запуском.
## Согласие дано под конкретную политику конфиденциальности: сменилась её старшая версия —
## прежний ответ больше не считается, игрок решает заново.
static func consent(kind: String) -> bool:
	var rec: Dictionary = (SaveManager.data.get("consents", {}) as Dictionary).get(kind, {})
	return kind in optional_consents() and bool(rec.get("on", false)) and _major(str(rec.get("version", "0"))) >= _major(str(document("privacy").get("version", "0")))


static func set_consent(kind: String, on: bool) -> void:
	var all: Dictionary = SaveManager.data.get("consents", {})
	all[kind] = {"on": on, "date": Time.get_date_string_from_system(), "version": str(document("privacy").get("version", ""))}
	SaveManager.data["consents"] = all
	SaveManager.save_game()
	SaveManager.settings_changed.emit()
