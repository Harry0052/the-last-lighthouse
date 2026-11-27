extends Screen
## The night watch: The Last Lighthouse's game screen. Drag sideways anywhere
## on the sea to turn the beam (or tap the sea to point it there); hold BEAM
## to throw the light further and through fog, burning oil. The night runs
## on a fixed 1/60 s step and freezes when paused. When every ship is home or
## wrecked the night is paid once and the result says why.

const DRAG_START := 8.0
const TAP_SLOP := 14.0

var keeper: Keeper
var night: Night
## The rules again, under the name the shared soak bot looks for.
var sim: Variant
var view: SeaView
var hud: WatchHud
var autoplay: bool = false

var index: int = 0
var watch_id: int = 0
var ended: bool = false
var last_result: Dictionary = {}
var last_paid: Dictionary = {}

var _clock: SimClock = SimClock.new()
var _coach: Coach
var _burst: Burst
var _signal: PanelContainer
var _signal_name: Label
var _signal_text: Label
var _signal_left: float = 0.0
var _signal_queue: Array = []
var _press: Dictionary = {}
var _beam_held: bool = false
var _beam_index: int = -1
var _hint_override: String = ""
var _hint_left: float = 0.0
var _end_wait: float = -1.0
var _leaving: bool = false
var _tutorial_step: int = 0
var _tutorial_done_at: float = -1.0


func _enter() -> void:
	keeper = Progress.keeper(Save.data)
	sim = keeper
	index = clampi(int(screen_args.get("night", keeper.open_night())), 0, keeper.open_night())
	view = SeaView.new()
	view.name = "SeaView"
	view.bright_sea = bool(Save.setting("bright_sea", false))
	view.calm = App.reduced_motion()
	add_child(view)
	_burst = Burst.new()
	add_child(_burst)
	hud = WatchHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.pause_pressed.connect(func() -> void: App.pause())
	hud.beam_changed.connect(func(on: bool) -> void:
		# a mouse press (a touch is caught by _input, whichever finger it is)
		if _beam_index < 0 and _beam_held != on:
			_beam_held = on
			if night != null and not ended:
				Audio.play("beam_on" if on else "beam_off"))
	_build_signal()
	_coach = Coach.new()
	_coach.max_width = 260.0
	_coach.font_size = 16.0
	_coach.bubble_color = Pal.PAPER     # a light bubble: the sea behind it is dark
	_coach.text_color = Pal.INK
	add_child(_coach)
	App.set_state("TUTORIAL" if not bool(Save.data["tutorial_complete"]) else "PLAYING")
	Audio.play_music("watch")
	# the sea is there behind the briefing, with the night's reefs and fog, before the lamp is lit
	night = Night.new(GameData.db(), index, keeper.gear(), keeper.flags())
	view.night = night
	_layout()
	_before_night.call_deferred()


func _before_night() -> void:
	var c := keeper.pending_choice(index)
	if not c.is_empty():
		var m := LighthousePanels.choice(keeper, c)
		m.closed.connect(func(result: String) -> void:
			if result.begins_with("choose_"):
				var r := keeper.choose(c, result.substr(7))
				Save.flush()
				if bool(r["ok"]):
					Audio.play("page")
					if int(r["coins"]) > 0:
						App.toast("+%d coins" % int(r["coins"]))
					night = Night.new(GameData.db(), index, keeper.gear(), keeper.flags())
					view.night = night
					var said := Panels.text_modal("The radio", str(r["text"]))
					said.closed.connect(func(_res: String) -> void: _show_intro())
					App.push_modal(said)
					return
			_show_intro())
		App.push_modal(m)
		return
	_show_intro()


func _show_intro() -> void:
	var m := LighthousePanels.intro(keeper, index)
	m.closed.connect(func(result: String) -> void:
		if result == "start":
			_begin()
		elif result == "home":
			leave_to("home"))
	App.push_modal(m)


func _begin() -> void:
	if _leaving:
		return
	watch_id = keeper.begin_watch()
	Save.flush()
	night = Night.new(GameData.db(), index, keeper.gear(), keeper.flags())
	night.set_aim(0.0)
	if App.state == "TUTORIAL":
		# the guided night starts with the beam turned away, so the first touch is to find the flare
		night.set_aim(40.0)
		night.angle = 40.0
	view.night = night
	sim = night
	ended = false
	_clock.reset()
	Audio.play("lamp")
	App.haptic(15)


# ---- every frame ----------------------------------------------------------------------------
func _process(delta: float) -> void:
	if _leaving:
		return
	view.bright_sea = bool(Save.setting("bright_sea", false))
	view.calm = App.reduced_motion()
	if night != null and sim == night and not ended:
		if not autoplay:
			night.set_boost(_beam_held)
		var n := _clock.advance(delta)
		for i in n:
			if autoplay:
				KeeperPilot.act(night)
			night.step()
			if night.done:
				break
		for e in night.events:
			_on_event(e)
		night.events.clear()
		if night.done:
			_finish()
	if _end_wait >= 0.0:
		_end_wait -= delta
		if _end_wait < 0.0:
			_show_result()
	_layout()
	if night != null:
		hud.refresh(night, _hint())
	_update_signal(delta)
	_update_tutorial(delta)


func _layout() -> void:
	var vp := App.viewport_size()
	# the sea map fits between the bars: the lighthouse and the harbours are never under a button
	var top := hud.top_reserved() - 30.0
	view.area = Rect2(0.0, top, vp.x, maxf(200.0, hud.bottom_reserved() - top))


func _hint() -> String:
	if _hint_left > 0.0:
		_hint_left -= get_process_delta_time()
		return _hint_override
	if sim != night:
		return "Read the night's orders, then light the lamp."
	if ended:
		return "The night is over."
	for sh in night.sailing():
		if bool(sh["warned"]):
			return "%s is drifting onto a reef! Get the light on her." % str(sh["name"])
	if night.fuel <= 0.05:
		return "Out of oil: the beam is short until it creeps back."
	var lost := 0
	for sh in night.sailing():
		if not bool(sh["seen"]) and not bool(sh["auto"]):
			lost += 1
	if lost > 0:
		return "%d in the dark. Drag to turn the beam; hold BEAM to reach further and through fog." % lost
	return "Keep them in the light all the way to the green harbour lights."


func _say(text: String, secs: float = 3.5) -> void:
	_hint_override = text
	_hint_left = secs


# ---- touches ----------------------------------------------------------------------------------
## BEAM works with any finger: a player already dragging the beam with one finger holds BEAM
## with another. (A plain button only listens to the first finger.)
func _input(event: InputEvent) -> void:
	if _leaving or App.state == "PAUSED" or App.modal_count() > 0 or night == null or sim != night or ended:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var on_button := hud.beam_button.get_global_rect().grow(6.0).has_point(touch.position)
		if touch.pressed and on_button and _beam_index < 0:
			_beam_index = touch.index
			if not _beam_held:
				_beam_held = true
				Audio.play("beam_on")
				Fx.punch(hud.beam_button, 0.08, 0.15)
		elif not touch.pressed and touch.index == _beam_index:
			_beam_index = -1
			if _beam_held:
				_beam_held = false
				Audio.play("beam_off")


func _unhandled_input(event: InputEvent) -> void:
	if _leaving or App.state == "PAUSED" or App.modal_count() > 0 or night == null or sim != night or ended:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _press.is_empty() and touch.position.y < hud.bottom_reserved() + 4.0 and touch.position.y > hud.top_reserved() - 4.0:
				_press = {"index": touch.index, "from": touch.position, "aim0": night.aim, "dragging": false}
		elif not _press.is_empty() and touch.index == int(_press["index"]):
			var press := _press
			_press = {}
			if not bool(press["dragging"]) and touch.position.distance_to(press["from"]) <= TAP_SLOP:
				_aim_at(touch.position)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _press.is_empty() or drag.index != int(_press["index"]):
			return
		var dx := drag.position.x - (_press["from"] as Vector2).x
		if not bool(_press["dragging"]) and absf(dx) > DRAG_START:
			_press["dragging"] = true
		if bool(_press["dragging"]):
			night.set_aim(float(_press["aim0"]) + dx * float(GameData.db()["tuning"]["beam"]["drag_degrees_per_point"]))


## A tap on the sea points the beam at that spot.
func _aim_at(screen_pos: Vector2) -> void:
	var v := view.to_world(screen_pos) - night.lamp()
	night.set_aim(rad_to_deg(atan2(v.x, -v.y)))
	Audio.play("tap")


func _cancel_touch() -> void:
	_press = {}


# ---- what the rules report ----------------------------------------------------------------------
func _on_event(e: Dictionary) -> void:
	match str(e["type"]):
		"signal":
			var sh: Dictionary = night.ships[int(e["ship"])]
			Audio.play("signal")
			_queue_signal(str(sh["name"]), _signal_line(sh, "signal"))
			view.flare(int(e["ship"]))
		"flare":
			view.flare(int(e["ship"]))
			Audio.play("flare", -6.0)
		"caught":
			Audio.play("caught")
			App.haptic(10)
			var p := view.ship_screen(int(e["ship"]))
			if not App.reduced_motion():
				_burst.sparkle(p, Pal.LANTERN, 8)
		"warn":
			Audio.play("warn")
			App.haptic(30)
		"wreck":
			var sh: Dictionary = night.ships[int(e["ship"])]
			Audio.play("wreck")
			App.haptic(60)
			view.ship_ended(int(e["ship"]))
			var p := view.to_screen(e["pos"])
			_burst.dust(p, Pal.FOAM, 14)
			hud.banner("%s is on the rocks" % str(sh["name"]), Pal.RUST, 20.0)
			_queue_signal(str(sh["name"]), _signal_line(sh, "wreck"))
		"rescued":
			var sh: Dictionary = night.ships[int(e["ship"])]
			Audio.play("rescued")
			App.haptic(25)
			view.ship_ended(int(e["ship"]))
			var p := view.ship_screen(int(e["ship"]))
			if not App.reduced_motion():
				_burst.confetti(p, [Pal.LANTERN, Pal.SEA_GREEN, Pal.PAPER], 22)
			hud.banner("%s is home!" % str(sh["name"]), Pal.SEA_GREEN, 22.0)
			_queue_signal(str(sh["name"]), _signal_line(sh, "thanks"))
		"out_of_oil":
			Audio.play("nope")
			_say("The oil is spent. It creeps back while the beam rests.")
		"done":
			pass


## A ship's words: a traveller's own, or one of the general lines.
func _signal_line(sh: Dictionary, what: String) -> String:
	if not str(sh["traveler"]).is_empty():
		return str(keeper.traveler(str(sh["traveler"]))[what])
	var lines: Array = GameData.db()["ships"]["generic"][what]
	return str(lines[int(sh["id"]) % lines.size()])


# ---- the end of the night ---------------------------------------------------------------------------
func _finish() -> void:
	if ended:
		return
	ended = true
	_beam_held = false
	last_result = night.result()
	last_paid = keeper.bank(watch_id, last_result, night.ships)
	keeper.events.clear()
	Save.flush()
	_end_wait = 1.4


func _show_result() -> void:
	var won := bool(last_result["won"])
	Audio.play("win" if won else "lose")
	App.haptic(40 if won else 20)
	_cancel_touch()
	var m := LighthousePanels.result(keeper, night, last_result, last_paid)
	m.closed.connect(func(result: String) -> void:
		if result == "next":
			App.go("watch", {"night": keeper.open_night()})
		elif result == "retry":
			App.go("watch", {"night": index})
		elif result == "diary":
			leave_to("diary")
		else:
			leave_to("home"))
	App.push_modal(m)


# ---- the guide: three touches on the first night ---------------------------------------------------
func _update_tutorial(delta: float) -> void:
	if App.state != "TUTORIAL" or night == null or sim != night:
		_coach.hide_hint()
		return
	if App.modal_count() > 0:
		_coach.hide_hint()
		return
	var wren: Dictionary = night.ships[0]
	if str(wren["state"]) == "waiting":
		_coach.hide_hint()
		return
	if _tutorial_done_at >= 0.0:
		_tutorial_done_at += delta
		if _tutorial_done_at > 4.0:
			_coach.hide_hint()
			Save.data["tutorial_complete"] = true
			App.set_state("PLAYING")
			Save.flush()
		return
	if bool(wren["seen"]):
		_tutorial_done_at = 0.0
		_coach.gap = 60.0
		_coach.show_hint("Found her! Keep her lit all the way to the green harbour light", view.ship_screen(0), "none", "below")
		return
	var p := view.ship_screen(0)
	var v := night.ship_pos(wren) - night.lamp()
	var bearing := rad_to_deg(atan2(v.x, -v.y))
	var aimed := absf(bearing - night.angle) <= night.half_now() + 1.0
	if aimed and v.length() > night.range_now() and not _press.is_empty():
		return
	if aimed:
		var b := hud.beam_button
		_coach.gap = 70.0
		_coach.show_hint("She's beyond the plain beam. Hold BEAM to reach her", b.get_global_rect().get_center(), "hold", "above")
		return
	var lamp_y := view.to_screen(night.lamp()).y
	var from := Vector2(App.viewport_size().x * 0.5, minf(lamp_y - 120.0, hud.bottom_reserved() - 60.0))
	_coach.gap = 50.0
	_coach.show_hint("A flare! Drag sideways to turn the beam towards her", from, "drag_h", "above")


# ---- the radio card at the top --------------------------------------------------------------------
func _build_signal() -> void:
	_signal = UI.card(12.0, Draw.alpha(Pal.PAPER, 0.96))
	_signal.name = "SignalCard"
	_signal.visible = false
	_signal.mouse_filter = Control.MOUSE_FILTER_STOP
	var col := UI.vbox(2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signal.add_child(col)
	_signal_name = UI.label("", 15, Pal.OCEAN, true, HORIZONTAL_ALIGNMENT_LEFT)
	_signal_name.name = "SignalName"
	col.add_child(_signal_name)
	_signal_text = UI.label("", 14, Pal.INK, false, HORIZONTAL_ALIGNMENT_LEFT)
	_signal_text.name = "SignalText"
	_signal_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_signal_text)
	_signal.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			_signal_left = 0.0)
	add_child(_signal)


func _queue_signal(who: String, text: String) -> void:
	_signal_queue.append({"who": who, "text": text})


func _update_signal(delta: float) -> void:
	if _signal_left > 0.0:
		_signal_left -= delta
	if _signal_left <= 0.0:
		if _signal_queue.is_empty():
			_signal.visible = false
			return
		var next: Dictionary = _signal_queue.pop_front()
		_signal_name.text = "RADIO - %s" % str(next["who"])
		_signal_text.text = "\"%s\"" % str(next["text"])
		_signal.visible = true
		_signal_left = 5.5 if _signal_queue.is_empty() else 3.0
		Fx.rise_in(_signal, 0.0, 12.0, 0.2)
	var vp := App.viewport_size()
	var w := minf(vp.x - 24.0, 420.0)
	_signal.custom_minimum_size.x = w
	_signal.size = Vector2(w, 0.0)
	_signal.reset_size()
	_signal.position = Vector2((vp.x - w) * 0.5, hud.top_reserved() + 4.0)


# ---- leaving --------------------------------------------------------------------------------------------
func leave_to(screen: String) -> void:
	if _leaving:
		return
	_leaving = true
	_cancel_touch()
	Save.flush()
	App.go(screen, {})


func leave_to_home() -> void:
	leave_to("home")


func on_back() -> bool:
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_cancel_touch()
		_beam_held = false
		_beam_index = -1
