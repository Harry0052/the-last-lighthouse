class_name SeaView
extends Control
## Draws the night: the sea, the harbour cliffs, the reefs and their foam,
## each ship (dark silhouettes until the beam finds them), the fog, the
## flares, and the beam itself - drawn from the rules' own cone polygon, so
## what you see lit is exactly what counts as lit (blueprint T01). With the
## "Brighter sea" setting on, nothing on the water drops below a readable
## brightness (T06).

const WORLD := Vector2(100.0, 170.0)

var night: Night
var area: Rect2 = Rect2(0, 0, 390, 700)
var bright_sea: bool = false
var calm: bool = false              # reduced motion: no swell, no flicker
var show_routes: bool = true

var _t: float = 0.0
var _flares: Array[Dictionary] = []     # {"pos", "age"}
var _ends: Dictionary = {}              # ship id -> seconds since it came home / was wrecked (for the fade)


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	for f in _flares:
		f["age"] = float(f["age"]) + delta
	_flares = _flares.filter(func(f: Dictionary) -> bool: return float(f["age"]) < 2.2)
	for k in _ends.keys():
		_ends[k] = float(_ends[k]) + delta
	queue_redraw()


# ---- sea metres <-> screen points -----------------------------------------------------------
func scale_factor() -> float:
	return minf(area.size.x / WORLD.x, area.size.y / WORLD.y)


func origin() -> Vector2:
	var s := scale_factor()
	return Vector2(area.position.x + (area.size.x - WORLD.x * s) * 0.5, area.end.y - WORLD.y * s)


func to_screen(p: Vector2) -> Vector2:
	return origin() + p * scale_factor()


func to_world(p: Vector2) -> Vector2:
	return (p - origin()) / scale_factor()


## The beam's polygon on screen: the rules' polygon, moved into place. This is what is drawn.
func cone_screen() -> PackedVector2Array:
	var out := PackedVector2Array()
	if night == null:
		return out
	for p in night.cone_polygon():
		out.append(to_screen(p))
	return out


## Is this screen point lit? Asked of the rules, in sea metres.
func lit_at_screen(p: Vector2) -> bool:
	return night != null and night.lit_point(to_world(p))


func ship_screen(id: int) -> Vector2:
	return to_screen(night.ship_pos(night.ships[id])) if night != null and id >= 0 and id < night.ships.size() else Vector2.ZERO


## The dimmest anything on the water may be drawn (the accessibility floor).
func min_brightness() -> float:
	return 0.68 if bright_sea else 0.4


func flare(id: int) -> void:
	_flares.append({"pos": night.ship_pos(night.ships[id]), "age": 0.0})


func ship_ended(id: int) -> void:
	_ends[id] = 0.0


# ---- drawing -------------------------------------------------------------------------------------
func _draw() -> void:
	_draw_sea()
	if night == null:
		return
	_draw_land()
	if show_routes:
		_draw_routes()
	for i in night.reefs.size():
		_draw_reef(i)
	_draw_beam()
	for sh in night.ships:
		_draw_ship(sh)
	_draw_fog()
	# a boosted beam shows ships through the fog: draw those again on top
	for sh in night.ships:
		if str(sh["state"]) == "sailing" and bool(sh["in_fog"]) and bool(sh["seen"]):
			_draw_ship(sh, true)
	for f in _flares:
		_draw_flare(f)
	for sh in night.ships:
		if str(sh["state"]) == "sailing" and bool(sh["warned"]):
			_draw_warning(sh)
	_draw_lighthouse()


func _draw_sea() -> void:
	var top := Pal.OCEAN_DEEP.lerp(Pal.OCEAN_SOFT, 0.35 if bright_sea else 0.0)
	var bottom := Pal.OCEAN.lerp(Pal.OCEAN_PALE, 0.45 if bright_sea else 0.0)
	var whole := Rect2(Vector2.ZERO, get_viewport_rect().size)
	Draw.v_gradient(self, whole, [top, bottom])
	# swell lines
	var s := scale_factor()
	var rows := 26
	for i in rows:
		var y := whole.size.y * (float(i) + 0.5) / float(rows)
		var pts := PackedVector2Array()
		var phase := 0.0 if calm else _t * 0.8
		var x := 0.0
		while x <= whole.end.x + 8.0:
			pts.append(Vector2(x, y + sin(x * 0.045 + float(i) * 1.7 + phase) * 2.2 * s * 0.25))
			x += 8.0
		draw_polyline(pts, Draw.alpha(Pal.MIST, 0.06 + (0.06 if bright_sea else 0.0)), 1.0, true)


func _draw_land() -> void:
	# cliffs either side of the bottom, each with a harbour mouth and its little lights
	var h: Dictionary = night.db["tuning"]["world"]["harbors"]
	var rock := Pal.OCEAN_DEEP.lerp(Pal.ROCK, 0.7).lerp(Pal.MIST_DEEP, 0.4 if bright_sea else 0.0)
	for side in ["west", "east"]:
		var m: Array = h[side]
		var mouth := Vector2(float(m[0]), float(m[1]))
		var sx := -1.0 if side == "west" else 1.0
		var low := maxf(WORLD.y, to_world(Vector2(0, get_viewport_rect().size.y)).y + 2.0)
		# a low rocky shore below and beyond the harbour mouth, running off the side of the screen
		var shore: Array = [Vector2(-60, 146), Vector2(-2, 146), Vector2(3, 149), Vector2(6, 155), Vector2(12, 159), Vector2(17, 164), Vector2(20, low), Vector2(-60, low)]
		var pts := PackedVector2Array()
		for q in shore:
			var w: Vector2 = q
			if side == "east":
				w.x = WORLD.x - w.x
			pts.append(to_screen(w))
		draw_colored_polygon(pts, rock)
		# a lighter rim along the water's edge
		var rim := PackedVector2Array()
		for i in range(1, 6):
			rim.append(pts[i])
		draw_polyline(rim, Draw.alpha(Pal.FOAM, 0.35), 2.0, true)
		# quay lights: the harbour mouth
		for k in 3:
			var lp := to_screen(mouth + Vector2(sx * (3.0 + 2.6 * float(k)), 6.0 + float(k)))
			Draw.glow(self, lp, 7.0, Draw.alpha(Pal.LANTERN, 0.35), 8)
			draw_circle(lp, 1.8, Pal.LANTERN)
		# the harbour light on the pier head: green, with a ring (a shape as well as a colour)
		var hp := to_screen(mouth)
		Draw.glow(self, hp, 12.0, Draw.alpha(Pal.SEA_GREEN, 0.4 + (0.0 if calm else 0.15 * sin(_t * 2.0))), 10)
		Draw.ring(self, hp, 5.0, Pal.SEA_GREEN, 2.0)
		draw_circle(hp, 2.2, Pal.SEA_GREEN.lightened(0.3))


func _draw_routes() -> void:
	for sh in night.ships:
		if str(sh["state"]) != "sailing" or bool(sh["auto"]):
			continue
		var s := float(sh["s"])
		var pts := PackedVector2Array()
		var k := s
		while k <= float(sh["length"]):
			pts.append(to_screen(night.route_point(sh, k)))
			k += 3.0
		for i in range(0, pts.size() - 1, 2):
			draw_line(pts[i], pts[i + 1], Draw.alpha(Pal.MIST, 0.16 + (0.12 if bright_sea else 0.0)), 1.5, true)


func _draw_reef(i: int) -> void:
	var r: Dictionary = night.reefs[i]
	var c := to_screen(r["c"])
	var rad := float(r["r"]) * scale_factor()
	var lit := night.lit_point(r["c"])
	var a := 1.0 if lit else min_brightness()
	# foam ring, breathing
	var breathe := 0.0 if calm else sin(_t * 2.2 + float(i)) * 0.08
	Draw.ring(self, c, rad * (1.25 + breathe), Draw.alpha(Pal.FOAM, 0.55 * a), maxf(1.5, rad * 0.12))
	Draw.ring(self, c, rad * (1.55 - breathe), Draw.alpha(Pal.FOAM, 0.25 * a), maxf(1.0, rad * 0.08))
	# the rocks: three jagged lumps
	for k in 3:
		var o := Vector2(cos(float(k) * 2.1 + float(i)), sin(float(k) * 2.1 + float(i))) * rad * 0.45
		var pts := PackedVector2Array()
		var n := 7
		for j in n:
			var ang := TAU * float(j) / float(n)
			var rr := rad * (0.48 + 0.14 * sin(float(j) * 3.3 + float(k) + float(i)))
			pts.append(c + o + Vector2(cos(ang), sin(ang)) * rr)
		draw_colored_polygon(pts, Draw.alpha(Pal.ROCK.lerp(Pal.MIST, 0.35 if lit else 0.1), clampf(a + 0.1, 0.0, 1.0)))
	if lit:
		Draw.ring(self, c, rad * 0.95, Draw.alpha(Pal.RUST, 0.5), 1.5)


func _draw_beam() -> void:
	var poly := cone_screen()
	if poly.size() < 3:
		return
	var colors := PackedColorArray()
	var core := 0.62 if night.boosting else 0.42
	var edge := 0.14 if night.boosting else 0.07
	colors.append(Draw.alpha(Pal.LANTERN, core))
	for i in range(1, poly.size()):
		colors.append(Draw.alpha(Pal.LANTERN, edge))
	draw_polygon(poly, colors)
	# the beam's edges, so the boundary of "lit" is crisp
	draw_line(poly[0], poly[1], Draw.alpha(Pal.LANTERN_PALE, 0.45), 1.5, true)
	draw_line(poly[0], poly[poly.size() - 1], Draw.alpha(Pal.LANTERN_PALE, 0.45), 1.5, true)
	var arc := poly.slice(1)
	draw_polyline(arc, Draw.alpha(Pal.LANTERN_PALE, 0.25), 1.5, true)


func _ship_alpha(sh: Dictionary) -> float:
	var st := str(sh["state"])
	if st == "waiting":
		return 0.0
	if st == "rescued" or st == "wrecked":
		return clampf(1.0 - float(_ends.get(int(sh["id"]), 9.0)) / 1.6, 0.0, 1.0)
	return 1.0


func _draw_ship(sh: Dictionary, through_fog: bool = false) -> void:
	var fade := _ship_alpha(sh)
	if fade <= 0.0:
		return
	var st := str(sh["state"])
	var pos := to_screen(night.ship_pos(sh))
	var head := night.heading(sh)
	var lit := bool(sh["seen"]) or st != "sailing"
	var s := scale_factor() * float(sh["size"]) * 4.6    # the hull is as wide as the ship's collision circle
	var brightness := 1.0 if lit else min_brightness()
	var a := fade * (1.0 if lit else min_brightness() + 0.15)
	var sink := 0.0
	var tilt := 0.0
	if st == "wrecked":
		var k := clampf(float(_ends.get(int(sh["id"]), 0.0)) / 1.6, 0.0, 1.0)
		sink = k * s * 0.6
		tilt = k * 0.5
	ShipArt.ship(self, pos + Vector2(0, sink), s, str(sh["kind"]), head, {"alpha": a, "bright": brightness, "lit": lit, "tilt": tilt, "t": _t, "calm": calm})
	if st == "rescued":
		var k := clampf(float(_ends.get(int(sh["id"]), 0.0)) / 1.6, 0.0, 1.0)
		ShipArt.mark(self, pos + Vector2(0, -s * 1.6 - k * 12.0), 8.0, "home", fade)
	elif st == "wrecked":
		ShipArt.mark(self, pos + Vector2(0, -s * 1.4), 8.0, "wreck", fade)
	elif lit and not through_fog:
		Draw.glow(self, pos, s * 1.6, Draw.alpha(Pal.LANTERN, 0.18), 10)


func _draw_fog() -> void:
	for i in night.fog.size():
		var f: Dictionary = night.fog[i]
		var c := to_screen(f["c"])
		var r := float(f["r"]) * scale_factor()
		var lit := night.lit_point(f["c"])
		var base := Pal.MIST.lerp(Pal.LANTERN_PALE, 0.35 if lit else 0.0)
		# soft layered puffs
		for k in 6:
			var ang := float(k) * 1.05 + float(i) * 0.7 + (0.0 if calm else _t * 0.05)
			var o := Vector2(cos(ang), sin(ang)) * r * 0.35
			Draw.glow(self, c + o, r * 0.85, Draw.alpha(base, 0.5), 14)
		Draw.glow(self, c, r * 1.05, Draw.alpha(base, 0.55), 16)


func _draw_flare(f: Dictionary) -> void:
	var age := float(f["age"])
	var p := to_screen(f["pos"]) + Vector2(0, -age * 26.0)
	var a := clampf(1.0 - age / 2.2, 0.0, 1.0)
	Draw.glow(self, p, 16.0, Draw.alpha(Pal.FLARE, 0.5 * a), 10)
	draw_circle(p, 3.2, Draw.alpha(Pal.FLARE.lightened(0.3), a))
	# the trail
	draw_line(to_screen(f["pos"]), p, Draw.alpha(Pal.FLARE, 0.35 * a), 1.5, true)


func _draw_warning(sh: Dictionary) -> void:
	var pos := to_screen(night.ship_pos(sh))
	var pulse := 0.0 if calm else 0.5 + 0.5 * sin(_t * 9.0)
	var r := 16.0 + pulse * 4.0
	Draw.ring(self, pos, r, Draw.alpha(Pal.RUST, 0.85), 3.0)
	# a "!" in a triangle: the warning is a shape, not only a colour
	var c := pos + Vector2(0, -r - 12.0)
	Draw.regular_polygon(self, c, 10.0, 3, Pal.RUST, -PI / 2.0)
	Draw.rounded_rect(self, Rect2(c.x - 1.3, c.y - 4.0, 2.6, 5.5), Pal.PAPER, 1.0)
	draw_circle(c + Vector2(0, 4.0), 1.4, Pal.PAPER)
	# and a line to the reef it is heading for
	var rg := night.reef_gap(sh)
	if int(rg["reef"]) >= 0:
		var rc := to_screen(night.reefs[int(rg["reef"])]["c"])
		Draw.dashed_line(self, pos, rc, Draw.alpha(Pal.RUST, 0.7), 2.0, 5.0, 4.0)


func _draw_lighthouse() -> void:
	var lamp := to_screen(night.lamp())
	var s := scale_factor()
	LighthouseArt.tower(self, lamp, s, _t, night.boosting, calm)
