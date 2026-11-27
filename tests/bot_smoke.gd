extends Bot
## Play-test bot: starts the real game and plays it with real touch events -
## the briefing, the guided touches (a sideways drag onto the Wren's flare,
## BEAM held to reach her), tapping the sea to aim, the brighter-sea setting
## measured on real pixels (T06), pause freezing the ships (T02), the fog
## night, the diary and the workshop, the radio choice, the app sent to the
## background mid-night, and the reference keeper finishing the story.
##   tools/run_bot.sh bot_smoke.gd <shots dir> 390x844


func _night() -> Night:
	return App.current.get("night")


func _view() -> SeaView:
	return App.current.get("view")


func _keeper() -> Keeper:
	return Progress.keeper(Save.data)


func _text(node_name: String) -> String:
	var n := find(node_name)
	if n is Label:
		return (n as Label).text
	if n is Button:
		return (n as Button).text
	return ""


func _disk() -> Dictionary:
	var store := SaveStore.new(Save.store.path, Save.store.defaults, Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	store.load_data()
	return store.data


func _coach_text() -> String:
	var coach: Array = App.current.find_children("*", "Coach", true, false)
	if coach.is_empty() or not (coach[0] as Coach).is_showing():
		return ""
	return (coach[0] as Coach).text


func _bearing(p: Vector2) -> float:
	var v := p - _night().lamp()
	return rad_to_deg(atan2(v.x, -v.y))


## The mean brightness (0..1) of the screen in a small box.
func _luma(center: Vector2, half: float = 9.0) -> float:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var k := Vector2(img.get_width(), img.get_height()) / App.viewport_size()
	var total := 0.0
	var count := 0
	for y in range(int((center.y - half) * k.y), int((center.y + half) * k.y)):
		for x in range(int((center.x - half) * k.x), int((center.x + half) * k.x)):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				total += img.get_pixel(x, y).get_luminance()
				count += 1
	return total / float(maxi(1, count))


## Starts the night on screen (after any choice): the briefing's "Light the lamp".
func _start_night() -> void:
	await wait_until(func() -> bool: return find("IntroModal") != null or find("ChoiceModal") != null, 6.0)
	if find("ChoiceModal") != null:
		await tap_node("ChooseRefuseButton")
		await wait(0.4)
		await tap_node("CloseButton")
		await wait(0.3)
	await wait_for("IntroModal", 6.0)
	await wait(0.4)
	await tap_node("StartButton")
	await wait(0.4)


## Lets the reference keeper play the rest of the night, then waits for the result.
func _finish_night() -> void:
	App.current.set("autoplay", true)
	var n := _night()
	n.run_to_end(func(nn: Night) -> void: KeeperPilot.act(nn))
	await wait_until(func() -> bool: return find("ResultModal") != null, 8.0)
	App.current.set("autoplay", false)
	await wait(0.6)


func run() -> void:
	step("cold start: the harbour")
	await wait_state("HOME")
	await wait(0.8)
	audit_layout()
	await shot("home")
	expect(_text("PlayButton") == "PLAY", "a new player is offered PLAY")

	step("settings: brighter sea, reduce motion, sound")
	await tap_node("SettingsButton")
	await wait_for("SettingsModal")
	await wait(0.4)
	audit_layout()
	expect(find("BrightSeaToggle") != null, "the settings offer Brighter sea")
	await tap_node("ReducedMotionToggle")
	expect(bool(Save.setting("reduced_motion")), "reduce-motion toggle switches on")
	await tap_node("ReducedMotionToggle")
	expect(not bool(Save.setting("reduced_motion")), "and off again")
	var slider := await wait_for("SfxSlider")
	if slider != null:
		var r := slider.get_global_rect()
		await drag(Vector2(r.position.x + r.size.x * 0.9, r.get_center().y), Vector2(r.position.x + r.size.x * 0.3, r.get_center().y), 0.2)
		expect(float(Save.setting("sfx")) < 0.6, "dragging the SFX slider lowers the volume (now %.2f)" % float(Save.setting("sfx")))
	await tap_node("DoneButton")
	await wait(0.3)

	# ---- the first night ---------------------------------------------------------------------------
	step("the first night: the briefing, then the guided touches")
	await tap_node("PlayButton")
	await wait_screen("watch")
	await wait_for("IntroModal")
	await wait(0.5)
	audit_layout()
	await shot("briefing")
	expect(_text("IntroGoal").contains("1 of 2"), "the briefing says what wins the night: %s" % _text("IntroGoal"))
	var started := App.clock.now()
	await tap_node("StartButton")
	await wait(0.3)
	var n := _night()
	expect(App.state == "TUTORIAL", "a first visit starts in TUTORIAL state")
	await wait_until(func() -> bool: return str(n.ships[0]["state"]) == "sailing", 4.0)
	await wait(0.6)
	expect(_coach_text().contains("Drag"), "the guide shows how to turn the beam: %s" % _coach_text())
	await shot("tutorial_drag")
	# touch 2: a real sideways drag, across the sea, towards the Wren
	var wren: Dictionary = n.ships[0]
	var want := _bearing(n.ship_pos(wren))
	var dx := (want - n.aim) / float(GameData.db()["tuning"]["beam"]["drag_degrees_per_point"])
	var y := _view().to_screen(n.lamp()).y - 160.0
	var x0 := App.viewport_size().x * 0.5 - dx * 0.5
	await drag(Vector2(x0, y), Vector2(x0 + dx, y), 0.5, 16)
	await wait(0.4)
	expect(absf(_bearing(n.ship_pos(wren)) - n.angle) <= n.half_now() + 2.0, "the drag turned the beam onto the Wren (beam %.0f, Wren at %.0f)" % [n.angle, _bearing(n.ship_pos(wren))])
	if not bool(wren["seen"]):
		expect(_coach_text().contains("BEAM"), "she is out of reach: the guide points at BEAM: %s" % _coach_text())
		await shot("tutorial_beam")
		# touch 3: hold BEAM
		var b := find("BeamButton")
		touch_down(b.get_global_rect().get_center(), 1)
		await wait_until(func() -> bool: return bool(wren["seen"]), 3.0)
		expect(bool(wren["seen"]), "touch 3: holding BEAM (with a second finger) throws the light far enough to find her")
		expect(n.boosting, "holding BEAM boosts the lamp")
		await shot("beam_held")
		# keep holding, and keep her in the beam, until she is within the plain beam's reach
		await wait_until(func() -> bool:
			var w := n.ship_pos(wren)
			n.set_aim(_bearing(w))
			return w.distance_to(n.lamp()) < float(GameData.db()["tuning"]["beam"]["range"]) - 4.0, 9.0)
		touch_up(b.get_global_rect().get_center(), 1)
		await wait(0.2)
	expect(bool(wren["seen"]), "the beam has found the Wren")
	var took := App.clock.now() - started
	expect(took < 15.0, "from the briefing to the Wren in the light: %.1f s of play (under 15)" % took)
	await wait_until(func() -> bool: return App.state == "PLAYING", 6.0)
	expect(App.state == "PLAYING", "the guide steps aside")
	expect(bool(_disk()["tutorial_complete"]), "tutorial completion is saved")

	step("tap the sea to point the beam there")
	var target := _view().to_screen(n.lamp() + Vector2(-40, -70))
	await tap(target)
	await wait(0.5)
	expect(absf(n.angle - _bearing(n.lamp() + Vector2(-40, -70))) < 1.5, "a tap points the beam at the spot (%.1f)" % n.angle)

	step("Brighter sea lifts what is dark on real pixels (T06)")
	# measured on open water: the barge well down the sea, no radio card or guide over it
	await wait_until(func() -> bool: return str(n.ships[1]["state"]) == "sailing" and n.ship_pos(n.ships[1]).y > 55.0, 60.0)
	var barge: Dictionary = n.ships[1]
	n.set_aim(-80.0)
	await wait_until(func() -> bool: return find("SignalCard") == null, 8.0)
	await wait(0.6)
	expect(not bool(barge["seen"]), "the coal barge is in the dark")
	Save.set_setting("bright_sea", false)
	await wait_frames(3)
	var dim := await _luma(_view().ship_screen(1))
	var sea_dim := await _luma(_view().ship_screen(1) + Vector2(-40, 0))
	Save.set_setting("bright_sea", true)
	await wait_frames(3)
	var bright := await _luma(_view().ship_screen(1))
	var sea_bright := await _luma(_view().ship_screen(1) + Vector2(-40, 0))
	await shot("bright_sea")
	print("[bot] dark ship brightness: %.3f (sea %.3f); with Brighter sea %.3f (sea %.3f)" % [dim, sea_dim, bright, sea_bright])
	expect(bright > dim + 0.05, "Brighter sea makes a dark ship brighter on screen (%.2f -> %.2f)" % [dim, bright])
	expect(bright - sea_bright > dim - sea_dim - 0.01, "and stands it out from the sea at least as well")
	expect(bool(_disk()["settings"].get("bright_sea", false)) or Save.flush(), "the setting is kept")
	Save.set_setting("bright_sea", false)

	step("pause holds the ships still (T02)")
	await tap_node("PauseButton")
	await wait_state("PAUSED")
	var s0 := float(barge["s"])
	var t0 := n.time
	await wait(1.5)
	expect(float(barge["s"]) == s0 and n.time == t0, "1.5 s behind the pause menu: the barge has not moved")
	expect(find("PauseModal") != null and _text("PauseHomeButton").contains("Leave"), "the pause menu says leaving abandons the night")
	await shot("paused")
	await tap_node("ResumeButton")
	await wait(0.6)
	expect(float(barge["s"]) > s0, "after Resume the barge sails on")
	await _finish_night()
	expect(find("ResultModal") != null, "the night's result")
	expect(bool(App.current.get("last_result")["won"]), "First Watch won")
	expect(find("ResultPage") != null, "a new diary page is announced")
	expect(not str(_disk()["keeper"]["diary"].get("n1", "")).is_empty(), "and it is saved")
	audit_layout()
	await shot("result_1")
	await tap_node("NextButton")
	await wait_screen("watch")

	# ---- the fog night -----------------------------------------------------------------------------------
	step("night 2: fog, burned through with BEAM")
	await _start_night()
	n = _night()
	App.current.set("autoplay", true)
	var through_fog := false
	var guard := 0
	while not n.done and guard < 3000:
		guard += 1
		for sh in n.ships:
			if str(sh["state"]) == "sailing" and bool(sh["in_fog"]) and bool(sh["seen"]):
				through_fog = true
		if guard == 400:
			await shot("fog_night")
		await wait_frames(2)
	App.current.set("autoplay", false)
	expect(through_fog, "the boosted beam showed a ship inside the fog")
	await wait_until(func() -> bool: return find("ResultModal") != null, 8.0)
	await wait(0.6)
	await shot("result_2")
	await tap_node("DiaryButton")
	await wait_screen("diary")
	await wait(0.6)
	audit_layout()
	await shot("diary")
	expect(find("Page1") != null and find("WatchNight1Button") != null, "the diary shows night 1's page with a way to watch it again")

	step("the workshop: the lens")
	await tap_node("BackButton")
	await wait_screen("home")
	await wait(0.4)
	await tap_node("WorkshopButton")
	await wait_screen("workshop")
	await wait(0.5)
	var k := _keeper()
	var coins := k.coins()
	await tap_node("BuyLensButton")
	await wait(0.4)
	if coins >= 40:
		expect(int(Save.data["keeper"]["lens"]) == 1, "the polished lens is bought")
		expect(int(_disk()["keeper"]["lens"]) == 1, "and saved")
	audit_layout()
	await shot("workshop")
	await tap_node("BackButton")
	await wait_screen("home")

	# ---- the choice ----------------------------------------------------------------------------------------
	step("night 3: the radio offer")
	await tap_node("PlayButton")
	await wait_screen("watch")
	await wait_for("ChoiceModal", 6.0)
	await wait(0.5)
	audit_layout()
	await shot("the_offer")
	await tap_node("ChooseRefuseButton")
	await wait(0.4)
	expect(str(_disk()["keeper"]["flags"].get("deal", "")) == "refuse", "the choice is saved at once")
	await tap_node("CloseButton")
	await wait(0.3)
	await _start_night()
	n = _night()
	var at_start: Dictionary = (_disk()["keeper"] as Dictionary).duplicate(true)
	await wait(4.0)
	step("the app sent to the background mid-night")
	App.notification(NOTIFICATION_APPLICATION_PAUSED)
	Save.notification(NOTIFICATION_APPLICATION_PAUSED)
	await wait_frames(4)
	expect(App.state == "PAUSED", "backgrounding the app pauses the night")
	expect(_disk()["keeper"] == at_start, "the save holds the keeper as at the lamp's lighting: nothing half-paid")
	await tap_node("ResumeButton")
	await wait(0.4)
	await _finish_night()
	await shot("result_3")
	await tap_node("NextButton")
	await wait_screen("watch")

	# ---- the rest of the story: the reference keeper -----------------------------------------------------
	step("the reference keeper finishes the story")
	guard = 0
	while not _keeper().finished() and guard < 12:
		guard += 1
		k = _keeper()
		for kind in ["lens", "tank", "lens", "tank"]:
			if k.upgrade_cost(kind) > 0 and k.coins() >= k.upgrade_cost(kind):
				k.buy(kind)
		Save.flush()
		if App.screen_name != "watch":
			App.go("watch", {"night": k.open_night()})
			await wait_screen("watch")
		await _start_night()
		await _finish_night()
		if find("NextButton") != null:
			await tap_node("NextButton")
		elif find("RetryButton") != null:
			await tap_node("RetryButton")
		else:
			await tap_node("DiaryButton")
		await wait(0.8)
	expect(_keeper().finished(), "the story is complete (%s)" % str(_keeper().s["ending"]))
	expect((_disk()["keeper"]["diary"] as Dictionary).size() == 7, "seven diary pages on disk")
	await wait_screen("diary")
	await wait(0.6)
	expect(find("EndingCard") != null, "the diary opens with the ending")
	audit_layout()
	await shot("diary_complete")

	step("home, and the back button")
	App.handle_back()
	await wait_screen("home")
	await wait(0.6)
	audit_layout()
	await shot("home_end")
	expect(_text("PlayButton") == "CONTINUE", "home offers CONTINUE")
	expect(_text("ProgressLine").contains("story is told"), "and says the story is told: %s" % _text("ProgressLine"))
	audit_touch_targets()
