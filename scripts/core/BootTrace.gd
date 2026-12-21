class_name BootTrace
extends RefCounted
## QA: метки времени запуска игры (с начала работы движка, мс) — где тратится время до меню.
## Включается: `-- --boot-trace` на ПК, `?boot=1` в браузере. Печатает `BOOT: <метка> <мс>`.

static var _on := -1


static func mark(what: String) -> void:
	if _on < 0:
		_on = 1 if "--boot-trace" in OS.get_cmdline_user_args() else 0
		if OS.has_feature("web"):
			var q: Variant = JavaScriptBridge.eval("location.search", true)
			if typeof(q) == TYPE_STRING and "boot=1" in str(q):
				_on = 1
	if _on == 1:
		print("BOOT: %s %d" % [what, Time.get_ticks_msec()])
