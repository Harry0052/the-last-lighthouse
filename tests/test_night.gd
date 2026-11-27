extends TestCase
## The lighthouse rules: the blueprint tests that live in the rules (T01,
## T03, T05; T02 and T04 go through the real screens in test_flow.gd, T06 is
## checked on real pixels by the play-test bot) and the rules around them -
## drift, fog, oil, the keeper's coins, upgrades, the choice, the diary,
## save repair, and random play.


func _db() -> Dictionary:
	return GameData.db()


func _keeper() -> Keeper:
	return Keeper.new(_db(), (Progress.DEFAULTS["keeper"] as Dictionary).duplicate(true))


func _night(i: int, gear: Dictionary = {}, flags: Dictionary = {}) -> Night:
	return Night.new(_db(), i, gear, flags)


func _pilot() -> Callable:
	return func(n: Night) -> void: KeeperPilot.act(n, 1.0)


func test_the_content_matches_the_blueprint() -> void:
	var db := _db()
	eq((db["nights"]["nights"] as Array).size(), 7, "seven short nights")
	eq((db["ships"]["travelers"] as Array).size(), 6, "six travellers' stories")
	eq((db["story"]["choices"] as Dictionary).size(), 1, "one moral choice")
	ok((db["tuning"]["lens"]["costs"] as Array).size() >= 1 and (db["tuning"]["tank"]["costs"] as Array).size() >= 1, "two upgrades")
	var fog := 0
	var kinds := {}
	for n in db["nights"]["nights"]:
		if not (n["fog"] as Array).is_empty():
			fog += 1
		for sh in n["ships"]:
			kinds[str(sh.get("traveler", sh.get("kind", "")))] = true
	gt(fog, 0, "fog on some nights")
	ge(kinds.size(), 4, "at least four ships")
	var ids := {}
	for e in db["story"]["diary"]:
		ids[str(e["night"])] = int(ids.get(str(e["night"]), 0)) + 1
	for n in db["nights"]["nights"]:
		ge(int(ids.get(str(n["id"]), 0)), 2, "night %s has alternate diary entries" % str(n["id"]))
	ge((db["story"]["endings"] as Array).size(), 2, "different endings")


# ---- T01 -------------------------------------------------------------------------------------
func test_t01_light_cone_hit_test_matches_the_drawn_polygon() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var checked := 0
	var mismatched := 0
	for boost in [false, true]:
		for ang in [-70.0, -25.0, 0.0, 12.0, 48.0, 82.0]:
			var n := _night(0, {"lens": rng.randi_range(0, 2)})
			n.angle = ang
			n.aim = ang
			n.boosting = boost
			var poly := n.cone_polygon(96)
			for i in 600:
				var p := Vector2(rng.randf_range(-10.0, 110.0), rng.randf_range(-10.0, 170.0))
				# skip a hair's breadth around the boundary, where a polygon must approximate the arc
				var v := p - n.lamp()
				var bearing := rad_to_deg(atan2(v.x, -v.y))
				if absf(v.length() - n.range_now()) < 0.6 or absf(absf(wrapf(bearing - n.angle, -180.0, 180.0)) - n.half_now()) < 0.4:
					continue
				checked += 1
				if n.lit_point(p) != Geometry2D.is_point_in_polygon(p, poly):
					mismatched += 1
	gt(checked, 5000, "checked %d random points" % checked)
	eq(mismatched, 0, "every point is lit exactly when it is inside the drawn beam")


func test_t01_the_screen_draws_the_rules_polygon() -> void:
	var view := SeaView.new()
	view.area = Rect2(0, 120, 390, 600)
	var n := _night(1)
	n.angle = 30.0
	view.night = n
	var world := n.cone_polygon()
	var screen := view.cone_screen()
	eq(screen.size(), world.size(), "the same number of points")
	var worst := 0.0
	for i in world.size():
		worst = maxf(worst, view.to_world(screen[i]).distance_to(world[i]))
	lt(worst, 0.001, "every drawn point maps back onto the rules' point")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var agree := true
	for i in 400:
		var p := Vector2(rng.randf_range(0, 390), rng.randf_range(120, 720))
		if view.lit_at_screen(p) != n.lit_point(view.to_world(p)):
			agree = false
	ok(agree, "a screen point is lit exactly when its sea point is")
	view.free()


func test_the_beam_turns_and_boosting_burns_oil() -> void:
	var n := _night(0)
	n.set_aim(60.0)
	n.step()
	lt(n.angle, 60.0, "the beam turns at a steady speed, not instantly")
	for i in 30:
		n.step()
	eq(n.angle, 60.0, "and arrives within half a second")
	n.set_aim(500.0)
	eq(n.aim, float(_db()["tuning"]["beam"]["max_angle"]), "aim is limited to the sea")
	var reach := n.range_now()
	n.set_boost(true)
	n.step()
	ok(n.boosting, "BEAM held: boosting")
	gt(n.range_now(), reach, "a longer reach")
	var oil := n.fuel
	for i in 60:
		n.step()
	near(n.fuel, oil - 1.0, 0.05, "a second of BEAM burns a second of oil")
	n.fuel = 0.01
	for i in 3:
		n.step()
	no(n.boosting, "no oil, no boost")
	n.set_boost(false)
	n.step()
	gt(n.fuel, 0.0, "the oil creeps back while the beam rests")


# ---- T03 -------------------------------------------------------------------------------------
func test_t03_a_rescue_is_counted_once() -> void:
	var n := _night(0)
	var rescues := {}
	while not n.done:
		KeeperPilot.act(n)
		n.step()
		for e in n.events:
			if str(e["type"]) == "rescued":
				rescues[int(e["ship"])] = int(rescues.get(int(e["ship"]), 0)) + 1
		n.events.clear()
	for id in rescues:
		eq(int(rescues[id]), 1, "ship %d was brought home once" % int(id))
	for i in 120:
		n.step()
	eq(n.events.size(), 0, "nothing more happens after the night is over")
	var r := n.result()
	eq(int(r["count"]), rescues.size(), "the result counts each rescue once")
	# and the keeper pays the night once
	var k := _keeper()
	var id := k.begin_watch()
	var paid := k.bank(id, r, n.ships)
	ok(bool(paid["banked"]), "paid")
	var coins := k.coins()
	for i in 3:
		no(bool(k.bank(id, r, n.ships)["banked"]), "the same watch pays nothing again (%d)" % (i + 1))
	eq(k.coins(), coins, "coins unchanged")
	eq((k.s["won"] as Array).count("n1"), 1, "the night is won once")
	no(bool(k.bank(id - 1, r, n.ships)["banked"]), "an older watch cannot be paid either")


# ---- T05 -------------------------------------------------------------------------------------
func test_t05_a_lit_ship_on_course_never_hits_a_reef() -> void:
	# with the beam always on it, every ship on every night stays on course and gets home
	for i in (_db()["nights"]["nights"] as Array).size():
		var n := _night(i)
		for sh in n.ships:
			var s := 0.0
			while s <= float(sh["length"]):
				var p := n.route_point(sh, s)
				for r in n.reefs:
					var gap := p.distance_to(r["c"]) - float(r["r"]) - n.ship_radius(sh)
					if gap < 1.0:
						fail("night %d: %s passes %.1f m from a reef on course" % [i + 1, str(sh["name"]), gap])
						return
				s += 0.5
	ok(true, "every route clears every reef by at least a metre")


func test_t05_every_wreck_is_warned_and_explained() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var wrecks := 0
	for round in 14:
		var n := _night(round % 7)
		var warn_at := {}
		while not n.done:
			# a restless keeper: a new direction every second or so, BEAM held and let go
			if rng.randf() < 0.02:
				n.set_aim(rng.randf_range(-80.0, 80.0))
			if rng.randf() < 0.03:
				n.set_boost(not n.boost_held)
			n.step()
			for e in n.events:
				match str(e["type"]):
					"warn":
						warn_at[int(e["ship"])] = n.time
					"wreck":
						wrecks += 1
						var sh: Dictionary = n.ships[int(e["ship"])]
						var reef: Dictionary = n.reefs[int(e["reef"])]
						var p: Vector2 = e["pos"]
						le(p.distance_to(reef["c"]), float(reef["r"]) + n.ship_radius(sh) + 0.05, "%s touched the reef it was wrecked on" % str(sh["name"]))
						ok(warn_at.has(int(e["ship"])), "%s was warned first" % str(sh["name"]))
						if warn_at.has(int(e["ship"])):
							ge(n.time - float(warn_at[int(e["ship"])]), 0.75, "%s had at least 0.75 s of warning (%.1f s)" % [str(sh["name"]), n.time - float(warn_at[int(e["ship"])])])
			n.events.clear()
		# the result names every wreck and how long it was dark
		for w in n.result()["wrecks"]:
			ok(not str(w["name"]).is_empty() and int(w["reef"]) >= 0, "the result explains the wreck of %s" % str(w["name"]))
	gt(wrecks, 5, "random play wrecked enough ships to test (%d)" % wrecks)


func test_drift_and_fog() -> void:
	# an unlit ship drifts with the wind; a lit one comes back to its course
	var n := _night(0)
	n.set_aim(-80.0)
	n.angle = -80.0
	var wren: Dictionary = n.ships[0]
	while n.time < 8.0:
		n.step()
	gt(float(wren["d"]), 2.0, "left in the dark with an east wind, the Wren drifts east (%.1f m)" % float(wren["d"]))
	var dark_s := float(wren["s"])
	var dark_d := float(wren["d"])
	var p := n.ship_pos(wren)
	var v := p - n.lamp()
	n.set_aim(rad_to_deg(atan2(v.x, -v.y)))
	n.set_boost(true)
	for i in 90:
		n.step()
	ok(bool(wren["seen"]), "the beam finds her")
	lt(float(wren["d"]), dark_d - 1.0, "and she steers back towards her course (%.1f m off, from %.1f)" % [float(wren["d"]), dark_d])
	gt(float(wren["s"]) - dark_s, 3.0, "at full speed")
	# fog: in the cone but in fog, a ship shows only in a boosted beam
	var f := _night(1)
	var sh: Dictionary = f.ships[0]
	sh["state"] = "sailing"
	f.fog[0]["c"] = f.ship_pos(sh)
	var q := f.ship_pos(sh) - f.lamp()
	f.angle = rad_to_deg(atan2(q.x, -q.y))
	f.boosting = false
	ok(f.lit_point(f.ship_pos(sh)) or q.length() > f.range_now(), "the beam points at her")
	f.fog[0]["r"] = 50.0
	f.boosting = true
	ok(f.shows(sh), "boosted, the beam shows her through the fog")
	f.boosting = false
	no(f.shows(sh), "unboosted, the fog hides her")


# ---- the keeper -----------------------------------------------------------------------------------
func test_a_new_keeper() -> void:
	var k := _keeper()
	eq(k.coins(), 0, "no coins")
	eq(k.open_night(), 0, "the first night is open")
	no(k.is_open(1), "the second is not")
	eq(k.gear(), {"lens": 0, "tank": 0}, "the old lens and an oil can")
	eq(k.pending_choice(0), "", "no choice before the first night")
	eq(k.pending_choice(2), "deal", "the Grey Gull's offer comes before the third")


func test_upgrades_have_an_obvious_effect() -> void:
	var k := _keeper()
	k.s["coins"] = 1000
	var plain := _night(0, k.gear())
	ok(bool(k.buy("lens")["ok"]), "a polished lens")
	ok(bool(k.buy("tank")["ok"]), "an oil drum")
	var better := _night(0, k.gear())
	gt(better.half_angle, plain.half_angle, "a wider beam")
	gt(better.fuel_max, plain.fuel_max, "more oil for BEAM")
	k.buy("lens")
	k.buy("tank")
	var coins := k.coins()
	no(bool(k.buy("lens")["ok"]), "no lens beyond the best")
	eq(k.coins(), coins, "nothing spent")
	var poor := _keeper()
	var r := poor.buy("lens")
	no(bool(r["ok"]), "no lens without the coins")
	ok(str(r["text"]).contains("costs"), "and it says what it costs")


func test_the_choice_is_made_once_and_shapes_the_story() -> void:
	var k := _keeper()
	var r := k.choose("deal", "accept")
	ok(bool(r["ok"]), "took the Gull's offer")
	eq(k.coins(), 40, "paid 40 for it, once")
	no(bool(k.choose("deal", "refuse")["ok"]), "the choice cannot be changed")
	eq(k.coins(), 40, "and is not paid twice")
	eq(k.pending_choice(2), "", "no longer pending")
	var n := _night(2, {}, k.flags())
	var gull: Dictionary = {}
	for sh in n.ships:
		if str(sh["traveler"]) == "grey_gull":
			gull = sh
	ok(bool(gull["auto"]), "having taken the money, the Gull sails in unlit by herself")
	var plain := _night(2, {}, {"deal": "refuse"})
	for sh in plain.ships:
		if str(sh["traveler"]) == "grey_gull":
			no(bool(sh["auto"]), "having refused, she needs the light like anyone else")
	no(bool(k.choose("deal", "nonsense")["ok"]), "an unknown answer is refused")


func test_diary_pages_and_endings_follow_what_happened() -> void:
	for deal in ["refuse", "accept"]:
		var k := _keeper()
		var guard := 0
		while not k.finished() and guard < 20:
			guard += 1
			for kind in ["lens", "tank", "lens", "tank"]:
				if k.upgrade_cost(kind) > 0 and k.coins() >= k.upgrade_cost(kind):
					k.buy(kind)
			var idx := k.open_night()
			if not k.pending_choice(idx).is_empty():
				k.choose(k.pending_choice(idx), deal)
			var n := _night(idx, k.gear(), k.flags())
			var r := n.run_to_end(_pilot())
			k.bank(k.begin_watch(), r, n.ships)
		ok(k.finished(), "the story can be finished having chosen to %s" % deal)
		eq((k.s["diary"] as Dictionary).size(), 7, "a page for every night")
		var p3 := str(k.s["diary"]["n3"])
		ok(p3.begins_with("n3_" + deal), "night 3's page follows the choice (%s)" % p3)
		if deal == "accept":
			eq(str(k.s["ending"]), "smuggler", "taking the money leads to the smuggler's ending")
		else:
			ok(["keeper", "quiet"].has(str(k.s["ending"])), "refusing leads to an honest ending (%s)" % str(k.s["ending"]))
		ok(not k.page_text(p3).is_empty(), "the page has words")


func test_a_lost_night_keeps_everything_already_won() -> void:
	var k := _keeper()
	var n := _night(0)
	k.bank(k.begin_watch(), n.run_to_end(_pilot()), n.ships)
	eq(k.open_night(), 1, "night 1 won, night 2 open")
	var pages := (k.s["diary"] as Dictionary).duplicate()
	var still := _night(1)
	var r := still.run_to_end(func(nn: Night) -> void: nn.set_aim(0.0))
	no(bool(r["won"]), "a still lamp loses night 2")
	var paid := k.bank(k.begin_watch(), r, still.ships)
	eq(k.open_night(), 1, "night 2 is still open to try again")
	eq(k.s["diary"], pages, "the diary is untouched")
	eq(str(paid["page"]), "", "no page for a lost night")


# ---- save repair ----------------------------------------------------------------------------------------
func test_a_damaged_save_is_repaired() -> void:
	var junk := {"started": true, "coins": -5, "night": 99, "lens": 7, "tank": "x", "won": ["n1", "n1", "n9", 4], "met": ["wren", "kraken"],
		"flags": {"deal": "maybe", "other": "x"}, "diary": {"n1": "n1_all", "n2": "n1_all", "n5": "n5_both"}, "best": {"n1": 99, "zz": 1}, "ending": "keeper", "rogue": 1}
	var k := Keeper.new(_db(), junk)
	eq(k.coins(), 0, "negative coins become 0")
	eq(k.open_night(), 6, "a night past the end is clamped")
	eq(int(k.s["lens"]), 2, "a lens past the best is clamped")
	eq(int(k.s["tank"]), 0, "a nonsense tank becomes the oil can")
	eq(k.s["won"], ["n1"], "duplicates and unknown nights removed")
	eq(k.s["met"], ["wren"], "an unknown traveller removed")
	eq(k.s["flags"], {}, "a nonsense answer is forgotten, so the choice is asked again")
	eq(k.s["diary"], {"n1": "n1_all"}, "pages only for nights won, and only that night's own pages")
	eq(int(k.s["best"]["n1"]), 12, "a best score clamped")
	no((k.s["best"] as Dictionary).has("zz"), "an unknown night's best removed")
	eq(str(k.s["ending"]), "", "an ending without the last night won is removed")
	no(k.s.has("rogue"), "unknown keys dropped")
	var good := _keeper()
	var n := _night(0)
	good.bank(good.begin_watch(), n.run_to_end(_pilot()), n.ships)
	good.choose("deal", "refuse")
	var copy := good.s.duplicate(true)
	Keeper.new(_db(), copy)
	eq(copy, good.s, "repairing a sound save changes nothing")


# ---- random stress ---------------------------------------------------------------------------------------
func test_random_play_never_breaks_the_rules() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1313
	var k := _keeper()
	for round in 20:
		var idx := rng.randi_range(0, k.open_night())
		if not k.pending_choice(idx).is_empty():
			k.choose("deal", "refuse" if rng.randf() < 0.5 else "accept")
		var n := _night(idx, k.gear(), k.flags())
		var guard := 0
		var rescued_events := 0
		while not n.done and guard < 60 * 400:
			guard += 1
			if rng.randf() < 0.5:
				KeeperPilot.act(n, rng.randf())
			else:
				n.set_aim(n.aim + rng.randf_range(-6.0, 6.0))
				n.set_boost(rng.randf() < 0.4)
			n.step()
			for e in n.events:
				if str(e["type"]) == "rescued":
					rescued_events += 1
			n.events.clear()
			if n.fuel < -0.001 or n.fuel > n.fuel_max + 0.001:
				fail("oil out of range: %.2f" % n.fuel)
				return
			if absf(n.angle) > float(_db()["tuning"]["beam"]["max_angle"]) + 0.001:
				fail("the beam turned off the sea: %.1f" % n.angle)
				return
		ok(n.done, "round %d: the night ends" % round)
		var r := n.result()
		eq(rescued_events, int(r["count"]), "round %d: one rescue event per ship home" % round)
		eq(int(r["count"]) + (r["wrecks"] as Array).size(), n.ships.size(), "round %d: every ship accounted for" % round)
		var coins := k.coins()
		var paid := k.bank(k.begin_watch(), r, n.ships)
		eq(k.coins(), coins + int(paid["coins"]), "round %d: paid what it says" % round)
		if rng.randf() < 0.5:
			k.buy(["lens", "tank"][rng.randi_range(0, 1)])
	var copy := k.s.duplicate(true)
	Keeper.new(_db(), copy)
	eq(copy, k.s, "after 20 random nights the save is still sound")
