extends Bot
## Captures the store-listing screenshots at full device resolution.
##   tools/run_bot.sh bot_store_shots.gd store/screenshots 430x932
## Plays the real screens; the reference keeper steers when a shot needs a
## night under way.

const SIZE := Vector2i(1290, 2796)


func _night() -> Night:
	return App.current.get("night")


func _bearing(p: Vector2) -> float:
	var v := p - _night().lamp()
	return rad_to_deg(atan2(v.x, -v.y))


func _begin_night() -> void:
	await wait_until(func() -> bool: return find("IntroModal") != null or find("ChoiceModal") != null, 6.0)
	if find("ChoiceModal") != null:
		await tap_node("ChooseRefuseButton")
		await wait(0.4)
		await tap_node("CloseButton")
		await wait(0.3)
	await wait_for("IntroModal", 6.0)
	await wait(0.3)
	await tap_node("StartButton")
	await wait(0.4)


func _finish_night() -> void:
	App.current.set("autoplay", true)
	_night().run_to_end(func(nn: Night) -> void: KeeperPilot.act(nn))
	await wait_until(func() -> bool: return find("ResultModal") != null, 8.0)
	App.current.set("autoplay", false)
	await wait(1.2)


func run() -> void:
	await wait_state("HOME")
	await wait(1.5)
	await shot_hires("01_harbour", SIZE)
	await tap_node("PlayButton")
	await wait_screen("watch")
	await _begin_night()
	var n := _night()
	# the first flare, and the beam swinging to find the Wren
	await wait_until(func() -> bool: return str(n.ships[0]["state"]) == "sailing", 4.0)
	await wait(1.6)
	n.set_aim(_bearing(n.ship_pos(n.ships[0])) + 14.0)
	await wait(0.6)
	await shot_hires("02_a_flare_in_the_dark", SIZE)
	App.current.set("_beam_held", true)
	n.set_aim(_bearing(n.ship_pos(n.ships[0])))
	await wait(1.2)
	await shot_hires("03_found_her", SIZE)
	App.current.set("_beam_held", false)
	# let her drift towards the reef, to show the warning - then bring her in
	App.current.set("autoplay", true)
	await wait_until(func() -> bool: return n.ship_pos(n.ships[0]).y > 72.0, 40.0)
	App.current.set("autoplay", false)
	n.set_aim(-75.0)
	await wait_until(func() -> bool: return bool(n.ships[0]["warned"]), 20.0)
	await wait(0.4)
	await shot_hires("04_reef_ahead", SIZE)
	App.current.set("autoplay", true)
	await _finish_night()
	await shot_hires("05_night_won", SIZE)
	await tap_node("NextButton")
	await wait_screen("watch")
	# fog
	await _begin_night()
	n = _night()
	App.current.set("autoplay", true)
	await wait_until(func() -> bool:
		for sh in n.ships:
			if str(sh["state"]) == "sailing" and bool(sh["in_fog"]) and bool(sh["seen"]):
				return true
		return false, 60.0)
	await wait(0.3)
	await shot_hires("06_through_the_fog", SIZE)
	await _finish_night()
	await tap_node("NextButton")
	await wait_screen("watch")
	# the offer
	await wait_for("ChoiceModal", 6.0)
	await wait(1.0)
	await shot_hires("07_a_voice_on_the_radio", SIZE)
	await _begin_night()
	await _finish_night()
	await tap_node("DiaryButton")
	await wait_screen("diary")
	await wait(1.0)
	await shot_hires("08_the_diary", SIZE)
	await tap_node("BackButton")
	await wait_screen("home")
	await wait(0.4)
	Save.data["keeper"]["coins"] = maxi(int(Save.data["keeper"]["coins"]), 60)
	await tap_node("WorkshopButton")
	await wait_screen("workshop")
	await wait(0.4)
	await tap_node("BuyLensButton")
	await wait(1.5)
	await shot_hires("09_the_workshop", SIZE)
