extends Screen
## The workshop: the two upgrades, each with a picture of what it does. The
## lens widens the beam; the bigger oil tank lets BEAM burn for longer.

var _keeper: Keeper
var _coins: Label
var _cards: Dictionary = {}


func _enter() -> void:
	App.set_state("HOME")
	Audio.play_music("theme")
	_keeper = Progress.keeper(Save.data)
	var bg := ColorRect.new()
	bg.color = Pal.OCEAN
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var safe := UI.safe_area(16.0, 520.0)
	add_child(safe)
	var col := UI.vbox(12)
	safe.add_child(col)
	var header := UI.hbox(10)
	col.add_child(header)
	var back := UI.icon_button("back", 52.0, "secondary")
	back.name = "BackButton"
	back.sound = "back"
	back.pressed.connect(func() -> void: App.go("home", {}))
	header.add_child(back)
	var title := UI.fit(UI.title("Workshop", 30, Pal.LANTERN))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_coins = UI.label("", 17, Pal.PAPER, true)
	_coins.name = "CoinCount"
	header.add_child(_coins)
	var list := UI.vbox(12)
	var scroll := UI.scroll(list)
	col.add_child(scroll)
	for kind in ["lens", "tank"]:
		list.add_child(_card(kind))
	var note := UI.label("Upgrades are used from the next night you keep watch.", 14, Pal.MIST)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(note)
	_refresh()


func _card(kind: String) -> PanelContainer:
	var card := UI.card(14.0, Pal.PAPER, false)
	card.name = "%sCard" % kind.to_pascal_case()
	var v := UI.vbox(8)
	card.add_child(v)
	var name := UI.label("", 18, Pal.OCEAN, true, HORIZONTAL_ALIGNMENT_LEFT)
	name.name = "%sName" % kind.to_pascal_case()
	v.add_child(name)
	var pic := Control.new()
	pic.name = "%sPicture" % kind.to_pascal_case()
	pic.custom_minimum_size = Vector2(0, 110)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.draw.connect(func() -> void: _draw_picture(pic, kind))
	v.add_child(pic)
	var what := UI.label("", 14, Pal.INK_SOFT, false, HORIZONTAL_ALIGNMENT_LEFT)
	what.name = "%sEffect" % kind.to_pascal_case()
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(what)
	var buy := UI.button("", "primary", "arrow_up")
	buy.name = "Buy%sButton" % kind.to_pascal_case()
	buy.pressed.connect(func() -> void:
		var r := _keeper.buy(kind)
		if not bool(r["ok"]):
			Audio.play("nope")
			App.toast(str(r["text"]))
			return
		Audio.play("upgrade")
		App.haptic(25)
		Save.flush()
		Fx.punch(card, 0.06, 0.25)
		_refresh())
	v.add_child(buy)
	_cards[kind] = {"name": name, "pic": pic, "what": what, "buy": buy}
	return card


func _refresh() -> void:
	_coins.text = "%d coins" % _keeper.coins()
	var t: Dictionary = GameData.db()["tuning"]
	for kind in _cards:
		var c: Dictionary = _cards[kind]
		var lvl := int(_keeper.s[kind])
		var names: Array = t[kind]["names"]
		(c["name"] as Label).text = str(names[lvl])
		var now := ""
		if kind == "lens":
			now = "Beam width: %d degrees." % int(2.0 * float(t["lens"]["half_angle"][lvl]))
		else:
			now = "BEAM burns for %d seconds a night." % int(t["tank"]["seconds"][lvl])
		var cost := _keeper.upgrade_cost(kind)
		var b: KitButton = c["buy"]
		if cost < 0:
			(c["what"] as Label).text = now + " The best there is."
			b.text = "Fully upgraded"
			b.set_kind("secondary")
		else:
			var next := "%s: %s" % [str(names[lvl + 1]), ("beam %d degrees wide" % int(2.0 * float(t["lens"]["half_angle"][lvl + 1]))) if kind == "lens" else ("BEAM for %d seconds" % int(t["tank"]["seconds"][lvl + 1]))]
			(c["what"] as Label).text = "%s Next - %s." % [now, next]
			b.text = "Upgrade  %d" % cost
			b.set_kind("primary" if _keeper.coins() >= cost else "secondary")
		(c["pic"] as Control).queue_redraw()


func _draw_picture(pic: Control, kind: String) -> void:
	var r := Rect2(Vector2.ZERO, pic.size)
	Draw.rounded_rect(pic, r, Pal.OCEAN, 12.0)
	var t: Dictionary = GameData.db()["tuning"]
	var lvl := int(_keeper.s[kind])
	if kind == "lens":
		# the beam now (solid) and with the next lens (outline)
		var lamp := Vector2(r.size.x * 0.5, r.size.y - 10.0)
		var reach := r.size.y - 22.0
		var levels: Array = t["lens"]["half_angle"]
		for k in [mini(lvl + 1, levels.size() - 1), lvl]:
			var h := deg_to_rad(float(levels[k]))
			var pts := PackedVector2Array([lamp])
			for i in 17:
				var a := -h + 2.0 * h * float(i) / 16.0
				pts.append(lamp + Vector2(sin(a), -cos(a)) * reach)
			if k == lvl:
				pic.draw_colored_polygon(pts, Draw.alpha(Pal.LANTERN, 0.55))
			else:
				pts.append(lamp)
				pic.draw_polyline(pts, Draw.alpha(Pal.LANTERN_PALE, 0.8), 2.0, true)
		pic.draw_circle(lamp, 6.0, Pal.LANTERN)
	else:
		# oil: one drop per five seconds, the next tank's extra in outline
		var secs: Array = t["tank"]["seconds"]
		var have := int(float(secs[lvl]) / 5.0)
		var next := int(float(secs[mini(lvl + 1, secs.size() - 1)]) / 5.0)
		for i in next:
			var c := Vector2(r.size.x * 0.5 + (float(i) - float(next - 1) * 0.5) * 34.0, r.size.y * 0.55)
			var col := Pal.LANTERN if i < have else Draw.alpha(Pal.LANTERN_PALE, 0.35)
			pic.draw_circle(c + Vector2(0, 6), 11.0, col)
			Draw.triangle(pic, c + Vector2(0, -16), c + Vector2(-10, 3), c + Vector2(10, 3), col)


func on_back() -> bool:
	App.go("home", {})
	return true
