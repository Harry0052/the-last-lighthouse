class_name ShipArt
extends RefCounted
## The vessels, drawn as small top-down-ish silhouettes heading along their
## course: a hull, then a sail (sailing kinds) or a cabin and funnel, and a
## lantern. In the dark they are flat blue-grey shapes; in the beam they take
## their colours. Plus the marks over a ship: home (a tick in a circle) and
## wrecked (a broken ring with a cross).

const HULL := {
	"fishing": Color("C8553D"), "postboat": Color("2F6690"), "schooner": Color("4A4E58"), "ferry": Color("E7E2D3"),
	"yacht": Color("F4F0E7"), "cutter": Color("2E4A3F"), "barge": Color("5A4636"), "trawler": Color("3D6B7D"),
}
const ACCENT := {
	"fishing": Color("F4E3B5"), "postboat": Color("D9694A"), "schooner": Color("9AA1AC"), "ferry": Color("D9694A"),
	"yacht": Color("2F6690"), "cutter": Color("E0C27A"), "barge": Color("2B2B2B"), "trawler": Color("F4F0E7"),
}


## A ship at `pos`, `s` points long, pointing along `head` (unit vector).
## opts: "alpha", "bright" (0..1: 1 = in the beam), "lit", "tilt" (radians, a wreck heeling over), "t", "calm".
static func ship(ci: CanvasItem, pos: Vector2, s: float, kind: String, head: Vector2, opts: Dictionary = {}) -> void:
	var a := float(opts.get("alpha", 1.0))
	var lit := bool(opts.get("lit", false))
	var bright := float(opts.get("bright", 1.0))
	var t := float(opts.get("t", 0.0))
	var dark := Pal.MIST_DEEP.darkened(0.25)
	var hull_c: Color = (HULL.get(kind, Pal.MIST) as Color) if lit else dark.lerp(Pal.MIST, bright * 0.6)
	var acc_c: Color = (ACCENT.get(kind, Pal.PAPER) as Color) if lit else dark.lerp(Pal.MIST, bright * 0.8)
	var rock := 0.0 if bool(opts.get("calm", false)) else sin(t * 2.3 + pos.x * 0.05) * 0.06
	var ang := head.angle() + PI * 0.5 + rock + float(opts.get("tilt", 0.0))
	ci.draw_set_transform(pos, ang, Vector2.ONE)
	# wake
	if lit:
		for k in 3:
			var y := s * (0.55 + 0.3 * float(k))
			ci.draw_line(Vector2(-s * 0.18 - float(k) * s * 0.1, y), Vector2(-s * 0.32 - float(k) * s * 0.16, y + s * 0.25), Draw.alpha(Pal.FOAM, 0.35 * a / float(k + 1)), 1.2, true)
			ci.draw_line(Vector2(s * 0.18 + float(k) * s * 0.1, y), Vector2(s * 0.32 + float(k) * s * 0.16, y + s * 0.25), Draw.alpha(Pal.FOAM, 0.35 * a / float(k + 1)), 1.2, true)
	# hull: a pointed bow at the top (the direction of travel is "up" in this frame)
	var w := s * (0.34 if kind != "ferry" and kind != "barge" else 0.42)
	var hull := PackedVector2Array([Vector2(0, -s * 0.75), Vector2(w, -s * 0.25), Vector2(w * 0.9, s * 0.6), Vector2(-w * 0.9, s * 0.6), Vector2(-w, -s * 0.25)])
	ci.draw_colored_polygon(hull, Draw.alpha(hull_c, a))
	ci.draw_polyline(hull + PackedVector2Array([hull[0]]), Draw.alpha(hull_c.darkened(0.35), a), 1.0, true)
	match kind:
		"fishing", "schooner", "yacht", "cutter":
			# sails: one or two triangles, seen from above-ish, with the boom
			var masts := 2 if kind == "schooner" else 1
			for m in masts:
				var my := -s * 0.15 + float(m) * s * 0.4
				var sail := PackedVector2Array([Vector2(0, my - s * 0.35), Vector2(s * 0.42, my + s * 0.2), Vector2(0, my + s * 0.2)])
				ci.draw_colored_polygon(sail, Draw.alpha(acc_c if kind != "yacht" else Pal.PAPER if lit else acc_c, a))
				ci.draw_line(Vector2(0, my - s * 0.38), Vector2(0, my + s * 0.22), Draw.alpha(hull_c.darkened(0.4), a), 1.2, true)
		"ferry":
			Draw.rounded_rect(ci, Rect2(-w * 0.7, -s * 0.2, w * 1.4, s * 0.55), Draw.alpha(acc_c, a), 2.0)
			for k in 3:
				ci.draw_circle(Vector2(-w * 0.4 + float(k) * w * 0.4, s * 0.05), s * 0.05, Draw.alpha(Pal.LANTERN if lit else dark, a))
		"barge":
			for k in 3:
				Draw.rounded_rect(ci, Rect2(-w * 0.65, -s * 0.15 + float(k) * s * 0.22, w * 1.3, s * 0.16), Draw.alpha(acc_c, a), 1.5)
		_:
			# a cabin and a funnel
			Draw.rounded_rect(ci, Rect2(-w * 0.55, -s * 0.05, w * 1.1, s * 0.4), Draw.alpha(acc_c, a), 2.0)
			ci.draw_circle(Vector2(0, s * 0.42), s * 0.1, Draw.alpha(hull_c.darkened(0.3), a))
	# the lantern at the bow: dim until found
	var lamp := Vector2(0, -s * 0.5)
	if lit:
		Draw.glow(ci, lamp, s * 0.5, Draw.alpha(Pal.LANTERN, 0.5 * a), 8)
	ci.draw_circle(lamp, maxf(1.2, s * 0.07), Draw.alpha(Pal.LANTERN if lit else dark.lightened(0.2), a))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A mark over a ship: "home" (a tick in a ring) or "wreck" (a cross in a broken ring).
static func mark(ci: CanvasItem, c: Vector2, r: float, kind: String, a: float = 1.0) -> void:
	if kind == "home":
		ci.draw_circle(c, r, Draw.alpha(Pal.SEA_GREEN, a))
		ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.45, 0), c + Vector2(-r * 0.1, r * 0.4), c + Vector2(r * 0.5, -r * 0.35)]), Draw.alpha(Pal.PAPER, a), maxf(1.5, r * 0.25), true)
	else:
		Draw.arc(ci, c, r, 0.3, TAU - 0.3, Draw.alpha(Pal.RUST, a), maxf(1.5, r * 0.25))
		ci.draw_line(c + Vector2(-r * 0.4, -r * 0.4), c + Vector2(r * 0.4, r * 0.4), Draw.alpha(Pal.RUST, a), maxf(1.5, r * 0.25), true)
		ci.draw_line(c + Vector2(r * 0.4, -r * 0.4), c + Vector2(-r * 0.4, r * 0.4), Draw.alpha(Pal.RUST, a), maxf(1.5, r * 0.25), true)
