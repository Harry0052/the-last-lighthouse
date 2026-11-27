class_name HarborBackdrop
extends Control
## Behind the harbour menu: the night sea, the lighthouse on its rock and
## its beam sweeping slowly across the water. A still beam with reduced motion.

var area: Rect2 = Rect2(0, 0, 390, 844)
var _t: float = 0.0
var _night: Night
var _view: SeaView


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	# an empty night is all the sea view needs: the lamp, the cliffs, the harbour lights
	_night = Night.new(GameData.db(), 0)
	_night.reefs.clear()
	_night.ships.clear()
	_view = SeaView.new()
	_view.night = _night
	_view.show_routes = false
	add_child(_view)


func _process(delta: float) -> void:
	_t += delta
	var calm := App.reduced_motion()
	_view.calm = calm
	_view.bright_sea = bool(Save.setting("bright_sea", false))
	_view.area = area
	_night.angle = -18.0 if calm else sin(_t * 0.35) * 55.0
