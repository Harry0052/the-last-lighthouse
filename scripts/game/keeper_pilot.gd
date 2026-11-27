class_name KeeperPilot
extends RefCounted
## The reference keeper: every few frames it picks the ship in most danger -
## the one whose course (with the drift it would pick up in the dark) runs
## closest to a reef soonest - turns the beam onto it, and holds BEAM when
## that ship is in fog or beyond the plain beam's reach. Used by the tests,
## the balance report and the screenshot bot; it only aims and boosts, as a
## player does.

const LOOK_AHEAD := 30.0


## Steers for one step. `skill` 0..1: below 1 it reacts more slowly (a less attentive keeper).
static func act(n: Night, skill: float = 1.0) -> void:
	var every := maxi(1, int(round(lerpf(40.0, 8.0, skill))))
	if n.steps % every != 0:
		return
	var target := pick(n)
	if target.is_empty():
		n.set_boost(false)
		return
	var p := n.ship_pos(target)
	var v := p - n.lamp()
	n.set_aim(rad_to_deg(atan2(v.x, -v.y)))
	var far := v.length() > float(n.db["tuning"]["beam"]["range"]) - 2.0
	n.set_boost((n.in_fog(p) or far) and n.fuel > 0.5)


## The sailing ship most in need of the light ({} when none).
static func pick(n: Night) -> Dictionary:
	var best: Dictionary = {}
	var best_score := INF
	for sh in n.sailing():
		if bool(sh["auto"]):
			continue
		var score := danger(n, sh)
		if score < best_score:
			best_score = score
			best = sh
	return best


## Lower is more urgent: the smallest gap to a reef along the next stretch of
## its route if it were left dark from now on; ships already near home matter less.
static func danger(n: Night, sh: Dictionary) -> float:
	var ts: Dictionary = n.db["tuning"]["ship"]
	var v_dark := float(sh["speed"]) * float(ts["dark_speed"])
	var worst := INF
	var k := 0.0
	while k <= LOOK_AHEAD:
		var s := float(sh["s"]) + k
		if s > float(sh["length"]):
			break
		var secs := k / maxf(0.1, v_dark)
		var d := clampf(float(sh["d"]) + n.wind * float(ts["drift"]) * secs, -float(ts["max_drift"]), float(ts["max_drift"]))
		var p := n.route_point(sh, s) + Vector2(d, 0.0)
		for r in n.reefs:
			var gap := p.distance_to(r["c"]) - float(r["r"]) - n.ship_radius(sh)
			worst = minf(worst, gap + k * 0.15)
		k += 3.0
	# with no reef ahead, still bring a drifting ship back towards its course
	return minf(worst, 40.0 - absf(float(sh["d"])))
