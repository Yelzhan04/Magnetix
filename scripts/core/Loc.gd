@tool
class_name Loc
extends RefCounted
## Языки игры. Тексты: locale/*.csv (одна таблица на все языки), список языков: locale/languages.json.
##   Loc.t("BTN_DONE", {"n": 5})   текст на текущем языке ({n} заменяется значением);
##   Loc.bind(node, func)     выполнить func сейчас и при каждой смене языка, пока node жив;
##   Loc.card(...)            строка на рисованной карточке: сжимается по ширине, в арабском — справа;
##   Loc.set_language("de")   сменить язык (сразу и навсегда), "auto" — язык устройства.
## Как добавить язык: tools/i18n/README.md.

const LIST_PATH := "res://locale/languages.json"
const AUTO := "auto"

class Bus extends RefCounted:
	signal changed

static var bus := Bus.new()
static var _langs: Array = []
static var _fallback := "en"
static var _lang := ""
static var _script_fonts := {}      # путь -> Font
static var _sign_fonts := {}        # язык -> Font (объёмные надписи на трассе)


# --- Список языков -------------------------------------------------------------

static func languages() -> Array:
	if _langs.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST_PATH))
		if d is Dictionary:
			_langs = d.get("languages", [])
			_fallback = str(d.get("fallback", "en"))
		if _langs.is_empty():
			push_error("[Loc] не удалось прочитать %s" % LIST_PATH)
			_langs = [{"code": "en", "name": "English"}]
	return _langs


static func info(code: String) -> Dictionary:
	for l in languages():
		if l["code"] == code:
			return l
	return languages()[0]


static func has_language(code: String) -> bool:
	for l in languages():
		if l["code"] == code:
			return true
	return false


## Язык игры для системного кода (pt_PT → pt, zh_Hans_KZ → zh_CN). Нет подходящего — английский.
static func match_locale(system: String) -> String:
	languages()
	var p := system.replace("-", "_").split("@")[0].split(".")[0].split("_", false)
	if p.is_empty():
		return _fallback
	var base := p[0].to_lower()
	if base in ["zh", "cmn", "yue"]:
		# Перевод сделан упрощёнными иероглифами. Традиционные (Тайвань, Гонконг) — другое письмо
		for x in p:
			if x.to_lower() in ["hant", "tw", "hk", "mo"]:
				return "zh_CN" if "Hans" in p else _fallback
		return "zh_CN"
	for l in languages():
		if str(l["code"]).split("_")[0] == base:
			return l["code"]
	return _fallback


static func device_language() -> String:
	return match_locale(OS.get_locale())


# --- Текущий язык ---------------------------------------------------------------

## Запуск: язык из настроек или с устройства. Вызывает SaveManager после загрузки сохранения.
static func start(setting: String) -> void:
	for a in OS.get_cmdline_user_args():   # QA: `--lang=ar`
		if a.begins_with("--lang="):
			setting = a.trim_prefix("--lang=")
	_apply(setting)


static func lang() -> String:
	if _lang == "":
		_apply(AUTO)
	return _lang


static func is_rtl() -> bool:
	return bool(info(lang()).get("rtl", false))


## Выбор в настройках: "auto" или код языка. Сохраняется и применяется сразу.
static func set_language(setting: String) -> void:
	SaveManager.set_setting("language", setting)
	_apply(setting)
	# Шрифты прежнего языка больше не нужны: иероглифы держат в памяти десятки мегабайт
	_script_fonts.clear()
	_sign_fonts.clear()
	for st in TrackStyles.all():
		st.forget_fonts()
	bus.changed.emit()


## Что выбрано в настройках: "auto" или код языка.
static func setting() -> String:
	var s := str(SaveManager.get_setting("language", AUTO))
	return s if has_language(s) else AUTO


static func _apply(setting_value: String) -> void:
	_lang = setting_value if has_language(setting_value) else device_language()
	# В вебе ja, ko и zh_CN не подключены заранее (см. write_project в tools/i18n/build.py)
	if not _lang in TranslationServer.get_loaded_locales():
		for f in ["ui", "gameplay", "content"]:
			TranslationServer.add_translation(load("res://locale/%s.%s.translation" % [f, _lang]))
	TranslationServer.set_locale(_lang)
	if OS.has_feature("web"):
		# страница загрузки (web/shell.html) берёт язык отсюда при следующем запуске
		var js := "try{localStorage.setItem('mx_lang','%s')}catch(e){}" % _lang if has_language(setting_value) \
				else "try{localStorage.removeItem('mx_lang')}catch(e){}"
		JavaScriptBridge.eval(js, true)


# --- Тексты ---------------------------------------------------------------------

static func t(key: String, params: Dictionary = {}) -> String:
	if _lang == "":
		_apply(AUTO)
	var s := str(TranslationServer.translate(key))
	if not params.is_empty():
		s = s.format(params)
	if _lang in ["ja", "zh_CN"]:
		return breakable(s)
	return num(s) if is_rtl() else s


## Есть ли такой ключ в таблицах.
static func has(key: String) -> bool:
	return str(TranslationServer.translate(key)) != key


## Числа со знаками («+50», «3 / 12») в письме справа налево переставились бы: «50+», «12 / 3».
## Окружаем их невидимыми знаками «слева направо» (LRI … PDI). В других языках текст не меняется.
## Без RegEx: в облегчённой веб-сборке этого модуля нет.
static func num(s: String) -> String:
	if not is_rtl():
		return s
	var out := ""
	var i := 0
	while i < s.length():
		var j := i
		if "+−×-".contains(s[i]) and i + 1 < s.length() and _is_digit(s[i + 1]):
			j = _skip_digits(s, i + 1)
		elif _is_digit(s[i]):
			j = _skip_digits(s, i)
			var k := j
			while k < s.length() and " /".contains(s[k]):
				k += 1
			if k < s.length() and _is_digit(s[k]) and s.substr(j, k - j).contains("/"):
				j = _skip_digits(s, k)
			else:
				out += s.substr(i, j - i)   # простое число и так читается верно
				i = j
				continue
		if j == i:
			out += s[i]
			i += 1
		else:
			out += "\u2066" + s.substr(i, j - i) + "\u2069"
			i = j
	return out


static func _is_digit(c: String) -> bool:
	return c >= "0" and c <= "9"


static func _skip_digits(s: String, from: int) -> int:
	var i := from
	while i < s.length() and (_is_digit(s[i]) or (".,%".contains(s[i]) and i > from and (s[i] == "%" or (i + 1 < s.length() and _is_digit(s[i + 1]))))):
		i += 1
	return i


## Прописные буквы с учётом языка: в турецком i → İ.
static func upper(s: String) -> String:
	if lang() == "tr":
		s = s.replace("i", "İ").replace("ı", "I")
	return s.to_upper()


## Подпись, которая сама обновляется при смене языка: fn вызывается сейчас и потом, пока node жив.
static func bind(node: Node, fn: Callable) -> void:
	fn.call()
	var ref: WeakRef = weakref(node)
	var holder := {}
	holder["cb"] = func() -> void:
		var n: Object = ref.get_ref()
		if n == null or not is_instance_valid(n) or (n as Node).is_queued_for_deletion():
			bus.changed.disconnect(holder["cb"])
			holder.clear()
		else:
			fn.call()
	bus.changed.connect(holder["cb"])


const ZWSP := "\u200b"
## Знаки, которые нельзя оставлять в конце строки и переносить в начало следующей.
const NO_END := "［（「『【〔《〈“‘([{+-＋"
const NO_START := "］、。，．・：；！？）」』】〕》〉”’)]}%!?:;,.ーぁぃぅぇぉっゃゅょァィゥェォッャュョヵヶ々…"

## Японский и китайский пишут без пробелов. Движок в готовой сборке переносит строки только
## по пробелам (словари ICU весят 4 МБ), поэтому места переноса отмечаем невидимым пробелом.
static func breakable(s: String) -> String:
	if s.length() < 10:
		return s
	var out := PackedStringArray()
	for i in s.length():
		var a := s[i]
		out.append(a)
		if i + 1 >= s.length():
			break
		var b := s[i + 1]
		if (_is_cjk(a) or _is_cjk(b)) and not NO_END.contains(a) and not NO_START.contains(b) \
				and not (_is_katakana(a) and _is_katakana(b)) and a != " " and b != " " and a != "\n" and b != "\n":
			out.append(ZWSP)
	return "".join(out)


static func _is_cjk(c: String) -> bool:
	var u := c.unicode_at(0)
	return (u >= 0x3000 and u <= 0x30FF) or (u >= 0x3400 and u <= 0x9FFF) or (u >= 0xFF00 and u <= 0xFFEF)


static func _is_katakana(c: String) -> bool:
	var u := c.unicode_at(0)
	return u >= 0x30A0 and u <= 0x30FF


## Разбить текст на строки не шире width (для рисованных карточек).
static func lines(text: String, f: Font, fs: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	for para in text.split("\n"):
		var line := ""
		for word in para.split(" ", false):
			var first := true
			for part in word.split(ZWSP, false):
				var glue := " " if first and line != "" else ""
				first = false
				if line != "" and text_width(f, line + glue + part, fs) > width:
					out.append(line)
					line = part
				else:
					line += glue + part
		if line != "":
			out.append(line)
	return out


# --- Размеры и направление --------------------------------------------------------

static func text_width(f: Font, text: String, fs: int) -> float:
	return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## Размер шрифта, при котором строка помещается в width (не меньше min_fs).
static func fit(f: Font, text: String, fs: int, width: float, min_fs: int = 12) -> int:
	if width <= 0.0 or text == "":
		return fs
	var w := text_width(f, text, fs)
	if w <= width:
		return fs
	fs = maxi(min_fs, int(fs * width / w))
	while fs > min_fs and text_width(f, text, fs) > width:
		fs -= 1
	return fs


## Строка на рисованной карточке шириной card_w. at.x — отступ от начала строки (слева, а в
## арабском справа), max_w — сколько места есть: длинный перевод становится мельче.
static func card(ci, card_w: float, f: Font, at: Vector2, text: String, max_w: float, fs: int, col: Color,
		outline: int = 0, outline_col: Color = Color.BLACK) -> void:
	fs = fit(f, text, fs, max_w)
	var p := at
	if is_rtl():
		p.x = card_w - at.x - text_width(f, text, fs)
	if outline > 0:
		ci.draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, outline_col)
	ci.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## Зеркальный x для значка шириной w на карточке шириной card_w (в арабском).
static func mx(card_w: float, x: float, w: float = 0.0) -> float:
	return card_w - x - w if is_rtl() else x


# --- Шрифты -----------------------------------------------------------------------

## Дополнительный шрифт языка (иероглифы, хангыль, арабское письмо) или null.
static func script_font(code: String) -> Font:
	var path := str(info(code).get("font", ""))
	if path == "":
		return null
	if not _script_fonts.has(path):
		_script_fonts[path] = load(path)
	return _script_fonts[path]


## Шрифт названия языка в списке: каждое название — своим письмом.
static func name_font(code: String, weight: int = 800) -> Font:
	return TrackStyles.current().font(weight, code)


## Шрифт объёмных надписей на трассе (меши): без вариаций насыщенности. Буквы полюсов, стрелки
## и TNT на всех языках рисует латинский шрифт: из контура N в шрифтах CJK меш не строится.
static func sign_font(text: String = "") -> Font:
	if text != "" and Array(text.to_utf32_buffer().to_int32_array()).max() < 128:
		return load("res://assets/fonts/RussoOne-Regular.ttf")
	var code := lang()
	if not _sign_fonts.has(code):
		var base: Font = load("res://assets/fonts/RussoOne-Regular.ttf")
		var extra := script_font(code)
		if extra != null:
			base = extra
		elif code == "kk":   # в Russo One нет казахских букв
			base = TrackStyles.all()[0].font(900, code)
		_sign_fonts[code] = base
	return _sign_fonts[code]
