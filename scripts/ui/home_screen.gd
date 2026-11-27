extends Screen
## The harbour menu: the title, one big PLAY / CONTINUE button, how far the
## story has come, and the way to the diary and the workshop. The lighthouse
## sweeps the sea behind.

var _back: HarborBackdrop


func _enter() -> void:
	App.set_state("HOME")
	Audio.play_music("theme")
	var k := Progress.keeper(Save.data)
	_back = HarborBackdrop.new()
	_back.name = "Harbor"
	add_child(_back)

	var safe := UI.safe_area(20.0, 520.0)
	add_child(safe)
	var col := UI.vbox(8)
	safe.add_child(col)
	var top := UI.hbox(8)
	col.add_child(top)
	var badge := UI.card(0.0, Draw.alpha(Pal.PAPER, 0.94), false)
	badge.name = "CoinBadge"
	var bsb := badge.get_theme_stylebox("panel") as StyleBoxFlat
	bsb.set_corner_radius_all(26)
	bsb.content_margin_left = 12
	bsb.content_margin_right = 16
	bsb.content_margin_top = 8
	bsb.content_margin_bottom = 8
	var count := UI.label("%d coins - night %d of %d" % [k.coins(), mini(k.open_night() + 1, k.nights().size()), k.nights().size()], 15, Pal.INK, true)
	count.name = "CoinCount"
	badge.add_child(count)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(badge)
	top.add_child(UI.spacer(true))
	var settings := UI.icon_button("gear", 52.0, "secondary")
	settings.name = "SettingsButton"
	settings.pressed.connect(func() -> void: Panels.open_settings())
	top.add_child(settings)

	var logo := UI.vbox(0)
	logo.name = "Logo"
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(logo)
	var t1 := UI.fit(UI.title("THE LAST", 34.0 / UI.text_scale, Pal.MIST))
	logo.add_child(UI.snug(t1, 0.8))
	var t2 := UI.fit(UI.title("LIGHTHOUSE", 52.0 / UI.text_scale, Pal.LANTERN))
	logo.add_child(UI.snug(t2, 0.8))
	var tag := UI.label("Every ship out there is someone's story. Bring them home.", 16, Pal.PAPER, true)
	tag.name = "Tagline"
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(tag)
	col.add_child(UI.spacer(true))

	var next := UI.card(10.0, Draw.alpha(Pal.PAPER, 0.94), false)
	next.name = "NextCard"
	var nrow := UI.hbox(8)
	nrow.add_child(KitIcon.new("flag", Pal.OCEAN, 22))
	var goal := UI.label(_progress_line(k), 15, Pal.INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	goal.name = "ProgressLine"
	goal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nrow.add_child(goal)
	next.add_child(nrow)
	col.add_child(next)
	var row := UI.hbox(8)
	col.add_child(row)
	for entry in [["DiaryButton", "Diary", "book", "diary"], ["WorkshopButton", "Workshop", "gear", "workshop"]]:
		var b := UI.button(str(entry[1]), "secondary", str(entry[2]))
		b.name = str(entry[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var to := str(entry[3])
		b.pressed.connect(func() -> void: App.go(to, {}))
		row.add_child(b)
	var play := UI.button("CONTINUE" if Progress.has_played(Save.data) else "PLAY", "primary", "play")
	play.name = "PlayButton"
	play.custom_minimum_size.y = 68
	play.pressed.connect(func() -> void: App.go("watch", {"night": k.open_night()}))
	col.add_child(play)
	Fx.rise_in(play, 0.05)


func _progress_line(k: Keeper) -> String:
	if not Progress.has_played(Save.data):
		return "The old keeper is gone. Tonight the lamp is yours."
	if k.finished():
		return "The story is told: %s. Any night can be watched again from the diary." % str(k.ending_def().get("title", ""))
	var nd := k.night_def(k.open_night())
	return "Next: Night %d, %s. %d diary page%s written." % [k.open_night() + 1, str(nd["name"]), (k.s["diary"] as Dictionary).size(), "" if (k.s["diary"] as Dictionary).size() == 1 else "s"]


func _process(_delta: float) -> void:
	var tag := find_child("Tagline", true, false) as Control
	var next := find_child("NextCard", true, false) as Control
	if tag == null or next == null:
		return
	var top := tag.get_global_rect().end.y
	_back.area = Rect2(0.0, top, App.viewport_size().x, maxf(160.0, next.get_global_rect().position.y + 20.0 - top))


func on_back() -> bool:
	return false
