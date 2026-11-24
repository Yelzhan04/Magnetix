class_name NearMiss
extends RefCounted
## «Near Miss»: шар пролетел совсем рядом с опасностью и не задел её.
## Засчитывается один раз за пролёт, когда шар отдаляется.

const MARGIN := 30.0

var _close := false
var _touched := false
var _player: MagnetBall


func player(n: Node) -> MagnetBall:
	if _player == null or not is_instance_valid(_player):
		_player = n.get_tree().get_first_node_in_group(&"player") as MagnetBall
	return _player


func touched() -> void:
	_touched = true


func track(source: Node, clear: float, pl: MagnetBall) -> void:
	if clear <= 0.0:
		_touched = true
		_close = true
		return
	if clear < MARGIN:
		_close = true
	elif _close and clear > MARGIN * 2.5:
		if not _touched and not pl.health.is_invulnerable():
			var om := source.get_tree().get_first_node_in_group(&"obstacle_manager")
			if om:
				om.report_near_miss(source)
		_close = false
		_touched = false
