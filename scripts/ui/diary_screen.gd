extends Screen
## The keeper's diary: the ending (once reached), a page for every night won
## (the entry depends on who was brought home and the choice on the radio),
## a button to watch any open night again, and the travellers met so far.

var _back: Control


func _enter() -> void:
	App.set_state("HOME")
	Audio.play_music("theme")
	var k := Progress.keeper(Save.data)
	_back = ColorRect.new()
	(_back as ColorRect).color = Pal.OCEAN
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_back)
	var safe := UI.safe_area(16.0, 560.0)
	add_child(safe)
	var col := UI.vbox(10)
	safe.add_child(col)
	var header := UI.hbox(10)
	col.add_child(header)
	var back := UI.icon_button("back", 52.0, "secondary")
	back.name = "BackButton"
	back.sound = "back"
	back.pressed.connect(func() -> void: App.go("home", {}))
	header.add_child(back)
	var title := UI.fit(UI.title("Keeper's Diary", 30, Pal.LANTERN))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var list := UI.vbox(10)
	list.name = "Pages"
	var scroll := UI.scroll(list)
	scroll.name = "DiaryScroll"
	col.add_child(scroll)
	if k.finished():
		var e := k.ending_def()
		var card := _page_card(str(e["title"]), str(e["text"]), Pal.LANTERN_PALE)
		card.name = "EndingCard"
		list.add_child(card)
	for i in k.nights().size():
		var nd := k.night_def(i)
		var nid := str(nd["id"])
		var won := k.is_won(i)
		var text := k.page_text(str(k.s["diary"].get(nid, ""))) if won else ("Not written yet: win this night to write it." if k.is_open(i) else "A page still to come.")
		var card := _page_card("Night %d - %s" % [i + 1, str(nd["name"])] if k.is_open(i) else "Night %d" % (i + 1), text, Pal.PAPER if won else Pal.PAPER_DEEP)
		card.name = "Page%d" % (i + 1)
		if k.is_open(i):
			var best := int(k.s["best"].get(nid, 0))
			var b := UI.button(("Watch again - best %d/%d" % [best, (nd["ships"] as Array).size()]) if won else "Keep watch", "secondary" if won else "primary", "play")
			b.clip_text = true
			b.custom_minimum_size.x = 0
			b.name = "WatchNight%dButton" % (i + 1)
			var idx := i
			b.pressed.connect(func() -> void: App.go("watch", {"night": idx}))
			(card.get_child(0) as VBoxContainer).add_child(b)
		list.add_child(card)
	var head := UI.label("TRAVELLERS (%d of %d met)" % [(k.s["met"] as Array).size(), k.traveler_ids().size()], 14, Pal.MIST, true, HORIZONTAL_ALIGNMENT_LEFT)
	head.name = "TravellersHeading"
	list.add_child(head)
	for id in k.traveler_ids():
		var tr := k.traveler(str(id))
		var met := (k.s["met"] as Array).has(str(id))
		var card := _page_card(str(tr["name"]) if met else "Someone out at sea", ("%s %s" % [str(tr["who"]), str(tr["page"])]) if met else "Bring this traveller home to learn their story.", Pal.PAPER if met else Pal.PAPER_DEEP)
		card.name = "Traveller%s" % str(id).to_pascal_case()
		list.add_child(card)


func _page_card(title: String, text: String, bg: Color) -> PanelContainer:
	var card := UI.card(14.0, bg, false)
	var v := UI.vbox(6)
	card.add_child(v)
	var t := UI.label(title, 17, Pal.OCEAN, true, HORIZONTAL_ALIGNMENT_LEFT)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var body := UI.label(text, 15, Pal.INK, false, HORIZONTAL_ALIGNMENT_LEFT)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if UI.font_display != null:
		body.add_theme_font_override("font", UI.font_display)
	v.add_child(body)
	return card


func on_back() -> bool:
	App.go("home", {})
	return true
