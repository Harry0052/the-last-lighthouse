class_name WatchHud
extends Control
## The night watch's fixed controls. Top: the night's name, how many ships
## are home against how many are needed (with one small mark per ship), the
## lamp oil, and pause. Bottom, under the thumb: one line saying what to do,
## and the BEAM button (hold it to throw the light further, through fog).

signal pause_pressed
signal beam_changed(on: bool)

var beam_button: KitButton

var _top: Control
var _bottom: Control
var _title: Label
var _tally: Label
var _marks: Control
var _oil: Control
var _hint: Label
var _float_host: Control
var _states: Array = []
var _oil_frac: float = 1.0
var _boosting: bool = false
var _clock: float = 0.0
var _banner_at: float = -100.0
var _banner_slot: int = 0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_float_host = Control.new()
	_float_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_float_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_float_host)
	var safe := UI.safe_area(10.0, 560.0)
	add_child(safe)
	var col := UI.vbox(6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(col)
	_top = UI.vbox(6)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_top)
	var row := UI.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(row)
	var card := UI.card(10.0, Draw.alpha(Pal.PAPER, 0.94), false)
	card.name = "NightCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(card)
	var cc := UI.vbox(2)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(cc)
	_title = UI.label("", 16, Pal.INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	_title.name = "NightTitle"
	UI.fit(_title, 11)
	cc.add_child(_title)
	var trow := UI.hbox(6)
	trow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(trow)
	_tally = UI.label("", 14, Pal.INK_SOFT, true, HORIZONTAL_ALIGNMENT_LEFT)
	_tally.name = "TallyLabel"
	trow.add_child(_tally)
	_marks = Control.new()
	_marks.name = "ShipMarks"
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.custom_minimum_size = Vector2(0, 18)
	_marks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_marks.draw.connect(_draw_marks)
	trow.add_child(_marks)
	var pause := UI.icon_button("pause", 52.0, "secondary")
	pause.name = "PauseButton"
	pause.pressed.connect(func() -> void: pause_pressed.emit())
	row.add_child(pause)
	_oil = Control.new()
	_oil.name = "OilBar"
	_oil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_oil.custom_minimum_size = Vector2(0, 22)
	_oil.draw.connect(_draw_oil)
	_top.add_child(_oil)

	col.add_child(UI.spacer(true))

	_bottom = UI.hbox(10)
	_bottom.name = "BottomBar"
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_bottom)
	var hint_card := UI.card(10.0, Draw.alpha(Pal.OCEAN_DEEP, 0.78), false)
	hint_card.name = "HintCard"
	hint_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_card.size_flags_vertical = Control.SIZE_SHRINK_END
	_bottom.add_child(hint_card)
	_hint = UI.label("", 14, Pal.PAPER, true, HORIZONTAL_ALIGNMENT_LEFT)
	_hint.name = "HintLabel"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_card.add_child(_hint)
	beam_button = UI.button("BEAM", "primary", "bulb")
	beam_button.name = "BeamButton"
	beam_button.custom_minimum_size = Vector2(128, 84)
	beam_button.size_flags_vertical = Control.SIZE_SHRINK_END
	beam_button.button_down.connect(func() -> void: beam_changed.emit(true))
	beam_button.button_up.connect(func() -> void: beam_changed.emit(false))
	_bottom.add_child(beam_button)


func _process(delta: float) -> void:
	_clock += delta


func top_reserved() -> float:
	return _top.get_global_rect().end.y + 4.0 if _top != null else 130.0


func bottom_reserved() -> float:
	return _bottom.get_global_rect().position.y - 4.0 if _bottom != null else App.viewport_size().y - 100.0


func refresh(n: Night, hint: String) -> void:
	var title := "Night %d - %s" % [n.index + 1, str(n.def["name"])]
	if _title.text != title:
		_title.text = title
		UI.refit(_title)
	var home := n.rescued_ids().size()
	var tally := "Home %d - need %d" % [home, int(n.def["need"])]
	if _tally.text != tally:
		_tally.text = tally
	var states: Array = []
	for sh in n.ships:
		states.append(str(sh["state"]))
	if states != _states:
		_states = states
		_marks.queue_redraw()
	var frac := n.fuel / maxf(0.01, n.fuel_max)
	if absf(frac - _oil_frac) > 0.002 or n.boosting != _boosting:
		_oil_frac = frac
		_boosting = n.boosting
		_oil.queue_redraw()
	if _hint.text != hint:
		_hint.text = hint


func _draw_marks() -> void:
	var r := 7.0
	var x := r + 2.0
	var y := _marks.size.y * 0.5
	for st in _states:
		var c := Vector2(x, y)
		match str(st):
			"rescued":
				ShipArt.mark(_marks, c, r, "home")
			"wrecked":
				ShipArt.mark(_marks, c, r, "wreck")
			"sailing":
				Draw.ring(_marks, c, r - 1.0, Pal.INK, 2.0)
				_marks.draw_circle(c, r * 0.35, Pal.LANTERN_DEEP)
			_:
				Draw.ring(_marks, c, r - 1.0, Pal.INK_SOFT, 1.5)
		x += r * 2.0 + 4.0


func _draw_oil() -> void:
	var r := Rect2(Vector2.ZERO, _oil.size)
	Draw.rounded_rect(_oil, r, Draw.alpha(Pal.OCEAN_DEEP, 0.75), r.size.y * 0.5)
	# a drop: the oil
	var c := Vector2(13.0, r.size.y * 0.5)
	_oil.draw_circle(c + Vector2(0, 2), 5.0, Pal.LANTERN)
	Draw.triangle(_oil, c + Vector2(0, -7), c + Vector2(-4.6, 1), c + Vector2(4.6, 1), Pal.LANTERN)
	var bar := Rect2(26.0, 5.0, r.size.x - 32.0, r.size.y - 10.0)
	Draw.rounded_rect(_oil, bar, Draw.alpha(Pal.MIST, 0.25), bar.size.y * 0.5)
	var fill := Rect2(bar.position, Vector2(bar.size.x * clampf(_oil_frac, 0.0, 1.0), bar.size.y))
	if fill.size.x > 1.0:
		Draw.rounded_rect(_oil, fill, Pal.LANTERN_PALE if _boosting else Pal.LANTERN, bar.size.y * 0.5)


func pop(screen_pos: Vector2, text: String, color: Color, size_px: float = 18.0) -> void:
	var sz := App.viewport_size()
	var p := Vector2(clampf(screen_pos.x, 60.0, sz.x - 60.0), clampf(screen_pos.y, top_reserved() + 16.0, sz.y - 140.0))
	Fx.float_text(_float_host, p, text, color, size_px, 40.0, Pal.OCEAN_DEEP)


func banner(text: String, color: Color, size_px: float = 22.0) -> void:
	var sz := App.viewport_size()
	_banner_slot = (_banner_slot + 1) % 3 if _clock - _banner_at < 1.3 else 0
	_banner_at = _clock
	Fx.float_text(_float_host, Vector2(sz.x * 0.5, top_reserved() + 34.0 + 34.0 * float(_banner_slot)), text, color, size_px, 22.0, Pal.OCEAN_DEEP)
