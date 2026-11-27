class_name LighthouseArt
extends RefCounted
## The lighthouse on its rock, seen from above and a little behind: the
## rock, the white tower with its rust bands, and the lamp room glowing.


## The tower drawn so its lamp sits at `lamp`. `s`: screen points per sea metre.
static func tower(ci: CanvasItem, lamp: Vector2, s: float, t: float, boosting: bool, calm: bool) -> void:
	var base := lamp + Vector2(0, 9.0 * s)
	# the rock, with foam round it
	var foam := 0.0 if calm else sin(t * 1.8) * 0.06
	Draw.ellipse(ci, base + Vector2(0, 1.5 * s), Vector2(11.0 * s * (1.0 + foam), 4.2 * s), Draw.alpha(Pal.FOAM, 0.35), 24)
	Draw.ellipse(ci, base, Vector2(9.5 * s, 3.6 * s), Pal.ROCK, 24)
	Draw.ellipse(ci, base + Vector2(-2.0 * s, -0.8 * s), Vector2(5.0 * s, 1.6 * s), Pal.ROCK.lightened(0.15), 18)
	# the tower: a tapering column with two rust bands
	var bw := 3.0 * s
	var tw := 2.1 * s
	var body := PackedVector2Array([base + Vector2(-bw, 0), base + Vector2(bw, 0), lamp + Vector2(tw, 2.0 * s), lamp + Vector2(-tw, 2.0 * s)])
	ci.draw_colored_polygon(body, Pal.PAPER)
	for k in 2:
		var f0 := 0.3 + 0.32 * float(k)
		var f1 := f0 + 0.13
		var y0 := lerpf(base.y, lamp.y + 2.0 * s, f0)
		var y1 := lerpf(base.y, lamp.y + 2.0 * s, f1)
		var w0 := lerpf(bw, tw, f0)
		var w1 := lerpf(bw, tw, f1)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(lamp.x - w0, y0), Vector2(lamp.x + w0, y0), Vector2(lamp.x + w1, y1), Vector2(lamp.x - w1, y1)]), Pal.RUST)
	# gallery and lamp room
	Draw.rounded_rect(ci, Rect2(lamp.x - tw * 1.35, lamp.y + 1.4 * s, tw * 2.7, 1.0 * s), Pal.INK, 1.0)
	var glow := 0.75 if boosting else 0.5
	Draw.glow(ci, lamp, 9.0 * s, Draw.alpha(Pal.LANTERN, glow * 0.6), 14)
	Draw.rounded_rect(ci, Rect2(lamp.x - tw * 0.9, lamp.y - 1.6 * s, tw * 1.8, 3.0 * s), Pal.LANTERN_PALE if boosting else Pal.LANTERN, 2.0)
	# the cap
	ci.draw_colored_polygon(PackedVector2Array([lamp + Vector2(-tw * 1.1, -1.6 * s), lamp + Vector2(tw * 1.1, -1.6 * s), lamp + Vector2(0, -3.6 * s)]), Pal.INK)
