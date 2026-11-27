extends TestCase
## Boots the real main scene headless and walks the whole flow: BOOT -> HOME
## -> the first night's briefing -> TUTORIAL (the beam turned onto the Wren)
## -> PLAYING -> PAUSED (the ships hold still: T02) -> PLAYING -> the night
## won and paid once -> the app closed and reopened (the diary page and the
## radio choice are still there: T04) -> a night abandoned mid-watch by a
## force-close -> the diary and the workshop -> HOME -> reset.

var _main: Node


func _wait(cond: Callable, max_frames: int = 1800) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await tree.process_frame
	return bool(cond.call())


func _button(node_name: String) -> BaseButton:
	for n in tree.root.find_children(node_name, "BaseButton", true, false):
		if (n as BaseButton).is_visible_in_tree():
			return n
	return null


func _press(node_name: String) -> bool:
	var b := _button(node_name)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	await tree.process_frame
	return true


func _disk() -> Dictionary:
	var store := SaveStore.new(Save.path_override, Save.store.defaults, Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	store.load_data()
	return store.data


func _boot() -> void:
	App.reset_for_tests()
	_main = (load("res://main.tscn") as PackedScene).instantiate()
	add(_main)


func _close_app() -> void:
	Save.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_main.queue_free()
	await tree.process_frame
	await tree.process_frame
	App.reset_for_tests()


func _night() -> Night:
	return App.current.get("night")


func _on(screen: String) -> bool:
	return await _wait(func() -> bool: return App.screen_name == screen and not App.transitioning)


func _modal(node_name: String) -> bool:
	return await _wait(func() -> bool: return App.modal_count() > 0 and App.top_modal().name == node_name)


func _has_text(root: Node, text: String) -> bool:
	for n in root.find_children("*", "Label", true, false):
		if (n as Label).text.contains(text) and (n as Label).is_visible_in_tree():
			return true
	return false


func test_full_screen_flow_and_state_machine() -> void:
	Save.path_override = temp_path("flow")
	App.clock.synthetic = true
	App.clock.reset()
	_boot()
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "boots to HOME")
	eq((_button("PlayButton") as Button).text, "PLAY", "a new player is offered PLAY")
	ok(App.state_log.has("BOOT>HOME"), "BOOT>HOME transition recorded")
	Save.set_setting("bright_sea", true)
	ok(Save.flush(), "settings flushed")
	eq(bool(_disk()["settings"]["bright_sea"]), true, "the brighter-sea setting survives a reload")
	Save.set_setting("bright_sea", false)

	ok(await _press("PlayButton"), "PLAY")
	ok(await _on("watch"), "the night watch")
	ok(await _modal("IntroModal"), "the night's briefing first")
	eq(App.state, "TUTORIAL", "a first visit is guided")
	ok(await _press("StartButton"), "Light the lamp")
	var n := _night()
	ok(await _wait(func() -> bool: return n.time > 2.0), "the night runs")

	# the guided touches: turn the beam onto the Wren, boost to reach her
	var wren: Dictionary = n.ships[0]
	var v := n.ship_pos(wren) - n.lamp()
	n.set_aim(rad_to_deg(atan2(v.x, -v.y)))
	App.current.set("_beam_held", true)
	ok(await _wait(func() -> bool: return bool(wren["seen"])), "the beam finds the Wren")
	App.current.set("_beam_held", false)
	ok(await _wait(func() -> bool: return App.state == "PLAYING", 600), "the tutorial is over")
	ok(bool(_disk()["tutorial_complete"]), "and that is saved at once")

	# ---- T02: pause freezes the ships
	App.handle_back()
	eq(App.state, "PAUSED", "the back button pauses")
	ok(tree.paused, "the scene tree is paused")
	var at := []
	for sh in n.ships:
		at.append([float(sh["s"]), float(sh["d"])])
	var t := n.time
	App.clock.travel(30.0)
	for i in 120:
		await tree.process_frame
	var still := true
	for i in n.ships.size():
		if float(n.ships[i]["s"]) != float(at[i][0]) or float(n.ships[i]["d"]) != float(at[i][1]):
			still = false
	ok(still, "two seconds of frames behind the pause menu: no ship moved or drifted (T02)")
	eq(n.time, t, "and the night's clock stood still")
	ok(await _press("ResumeButton"), "Resume")
	ok(await _wait(func() -> bool: return n.time > t + 0.3), "the night goes on")

	# ---- the night won, paid once
	App.current.set("autoplay", true)
	n.run_to_end(func(nn: Night) -> void: KeeperPilot.act(nn))
	ok(await _modal("ResultModal"), "the result")
	var paid: Dictionary = App.current.get("last_paid")
	ok(bool(paid["banked"]), "paid")
	var k: Keeper = App.current.get("keeper")
	var coins := k.coins()
	App.current.call("_finish")
	eq(k.coins(), coins, "finishing again pays nothing")
	ok(not str(paid["page"]).is_empty(), "a diary page was written")
	var page := str(paid["page"])
	eq(str(_disk()["keeper"]["diary"]["n1"]), page, "and saved at once")

	# the radio choice before night 3, made and saved
	ok(bool(k.choose("deal", "refuse")["ok"]), "the Gull's offer refused")
	Save.flush()
	await _close_app()

	# ---- T04: reopened
	_boot()
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "reopened to HOME")
	eq((_button("PlayButton") as Button).text, "CONTINUE", "CONTINUE is offered")
	var disk := _disk()
	eq(str(disk["keeper"]["diary"]["n1"]), page, "the diary page survived the restart (T04)")
	eq(str(disk["keeper"]["flags"]["deal"]), "refuse", "and so did the choice")
	ok(await _press("DiaryButton"), "the diary")
	ok(await _on("diary"), "the diary screen")
	var k2 := Progress.keeper(Save.data)
	ok(_has_text(App.current, k2.page_text(page).substr(0, 30)), "the page is there to read")
	ok(_has_text(App.current, "The Merry Wren"), "the Wren is among the travellers met")
	ok(await _press("BackButton"), "back")
	ok(await _on("home"), "home")
	ok(await _press("WorkshopButton"), "the workshop")
	ok(await _on("workshop"), "the workshop screen")
	var before := k2.coins()
	ok(await _press("BuyTankButton"), "buy an oil drum")
	eq(int(Save.data["keeper"]["tank"]), 1 if before >= 30 else 0, "bought if it could be afforded")
	ok(await _press("BackButton"), "back")
	ok(await _on("home"), "home")

	# ---- a night abandoned by a force-close
	ok(await _press("PlayButton"), "CONTINUE")
	ok(await _on("watch"), "night 2")
	ok(await _modal("IntroModal"), "its briefing")
	ok(await _press("StartButton"), "light the lamp")
	var at_start: Dictionary = (_disk()["keeper"] as Dictionary).duplicate(true)
	n = _night()
	ok(await _wait(func() -> bool: return n.time > 3.0), "the night is under way")
	await _close_app()
	_boot()
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "reopened")
	eq(_disk()["keeper"], at_start, "the save is exactly as it was when the lamp was lit: nothing paid, nothing lost")

	# ---- reset
	Save.reset_progress()
	App.go("watch", {})
	ok(await _on("watch"), "the watch after a reset")
	eq(App.state, "TUTORIAL", "the guide is offered again")
	eq(Progress.keeper(Save.data).coins(), 0, "no coins")
	eq((Save.data["keeper"]["diary"] as Dictionary).size(), 0, "an empty diary")

	App.reset_for_tests()
	App.clock.synthetic = false
	App.clock.reset()
	Save.path_override = ""
