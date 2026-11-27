class_name LighthousePanels
extends RefCounted
## The dialogs: a night's briefing, the radio choice, and a night's result.
## Each is built from the rules' own words and numbers.


static func intro(k: Keeper, index: int) -> KitModal:
	var nd := k.night_def(index)
	var m := KitModal.new("Night %d: %s" % [index + 1, str(nd["name"])], false, 380.0)
	m.name = "IntroModal"
	m.add_text(str(nd["intro"]), 16.0)
	var ships: Array = nd["ships"]
	var goal := UI.label("Bring home %d of %d ships." % [int(nd["need"]), ships.size()], 16, Pal.INK, true)
	goal.name = "IntroGoal"
	m.add(goal)
	if not (nd["fog"] as Array).is_empty():
		var fog := UI.label("Fog tonight: a ship in fog shows only in a boosted beam.", 14, Pal.INK_SOFT)
		fog.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		m.add(fog)
	var wind := UI.label("Wind from the %s: ships left in the dark drift %s." % ["west" if float(nd["wind"]) > 0 else "east", "east" if float(nd["wind"]) > 0 else "west"], 14, Pal.INK_SOFT)
	wind.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m.add(wind)
	m.add_button("Light the lamp", "primary", "start", Callable(), "bulb")
	m.add_button("Not yet", "ghost", "home", Callable(), "home")
	return m


static func choice(k: Keeper, choice_id: String) -> KitModal:
	var c := k.choice_def(choice_id)
	var m := KitModal.new(str(c["title"]), false, 380.0)
	m.name = "ChoiceModal"
	m.add_text(str(c["text"]), 16.0)
	for o in c["options"]:
		var b := m.add_button(str(o["label"]), "primary" if str(o["id"]) == "refuse" else "secondary", "choose_" + str(o["id"]))
		b.name = "Choose%sButton" % str(o["id"]).to_pascal_case()
	var note := UI.label("This choice is kept. It changes the diary and how the story ends.", 13, Pal.INK_SOFT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m.add(note)
	return m


## Why each ship ended as it did, in plain words.
static func ship_line(n: Night, sh: Dictionary) -> String:
	match str(sh["state"]):
		"rescued":
			return "%s - home safe." % str(sh["name"])
		"wrecked":
			var dark := float(sh["dark_run"])
			if dark > 0.05:
				return "%s - drifted onto a reef after %d s in the dark." % [str(sh["name"]), int(ceil(dark))]
			return "%s - had drifted too far to steer clear of the reef in time." % str(sh["name"])
	return "%s - still at sea." % str(sh["name"])


static func result(k: Keeper, n: Night, r: Dictionary, paid: Dictionary) -> KitModal:
	var won := bool(r["won"])
	var m := KitModal.new("Night won" if won else "The night is lost", false, 390.0)
	m.name = "ResultModal"
	var big := UI.label("%d of %d home" % [int(r["count"]), int(r["ships"])], 28, Pal.SEA_GREEN if won else Pal.RUST, true)
	big.name = "ResultCount"
	UI.fit(big, 16)
	m.add(big)
	m.add_text("You needed %d. %s" % [int(r["need"]), "Every chapter so far is kept." if not won else ""], 15.0)
	var why := UI.vbox(4)
	why.name = "ResultWhy"
	for sh in n.ships:
		var row := UI.hbox(8)
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(22, 22)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := str(sh["state"])
		ic.draw.connect(func() -> void: ShipArt.mark(ic, Vector2(11, 11), 9.0, "home" if st == "rescued" else "wreck"))
		row.add_child(ic)
		var l := UI.label(ship_line(n, sh), 14, Pal.INK if st == "rescued" else Pal.RUST, false, HORIZONTAL_ALIGNMENT_LEFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		why.add_child(row)
	m.add(why)
	if bool(paid["banked"]):
		var text := "+%d coins" % int(paid["coins"])
		if int(paid["bonus"]) > 0:
			text += " (including %d for the night)" % int(paid["bonus"])
		var cl := UI.label(text + ".", 15, Pal.LANTERN_DEEP, true)
		cl.name = "ResultCoins"
		m.add(cl)
	if not str(paid["page"]).is_empty():
		var pl := UI.label("A new page in the diary.", 15, Pal.INK, true)
		pl.name = "ResultPage"
		m.add(pl)
	if not str(paid["ending"]).is_empty():
		var el := UI.label("The story is complete: %s." % str(k.ending_def().get("title", "")), 15, Pal.INK, true)
		el.name = "ResultEnding"
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		m.add(el)
	var last := int(r["night"]) >= k.nights().size() - 1
	if won and not last:
		m.add_button("Next night", "primary", "next", Callable(), "play")
	elif not won:
		m.add_button("Try again", "primary", "retry", Callable(), "retry")
	m.add_button("Read the diary", "secondary" if not (won and last) else "primary", "diary", Callable(), "book")
	m.add_button("Harbour", "ghost", "home", Callable(), "home")
	return m
