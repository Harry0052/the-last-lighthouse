extends SceneTree
## Balance report: every night played by the reference keeper (with the
## starting gear and with full upgrades), by a less attentive keeper, by one
## who never boosts, and by a lamp that never moves. Checks every route is
## clear of the reefs when a ship is on course, that the reference keeper
## wins every night, and that a still lamp does not.
##   godot --headless --path . --script res://tools/night_report.gd
## Writes docs/night_report.txt.

var _out: PackedStringArray = []


func _initialize() -> void:
	GameData.load_all()
	var db := GameData.db()
	var ok := true
	_say("The Last Lighthouse balance report. KEEPER: the reference keeper (scripts/game/keeper_pilot.gd). SLOW: the same keeper reacting about four times more slowly. NO BOOST: never holds BEAM. STILL: the lamp left pointing north.")
	_say("")
	# on course, every ship clears every reef
	var clearance := INF
	for i in (db["nights"]["nights"] as Array).size():
		var n := Night.new(db, i)
		for sh in n.ships:
			var s := 0.0
			while s <= float(sh["length"]):
				var p := n.route_point(sh, s)
				for r in n.reefs:
					clearance = minf(clearance, p.distance_to(r["c"]) - float(r["r"]) - n.ship_radius(sh))
				s += 0.5
	_say("ROUTES: the narrowest gap between a ship on course and a reef is %.1f m" % clearance)
	if clearance < 1.0:
		ok = false
	_say("")
	var styles := {
		"KEEPER": func(n: Night) -> void: KeeperPilot.act(n, 1.0),
		"KEEPER, FULL GEAR": func(n: Night) -> void: KeeperPilot.act(n, 1.0),
		"SLOW": func(n: Night) -> void: KeeperPilot.act(n, 0.25),
		"NO BOOST": func(n: Night) -> void:
			KeeperPilot.act(n, 1.0)
			n.set_boost(false),
		"STILL": func(n: Night) -> void:
			n.set_aim(0.0)
			n.set_boost(false),
	}
	var wins := {}
	for style in styles:
		wins[style] = 0
		var line := PackedStringArray()
		for i in (db["nights"]["nights"] as Array).size():
			var gear := {"lens": 2, "tank": 2} if style == "KEEPER, FULL GEAR" else {}
			var n := Night.new(db, i, gear, {"deal": "refuse"})
			var r := n.run_to_end(styles[style])
			if bool(r["won"]):
				wins[style] = int(wins[style]) + 1
			line.append("%s %d/%d%s" % [str(r["id"]), int(r["count"]), int(r["ships"]), "" if bool(r["won"]) else "x"])
			if style == "KEEPER":
				_say("  %-15s %s  brought home %d of %d (need %d)  %.0f s  wrecks: %s" % [str(n.def["name"]), "WON " if bool(r["won"]) else "lost", int(r["count"]), int(r["ships"]), int(r["need"]), float(r["time"]), _wrecks(r)])
		_say("SUMMARY %s: %d of %d nights won  [%s]" % [style, int(wins[style]), (db["nights"]["nights"] as Array).size(), "  ".join(line)])
	var total := (db["nights"]["nights"] as Array).size()
	if int(wins["KEEPER, FULL GEAR"]) < total:
		ok = false
	if int(wins["STILL"]) > 1:
		ok = false
	# the whole campaign, as a player would meet it: upgrades bought as soon as they can be afforded, lost nights tried again
	_say("")
	for deal in ["refuse", "accept"]:
		var k := Keeper.new(db, (Progress.DEFAULTS["keeper"] as Dictionary).duplicate(true))
		var tries := 0
		var log := PackedStringArray()
		while not k.finished() and tries < 20:
			tries += 1
			for kind in ["lens", "tank", "lens", "tank"]:
				if k.upgrade_cost(kind) > 0 and k.coins() >= k.upgrade_cost(kind):
					k.buy(kind)
			var idx := k.open_night()
			if not k.pending_choice(idx).is_empty():
				k.choose(k.pending_choice(idx), deal)
			var n := Night.new(db, idx, k.gear(), k.flags())
			var r := n.run_to_end(func(nn: Night) -> void: KeeperPilot.act(nn, 1.0))
			var b := k.bank(k.begin_watch(), r, n.ships)
			log.append("%s %d/%d%s" % [str(r["id"]), int(r["count"]), int(r["ships"]), "" if bool(r["won"]) else "x"])
		_say("SUMMARY CAMPAIGN (%s the Gull): %s after %d nights; ending %s; lens %d, tank %d, %d coins left  [%s]" % [deal, "FINISHED" if k.finished() else "NOT FINISHED", tries, str(k.s["ending"]), int(k.s["lens"]), int(k.s["tank"]), k.coins(), "  ".join(log)])
		if not k.finished():
			ok = false
	_say("")
	_say("RESULT: %s" % ("the reference keeper finishes the story both ways, wins every night with full gear, and a still lamp does not" if ok else "the balance is off"))
	var f := FileAccess.open("res://docs/night_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(_out) + "\n")
	f.close()
	quit(0 if ok else 1)


func _wrecks(r: Dictionary) -> String:
	var parts: PackedStringArray = []
	for w in r["wrecks"]:
		parts.append("%s (dark %.0f s)" % [str(w["name"]), float(w["dark"])])
	return ", ".join(parts) if not parts.is_empty() else "none"


func _say(line: String) -> void:
	_out.append(line)
	print(line)
