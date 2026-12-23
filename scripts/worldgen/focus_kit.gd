## Parts any Focus can be assembled from. Each is generated from numbers rather than picked from a
## list, so there is no last one. They only promise their sockets (a plinth's top is where it is
## asked to be, a backdrop stays on the wall), so any part goes with any centrepiece.

const PLINTHS := {0: "square", 6: "six-sided", 8: "eight-sided", 24: "round"}
const BACKDROPS := ["", "a screen of %d rays", "%d nested arches", "a %d-petalled rosette", "%d hanging banners", "a lattice screen of %d bars"]
## Kinds that bring their own backing (a halo, a frame, a niche, a crown of leaves).
const BACKED := ["buddha", "bell", "body", "tree", "mirror"]


static func make(kind: String, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 4242
	var sides: int = [0, 6, 8, 24][rng.randi_range(0, 3)]
	var kit := {"sides": sides, "tiers": rng.randi_range(1, 4), "taper": rng.randf_range(0.0, 0.22),
		"finial": rng.randi_range(0, 3), "backdrop": 0, "count": rng.randi_range(3, 15),
		"spread": rng.randf_range(0.82, 1.08), "lift": rng.randf_range(-0.12, 0.18)}
	if not kind in BACKED:
		kit["backdrop"] = rng.randi_range(0, BACKDROPS.size() - 1)
	if kit["backdrop"] == 2:
		kit["count"] = rng.randi_range(2, 5)
	elif kit["backdrop"] == 4:
		kit["count"] = rng.randi_range(2, 7)
	return kit


static func words(kind: String, kit: Dictionary) -> Array:
	var out: Array = []
	if not kind in ["tree", "star", "spring"]:
		var tiers: int = kit["tiers"]
		out.append("a %s plinth of %s" % [PLINTHS[kit["sides"]], "one step" if tiers == 1 else "%d steps" % tiers])
	if int(kit["backdrop"]) > 0:
		out.append(BACKDROPS[kit["backdrop"]] % int(kit["count"]))
	return out
