class_name Progress
extends RefCounted
## SaveV1: what The Last Lighthouse keeps between sessions - the keeper's
## coins and upgrades, the nights open and won, the choice made on the radio,
## the diary pages written, the travellers met, the ending. A night in
## progress is never saved: closing the app mid-watch abandons that night
## (nothing paid, nothing lost); the diary and flags are written the moment a
## night is won (blueprint T04).

const SAVE_VERSION := 1

const DEFAULTS := {
	"settings": {"bright_sea": false},
	"keeper": {
		"started": false, "coins": 0, "night": 0, "lens": 0, "tank": 0, "last_banked": 0, "next_watch": 1,
		"won": [], "met": [], "flags": {}, "diary": {}, "best": {}, "ending": "",
	},
}


static func sanitize(d: Dictionary) -> void:
	if typeof(d.get("keeper")) != TYPE_DICTIONARY:
		d["keeper"] = (DEFAULTS["keeper"] as Dictionary).duplicate(true)
	var k := Keeper.new(GameData.db(), d["keeper"])
	if typeof(d.get("unlocked_content_ids")) == TYPE_ARRAY:
		for id in k.s["won"]:
			if not (d["unlocked_content_ids"] as Array).has(id):
				(d["unlocked_content_ids"] as Array).append(id)


static func keeper(d: Dictionary) -> Keeper:
	return Keeper.new(GameData.db(), d["keeper"])


static func has_played(d: Dictionary) -> bool:
	return int(d["keeper"]["last_banked"]) > 0 or bool(d.get("tutorial_complete", false))
