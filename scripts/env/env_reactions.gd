extends RefCounted
## Turns environment jobs (environment_sim.gd suggest_for) into disciple plans.
## A disciple's candidates() asks sim.env.suggest_for(self) and adds the result as a goal;
## make_plan() hands keys starting with "env" to plan_for() here.
##   env_flee        run out of the smoke / away from the flames
##   env:<job id>    fight_fire (bucket from the well), vent_room, sweep_chimney, repair

const TempleMap = preload("res://scripts/temple_map.gd")


static func plan_for(d, key: String) -> Array:
	var env = d.sim.get("env")
	if env == null:
		return []
	if key == "env_flee":
		var safe: Vector2i = env.safe_tile_near(d.tile)
		if safe.x < 0:
			return []
		return [{"walk": safe, "text": "Coughing, running out of the smoke"},
			{"act": "recover", "mins": 8.0, "text": "Catching their breath in clean air"}]
	var job_id := int(key.substr(4))
	var j: Dictionary = env.job_by_id(job_id)
	if j.is_empty():
		return []
	var stand: Vector2i = env.stand_tile_for(j["tile"])
	if stand.x < 0:
		return []
	env.claim_job(job_id, d.id)
	var work := func() -> void:
		env.work_job(job_id, d)
		env.release_job(job_id, d.id)
	match j["type"]:
		"fight_fire":
			var well := _well(d.map)
			var plan: Array = []
			# Pick each spot only when setting off for it, from the ones nobody has taken yet, so a
			# bucket line spreads round the well and the fire instead of stacking on one tile.
			if well.x >= 0:
				plan.append({"call": func() -> Array:
					return [{"walk": _spread(d, well, Callable()), "text": "Running to the well for a bucket"}]})
				plan.append({"act": "fetch_water", "mins": 1.0, "text": "Hauling up a bucket of water"})
			var not_burning := func(c: Vector2i) -> bool: return not env.is_burning(c)
			plan.append({"call": func() -> Array:
				return [{"walk": _spread(d, stand, not_burning), "text": "Carrying water to the fire in the %s" % j["room"]}]})
			plan.append({"act": "douse", "mins": 1.0, "text": "Throwing water on the flames", "done": work})
			return plan
		"vent_room":
			return [{"walk": stand, "text": "Going to open up the smoky %s" % j["room"]},
				{"act": "vent", "mins": 2.0, "text": "Throwing open doors and windows", "done": work}]
		"sweep_chimney":
			return [{"walk": stand, "text": "Fetching brushes for the chimney"},
				{"act": "sweep_chimney", "mins": 15.0, "text": "Sweeping soot from the chimney", "done": work}]
		"repair":
			return [{"walk": stand, "text": "Carrying tools to a broken wall"},
				{"act": "repair", "mins": 20.0, "text": "Mending a broken wall", "done": work}]
	return []


static func _spread(d, t: Vector2i, ok: Callable) -> Vector2i:
	return d.free_spot_near(t, 2, ok) if d.has_method("free_spot_near") else t


static func _well(map) -> Vector2i:
	if map.has_method("well_tile"):
		return map.well_tile()
	if map.walkable(map.WELL_SIDE):
		return map.WELL_SIDE
	return Vector2i(-1, -1)
