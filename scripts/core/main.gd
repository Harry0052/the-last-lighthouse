extends Node
## Boot: load content and the save file, configure the UI kit, start the flow.

const HOW_TO_PLAY := "You keep the last working lighthouse on the coast. Each night, ships caught in the storm call for your light.\n\nDrag sideways anywhere on the sea to turn the beam (or tap the sea to point it there). A ship in the beam sails at full speed and steers back onto its course. A ship left in the dark slows down and drifts with the wind, and the reefs are waiting. When a ship drifts close to a reef, a ring and a warning triangle appear around it: get the light on it.\n\nHold BEAM for a longer, wider beam that also cuts through fog (a ship in fog only shows in a boosted beam). BEAM burns lamp oil; the oil creeps back while the beam rests.\n\nBring home enough ships to win the night. Every ship brought home pays coins; spend them in the Workshop on a wider lens or a bigger oil tank. Every night you win writes a page in the diary, and what you choose along the way changes how the story ends.\n\nIf the sea is too dark to read, turn on Brighter sea in the settings."


func _ready() -> void:
	GameData.load_all()
	Save.setup(Progress.DEFAULTS, Progress.SAVE_VERSION, Callable(), Progress.sanitize)
	var body: FontFile = load("res://assets/fonts/Nunito-Variable.ttf")
	var display: FontFile = load("res://assets/fonts/Lora-Variable.ttf")
	UI.configure(Pal.ui(), UI.weight(body, 500), UI.weight(body, 800), UI.weight(display, 700), 18.0)
	UI.text_scale = 1.15 if bool(Save.setting("large_text", false)) else 1.0
	App.start(self, {
		"screens": {
			"home": load("res://scenes/home.tscn"),
			"watch": load("res://scenes/watch.tscn"),
			"diary": load("res://scenes/diary.tscn"),
			"workshop": load("res://scenes/workshop.tscn"),
		},
		"first": "home",
		"bg": Pal.OCEAN,
		"pause_modal": _pause_modal,
		"how_to_play": _how_to_play,
		"extra_toggles": [{"label": "Brighter sea", "key": "bright_sea", "icon": "eye"}],
		"version": "The Last Lighthouse %s" % str(ProjectSettings.get_setting("application/config/version", "1.0.0")),
		"credits": "The Last Lighthouse\nGame design, code, art and sound are original to this project.\n\nFonts: Nunito and Lora, used under the SIL Open Font License 1.1.",
	})


func _how_to_play() -> void:
	App.push_modal(Panels.text_modal("How to play", HOW_TO_PLAY))


func _pause_modal() -> KitModal:
	var m := KitModal.new("Paused", true, 340.0)
	var mid: bool = App.current != null and App.current.get("night") != null and App.current.get("sim") == App.current.get("night") and not bool(App.current.get("ended"))
	if mid:
		var l := UI.label("The sea is holding still. Leaving now abandons tonight: nothing is paid and nothing is lost.", 15, Pal.INK_SOFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		m.add(l)
	m.add_button("Resume", "primary", "resume", Callable(), "play")
	m.add_action("Settings", "secondary", func() -> void: Panels.open_settings(), "gear")
	if mid:
		m.add_action("Restart the night", "secondary", func() -> void:
			var sure: bool = await App.confirm("Restart the night?", "Tonight starts again from the beginning.", "Restart", "Keep watching")
			if sure:
				App.resume()
				App.go("watch", {"night": int(App.current.get("index"))}), "retry", "Restart")
	m.add_action("Leave the night" if mid else "Save & go home", "ghost", func() -> void:
		if App.current != null and App.current.has_method("leave_to_home"):
			App.current.call("leave_to_home")
		else:
			App.go("home", {}), "home", "PauseHome")
	return m
