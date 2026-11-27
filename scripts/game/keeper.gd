class_name Keeper
extends RefCounted
## The keeper between nights: coins, the two upgrades (lens and oil tank),
## which nights are open and won, the choice made on the radio, the diary
## pages written and the ending reached. Plain data in, plain data out: `s`
## is the saved state (Save.data["keeper"]), changed in place. Every action
## returns {"ok", "why", "text"}; a refused action changes nothing.

var db: Dictionary
var s: Dictionary
var events: Array[Dictionary] = []

var _travelers: Dictionary = {}


func _init(p_db: Dictionary, state: Dictionary) -> void:
	db = p_db
	s = state
	for tr in db["ships"]["travelers"]:
		_travelers[str(tr["id"])] = tr
	repair()
	events.clear()


# ---- content -------------------------------------------------------------------------------
func nights() -> Array:
	return db["nights"]["nights"]


func night_def(index: int) -> Dictionary:
	return nights()[clampi(index, 0, nights().size() - 1)]


func traveler(id: String) -> Dictionary:
	return _travelers.get(id, {})


func traveler_ids() -> Array:
	return _travelers.keys()


func choice_def(id: String) -> Dictionary:
	return db["story"]["choices"].get(id, {})


# ---- state ----------------------------------------------------------------------------------
func coins() -> int:
	return int(s["coins"])


## The furthest night open to play (0-based). Every night up to it can be replayed.
func open_night() -> int:
	return int(s["night"])


func is_open(index: int) -> bool:
	return index >= 0 and index <= mini(open_night(), nights().size() - 1)


func is_won(index: int) -> bool:
	return (s["won"] as Array).has(str(night_def(index)["id"]))


func finished() -> bool:
	return not str(s["ending"]).is_empty()


func gear() -> Dictionary:
	return {"lens": int(s["lens"]), "tank": int(s["tank"])}


func flags() -> Dictionary:
	return s["flags"]


## The choice that must be made before night `index` can start ("" when none, or already made).
func pending_choice(index: int) -> String:
	var c := str(night_def(index).get("choice", ""))
	if c.is_empty() or (s["flags"] as Dictionary).has(c):
		return ""
	return c


# ---- the workshop ------------------------------------------------------------------------------
func upgrade_cost(kind: String) -> int:
	var costs: Array = db["tuning"][kind]["costs"]
	var lvl := int(s[kind])
	return int(costs[lvl]) if lvl < costs.size() else -1


func buy(kind: String) -> Dictionary:
	if not ["lens", "tank"].has(kind):
		return _no("unknown", "There is no such upgrade.")
	var cost := upgrade_cost(kind)
	if cost < 0:
		return _no("max", "That is as good as it gets.")
	if coins() < cost:
		return _no("coins", "That costs %d. You have %d." % [cost, coins()])
	s["coins"] = coins() - cost
	s[kind] = int(s[kind]) + 1
	events.append({"type": "upgrade", "kind": kind, "level": int(s[kind]), "cost": cost})
	return {"ok": true, "cost": cost}


# ---- the radio -----------------------------------------------------------------------------------
## Makes a story choice, once. The option's coins are paid once, with the choice.
func choose(choice_id: String, option_id: String) -> Dictionary:
	var c := choice_def(choice_id)
	if c.is_empty():
		return _no("unknown", "There is no such choice.")
	if (s["flags"] as Dictionary).has(choice_id):
		return _no("made", "That choice is already made.")
	var opt: Dictionary = {}
	for o in c["options"]:
		if str(o["id"]) == option_id:
			opt = o
	if opt.is_empty():
		return _no("unknown", "There is no such answer.")
	s["flags"][choice_id] = option_id
	s["coins"] = coins() + int(opt.get("coins", 0))
	events.append({"type": "choice", "choice": choice_id, "option": option_id, "coins": int(opt.get("coins", 0))})
	return {"ok": true, "coins": int(opt.get("coins", 0)), "text": str(opt.get("result", ""))}


# ---- after a night ---------------------------------------------------------------------------------
## A watch is counted when it starts; its id makes the end-of-night pay idempotent (T03).
func begin_watch() -> int:
	var id := int(s["next_watch"])
	s["next_watch"] = id + 1
	return id


func ship_coins(n_result: Dictionary, ships: Array) -> int:
	var total := 0
	for id in n_result["rescued"]:
		var sh: Dictionary = ships[int(id)]
		total += int(db["tuning"]["coins"]["traveler"]) if not str(sh["traveler"]).is_empty() else int(db["tuning"]["coins"]["ship"])
	return total


## Pays for a finished night, once per watch: coins for every ship brought home and,
## for a win, the night's bonus, the next night, the diary page and (after the last) the ending.
func bank(watch_id: int, r: Dictionary, ships: Array) -> Dictionary:
	var out := {"banked": false, "coins": 0, "bonus": 0, "page": "", "ending": "", "next": false, "first_win": false}
	if watch_id <= int(s["last_banked"]):
		return out
	s["last_banked"] = watch_id
	out["banked"] = true
	var idx := int(r["night"])
	var nd := night_def(idx)
	var earned := ship_coins(r, ships)
	var best: Dictionary = s["best"]
	best[str(nd["id"])] = maxi(int(best.get(str(nd["id"]), 0)), int(r["count"]))
	for t in r["travelers"]:
		if not (s["met"] as Array).has(str(t)):
			(s["met"] as Array).append(str(t))
	if bool(r["won"]):
		if not is_won(idx):
			out["first_win"] = true
			(s["won"] as Array).append(str(nd["id"]))
			out["bonus"] = int(nd["coins_win"])
			earned += int(nd["coins_win"])
			var page := _pick_page(str(nd["id"]), r, ships)
			if not page.is_empty():
				s["diary"][str(nd["id"])] = page
				out["page"] = page
		if idx == open_night() and idx + 1 < nights().size():
			s["night"] = idx + 1
			out["next"] = true
		if idx == nights().size() - 1 and str(s["ending"]).is_empty():
			s["ending"] = _pick_ending(r, ships)
			out["ending"] = str(s["ending"])
	out["coins"] = earned
	s["coins"] = coins() + earned
	events.append({"type": "banked", "coins": earned})
	return out


func _conditions_hold(e: Dictionary, r: Dictionary, ships: Array) -> bool:
	var rescued_travelers: Array = r["travelers"]
	if e.has("deal") and str((s["flags"] as Dictionary).get("deal", "")) != str(e["deal"]):
		return false
	if e.has("all") and bool(e["all"]) != (int(r["count"]) == ships.size()):
		return false
	for t in e.get("rescued", []):
		if not rescued_travelers.has(str(t)):
			return false
	for t in e.get("missed", []):
		if rescued_travelers.has(str(t)):
			return false
	return true


func _pick_page(night_id: String, r: Dictionary, ships: Array) -> String:
	for e in db["story"]["diary"]:
		if str(e["night"]) == night_id and _conditions_hold(e, r, ships):
			return str(e["id"])
	return ""


func _pick_ending(r: Dictionary, ships: Array) -> String:
	for e in db["story"]["endings"]:
		if _conditions_hold(e, r, ships):
			return str(e["id"])
	return "quiet"


func page_text(page_id: String) -> String:
	for e in db["story"]["diary"]:
		if str(e["id"]) == page_id:
			return str(e["text"])
	return ""


func ending_def() -> Dictionary:
	for e in db["story"]["endings"]:
		if str(e["id"]) == str(s["ending"]):
			return e
	return {}


# ---- repair -------------------------------------------------------------------------------------------
func repair() -> void:
	var fresh := not (typeof(s.get("started")) == TYPE_BOOL and bool(s["started"]))
	s["started"] = true
	s["coins"] = maxi(0, int(_num(s.get("coins"), 0.0))) if not fresh else 0
	s["night"] = clampi(int(_num(s.get("night"), 0.0)), 0, nights().size() - 1)
	s["lens"] = clampi(int(_num(s.get("lens"), 0.0)), 0, (db["tuning"]["lens"]["costs"] as Array).size())
	s["tank"] = clampi(int(_num(s.get("tank"), 0.0)), 0, (db["tuning"]["tank"]["costs"] as Array).size())
	s["last_banked"] = maxi(0, int(_num(s.get("last_banked"), 0.0)))
	s["next_watch"] = maxi(int(s["last_banked"]) + 1, int(_num(s.get("next_watch"), 1.0)))
	var ids: Array = []
	for n in nights():
		ids.append(str(n["id"]))
	s["won"] = _clean(s.get("won"), ids)
	# every won night opens the one after it
	for w in s["won"]:
		s["night"] = maxi(int(s["night"]), mini(ids.find(w) + 1, nights().size() - 1))
	s["met"] = _clean(s.get("met"), _travelers.keys())
	var flags: Dictionary = s["flags"] if typeof(s.get("flags")) == TYPE_DICTIONARY else {}
	for k in flags.keys():
		var c := choice_def(str(k))
		var valid := false
		if not c.is_empty():
			for o in c["options"]:
				if str(o["id"]) == str(flags[k]):
					valid = true
		if not valid or typeof(flags[k]) != TYPE_STRING:
			flags.erase(k)
	s["flags"] = flags
	var pages := {}
	for e in db["story"]["diary"]:
		pages[str(e["id"])] = str(e["night"])
	var diary: Dictionary = s["diary"] if typeof(s.get("diary")) == TYPE_DICTIONARY else {}
	for k in diary.keys():
		if typeof(diary[k]) != TYPE_STRING or str(pages.get(str(diary[k]), "")) != str(k) or not (s["won"] as Array).has(str(k)):
			diary.erase(k)
	s["diary"] = diary
	var best: Dictionary = s["best"] if typeof(s.get("best")) == TYPE_DICTIONARY else {}
	for k in best.keys():
		var v := clampi(int(_num(best[k], 0.0)), 0, 12)
		if not ids.has(str(k)):
			best.erase(k)
		elif typeof(best[k]) != TYPE_INT or int(best[k]) != v:
			best[k] = v
	s["best"] = best
	var endings: Array = []
	for e in db["story"]["endings"]:
		endings.append(str(e["id"]))
	s["ending"] = str(s.get("ending", "")) if endings.has(str(s.get("ending", ""))) and (s["won"] as Array).has(str(ids[ids.size() - 1])) else ""
	for k in s.keys():
		if not ["started", "coins", "night", "lens", "tank", "last_banked", "next_watch", "won", "met", "flags", "diary", "best", "ending"].has(k):
			s.erase(k)


static func _clean(v: Variant, known: Array) -> Array:
	var out: Array = v if typeof(v) == TYPE_ARRAY else []
	var seen := {}
	for item in out.duplicate():
		var id := str(item)
		if typeof(item) != TYPE_STRING or not known.has(id) or seen.has(id):
			out.erase(item)
		else:
			seen[id] = true
	return out


static func _num(v: Variant, fallback: float) -> float:
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return float(v) if is_finite(float(v)) else fallback
	return fallback


func _no(why: String, text: String) -> Dictionary:
	return {"ok": false, "why": why, "text": text}
