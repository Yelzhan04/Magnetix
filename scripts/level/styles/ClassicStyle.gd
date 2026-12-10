@tool
class_name ClassicStyle
extends TrackStyle
## 1) Классика — исходный неоновый стиль (все значения по умолчанию из TrackStyle).


func _init() -> void:
	ui_accent_text = Color("06142a")   # Figma: тёмный текст на голубой кнопке
	id = "classic"
	title = "Классика"
	subtitle = "Неон и магниты"
