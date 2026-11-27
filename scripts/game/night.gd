class_name Night
extends RefCounted
## One night's watch, stepped at a fixed 1/60 s. The beam turns towards
## where the player aims it; holding BEAM widens and lengthens it and burns
## oil. Each ship sails its route towards a harbour. A ship the beam shows
## (in the cone, and - if it is inside fog - only in a boosted beam) sails at
## full speed and steers back onto its course; a ship left in the dark slows
## and drifts with the wind. A ship that touches a reef is wrecked (crews
## always get ashore); before that it fires a warning. A ship that reaches
## its harbour mouth is brought home, once.
##
## The beam's shape is one polygon (cone_polygon) that the screen draws and
## that the hit test agrees with (blueprint T01).

const DT := 1.0 / 60.0

var db: Dictionary
var def: Dictionary
var index: int
var time: float = 0.0
var angle: float = 0.0          # degrees from north, + east: where the beam points now
var aim: float = 0.0            # where the player wants it
var boosting: bool = false      # BEAM held (and oil left)
var boost_held: bool = false
var fuel: float = 0.0
var fuel_max: float = 0.0
var half_angle: float = 10.0
var wind: float = 1.0
var ships: Array[Dictionary] = []
var reefs: Array[Dictionary] = []
var fog: Array[Dictionary] = []
var events: Array[Dictionary] = []
var done: bool = false
var steps: int = 0

var _t: Dictionary
var _lamp: Vector2


## `gear`: {"lens": 0..2, "tank": 0..2}; `flags`: the story so far (the deal).
func _init(p_db: Dictionary, p_index: int, gear: Dictionary = {}, flags: Dictionary = {}) -> void:
	db = p_db
	index = p_index
	def = db["nights"]["nights"][index]
	_t = db["tuning"]
	var lamp: Array = _t["world"]["lamp"]
	_lamp = Vector2(float(lamp[0]), float(lamp[1]))
	wind = float(def["wind"])
	half_angle = float((_t["lens"]["half_angle"] as Array)[clampi(int(gear.get("lens", 0)), 0, 2)])
	fuel_max = float((_t["tank"]["seconds"] as Array)[clampi(int(gear.get("tank", 0)), 0, 2)])
	fuel = fuel_max
	for r in def["reefs"]:
		reefs.append({"c": Vector2(float(r[0]), float(r[1])), "r": float(r[2])})
	for f in def["fog"]:
		fog.append({"c": Vector2(float(f[0]), float(f[1])), "r": float(f[2])})
	var travelers := {}
	for tr in db["ships"]["travelers"]:
		travelers[str(tr["id"])] = tr
	var n := 0
	for sd in def["ships"]:
		var traveler := str(sd.get("traveler", ""))
		var kind := str(travelers[traveler]["kind"]) if not traveler.is_empty() else str(sd["kind"])
		var route := PackedVector2Array()
		for p in sd["route"]:
			route.append(Vector2(float(p[0]), float(p[1])))
		var cum := PackedFloat32Array([0.0])
		for i in range(1, route.size()):
			cum.append(cum[i - 1] + route[i - 1].distance_to(route[i]))
		var kd: Dictionary = db["ships"]["kinds"][kind]
		var auto := traveler == "grey_gull" and str(flags.get("deal", "")) == "accept" and def.has("choice")
		ships.append({
			"id": n, "traveler": traveler, "kind": kind,
			"name": str(travelers[traveler]["name"]) if not traveler.is_empty() else str(sd["name"]),
			"route": route, "cum": cum, "length": cum[cum.size() - 1], "start": float(sd["start"]),
			"speed": float(kd["speed"]), "size": float(kd["size"]), "auto": auto,
			"state": "waiting", "s": 0.0, "d": 0.0, "seen": false, "in_fog": false,
			"dark_run": 0.0, "lit_total": 0.0, "warned": false, "warn_at": -1.0, "flare_in": 0.0, "reef": -1, "t_end": -1.0,
		})
		n += 1


# ---- the beam --------------------------------------------------------------------------------
func lamp() -> Vector2:
	return _lamp


func set_aim(deg: float) -> void:
	var most := float(_t["beam"]["max_angle"])
	aim = clampf(deg, -most, most)


func set_boost(on: bool) -> void:
	boost_held = on


func range_now() -> float:
	return float(_t["beam"]["boost_range"]) if boosting else float(_t["beam"]["range"])


func half_now() -> float:
	return half_angle + (float(_t["beam"]["boost_half_angle"]) - float(_t["beam"]["half_angle"]) if boosting else 0.0)


## Unit vector the beam points along.
func direction() -> Vector2:
	return Vector2(sin(deg_to_rad(angle)), -cos(deg_to_rad(angle)))


## The lit area as a polygon in sea metres: the lamp, then the far arc. The screen draws exactly this.
func cone_polygon(segments: int = 48) -> PackedVector2Array:
	var pts := PackedVector2Array([_lamp])
	var r := range_now()
	var h := half_now()
	for i in segments + 1:
		var a := deg_to_rad(angle - h + 2.0 * h * float(i) / float(segments))
		pts.append(_lamp + Vector2(sin(a), -cos(a)) * r)
	return pts


## Is this point inside the beam? (Distance from the lamp within reach, bearing within the half-angle.)
func lit_point(p: Vector2) -> bool:
	var v := p - _lamp
	var dist := v.length()
	if dist > range_now() or dist < 0.001:
		return dist < 0.001
	var bearing := rad_to_deg(atan2(v.x, -v.y))
	return absf(wrapf(bearing - angle, -180.0, 180.0)) <= half_now()


func in_fog(p: Vector2) -> bool:
	for f in fog:
		if p.distance_to(f["c"]) <= float(f["r"]):
			return true
	return false


# ---- ships -------------------------------------------------------------------------------------------
## Where a ship is: its point along the route, pushed sideways (east-west) by its drift.
func ship_pos(sh: Dictionary) -> Vector2:
	return route_point(sh, float(sh["s"])) + Vector2(float(sh["d"]), 0.0)


func route_point(sh: Dictionary, s: float) -> Vector2:
	var route: PackedVector2Array = sh["route"]
	var cum: PackedFloat32Array = sh["cum"]
	if s <= 0.0:
		return route[0]
	for i in range(1, route.size()):
		if s <= cum[i]:
			var seg := cum[i] - cum[i - 1]
			return route[i - 1].lerp(route[i], (s - cum[i - 1]) / maxf(0.001, seg))
	return route[route.size() - 1]


## Which way the ship is heading (unit vector), for drawing.
func heading(sh: Dictionary) -> Vector2:
	var a := route_point(sh, float(sh["s"]))
	var b := route_point(sh, float(sh["s"]) + 2.0)
	return (b - a).normalized() if a.distance_to(b) > 0.01 else Vector2(0, 1)


func ship_radius(sh: Dictionary) -> float:
	return float(_t["ship"]["radius"]) * float(sh["size"])


## Would the beam show this ship right now? In the cone, and through fog only when boosted.
func shows(sh: Dictionary) -> bool:
	var p := ship_pos(sh)
	if not lit_point(p):
		return false
	return boosting or not in_fog(p)


## The narrowest gap between a ship's hull and any reef, and which reef.
func reef_gap(sh: Dictionary) -> Dictionary:
	var p := ship_pos(sh)
	var best := INF
	var which := -1
	for i in reefs.size():
		var g := p.distance_to(reefs[i]["c"]) - float(reefs[i]["r"]) - ship_radius(sh)
		if g < best:
			best = g
			which = i
	return {"gap": best, "reef": which}


func sailing() -> Array:
	return ships.filter(func(sh: Dictionary) -> bool: return str(sh["state"]) == "sailing")


# ---- one step ---------------------------------------------------------------------------------------
func step() -> void:
	if done:
		return
	steps += 1
	time += DT
	var ts: Dictionary = _t["ship"]
	# the beam turns towards the aim at a steady speed
	var turn := float(_t["beam"]["turn_speed"]) * DT
	angle = aim if absf(aim - angle) <= turn else angle + signf(aim - angle) * turn
	# oil: burns while boosting, creeps back while not
	boosting = boost_held and fuel > 0.0
	if boosting:
		fuel = maxf(0.0, fuel - DT)
		if fuel <= 0.0:
			boosting = false
			events.append({"type": "out_of_oil"})
	else:
		fuel = minf(fuel_max, fuel + float(_t["fuel_regen"]) * DT)
	# fog drifts with the wind and wraps round
	var w := float(_t["world"]["width"])
	for f in fog:
		var c: Vector2 = f["c"]
		c.x += wind * float(_t["fog_speed"]) * DT
		if c.x > w + float(f["r"]):
			c.x = -float(f["r"])
		elif c.x < -float(f["r"]):
			c.x = w + float(f["r"])
		f["c"] = c
	for sh in ships:
		match str(sh["state"]):
			"waiting":
				if time >= float(sh["start"]):
					sh["state"] = "sailing"
					events.append({"type": "signal", "ship": int(sh["id"])})
			"sailing":
				_sail(sh, ts)
	if not done and ships.all(func(sh: Dictionary) -> bool: return str(sh["state"]) in ["rescued", "wrecked"]):
		done = true
		events.append({"type": "done"})


func _sail(sh: Dictionary, ts: Dictionary) -> void:
	var seen := shows(sh)
	if seen and not bool(sh["seen"]):
		events.append({"type": "caught", "ship": int(sh["id"]), "fog": in_fog(ship_pos(sh))})
	sh["seen"] = seen
	sh["in_fog"] = in_fog(ship_pos(sh))
	var guided := seen or bool(sh["auto"])
	if guided:
		sh["dark_run"] = 0.0
		sh["lit_total"] = float(sh["lit_total"]) + DT
		var d := float(sh["d"])
		sh["d"] = move_toward(d, 0.0, float(ts["correct"]) * DT)
	else:
		sh["dark_run"] = float(sh["dark_run"]) + DT
		sh["d"] = clampf(float(sh["d"]) + wind * float(ts["drift"]) * DT, -float(ts["max_drift"]), float(ts["max_drift"]))
		sh["flare_in"] = float(sh["flare_in"]) - DT
		if float(sh["flare_in"]) <= 0.0:
			sh["flare_in"] = float(ts["flare_every"])
			events.append({"type": "flare", "ship": int(sh["id"])})
	var v := float(sh["speed"]) * (1.0 if guided else float(ts["dark_speed"]))
	sh["s"] = minf(float(sh["length"]), float(sh["s"]) + v * DT)
	# reefs: the warning first, then the wreck - both from the same distance test
	var rg := reef_gap(sh)
	if float(rg["gap"]) <= 0.0:
		sh["state"] = "wrecked"
		sh["reef"] = int(rg["reef"])
		sh["t_end"] = time
		events.append({"type": "wreck", "ship": int(sh["id"]), "reef": int(rg["reef"]), "dark": float(sh["dark_run"]), "pos": ship_pos(sh)})
		return
	# the warning: this ship would touch a reef within the next few seconds, lit as it is now or left dark
	# (only worth predicting when a reef is within reach of the next few seconds)
	var reach := (float(sh["speed"]) + float(ts["drift"])) * (float(ts["warn_secs"]) + 0.5) + 1.0
	var hit := will_hit(sh, guided, float(ts["warn_secs"])) if float(rg["gap"]) <= reach else -1
	if hit >= 0:
		if not bool(sh["warned"]):
			sh["warned"] = true
			sh["warn_at"] = time
			events.append({"type": "warn", "ship": int(sh["id"]), "reef": hit})
	elif bool(sh["warned"]) and (float(rg["gap"]) > reach or will_hit(sh, guided, float(ts["warn_secs"]) + 0.5) < 0):
		sh["warned"] = false
	if float(sh["s"]) >= float(sh["length"]) - 0.001:
		sh["state"] = "rescued"
		sh["t_end"] = time
		events.append({"type": "rescued", "ship": int(sh["id"])})


## The reef this ship would touch within `secs` - kept lit, left dark, or flickering in between -
## or -1. The warning rests on this, so it comes before any wreck, whatever the player does next.
func will_hit(sh: Dictionary, _guided_now: bool, secs: float) -> int:
	var ts: Dictionary = _t["ship"]
	var rad := ship_radius(sh)
	# three futures: kept in the light, left in the dark, and flickering in between (holding its line at full speed)
	for mode in ["lit", "dark", "hold"]:
		var v := float(sh["speed"]) * (float(ts["dark_speed"]) if mode == "dark" else 1.0)
		var tau := 0.1
		while tau <= secs + 0.001:
			var d := float(sh["d"])
			if mode == "lit":
				d = move_toward(d, 0.0, float(ts["correct"]) * tau)
			elif mode == "dark":
				d = clampf(d + wind * float(ts["drift"]) * tau, -float(ts["max_drift"]), float(ts["max_drift"]))
			var p := route_point(sh, minf(float(sh["length"]), float(sh["s"]) + v * tau)) + Vector2(d, 0.0)
			for i in reefs.size():
				if p.distance_to(reefs[i]["c"]) - float(reefs[i]["r"]) - rad <= 0.0:
					return i
			tau += 0.1
	return -1


# ---- the outcome ----------------------------------------------------------------------------------------
func rescued_ids() -> Array:
	var out: Array = []
	for sh in ships:
		if str(sh["state"]) == "rescued":
			out.append(int(sh["id"]))
	return out


func result() -> Dictionary:
	var rescued: Array = []
	var travelers: Array = []
	var wrecks: Array = []
	for sh in ships:
		if str(sh["state"]) == "rescued":
			rescued.append(int(sh["id"]))
			if not str(sh["traveler"]).is_empty():
				travelers.append(str(sh["traveler"]))
		elif str(sh["state"]) == "wrecked":
			wrecks.append({"ship": int(sh["id"]), "name": str(sh["name"]), "reef": int(sh["reef"]), "dark": float(sh["dark_run"])})
	var need := int(def["need"])
	return {"night": index, "id": str(def["id"]), "rescued": rescued, "count": rescued.size(), "ships": ships.size(), "need": need,
		"won": done and rescued.size() >= need, "travelers": travelers, "wrecks": wrecks, "time": time}


## Runs to the end. `player`: a Callable(night) called every step to steer (the reference keeper), or none.
func run_to_end(player: Callable = Callable(), limit_seconds: float = 600.0) -> Dictionary:
	var guard := 0
	while not done and guard < int(limit_seconds * 60.0):
		guard += 1
		if player.is_valid():
			player.call(self)
		step()
	return result()
