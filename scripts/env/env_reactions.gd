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
	if key in ["env_flee","env_wait_fire"]:
		var safe: Vector2i = env.safe_tile_near(d.tile)
		if safe.x < 0:
			return []
		return [{"walk": safe, "text": "Coughing, running out of the smoke" if key == "env_flee" else "Moving clear of the fire"},
			{"act": "recover", "mins": 8.0, "text": "Catching their breath in clean air" if key == "env_flee" else "Waiting safely while the fire is fought"}]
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
			stand = env.fire_stand(d,j)
			if stand.x < 0 or well.x < 0:
				env.release_job(job_id,d.id)
				return []
			var gear = d.sim.gear
			var plan: Array = []
			if not gear.holding(d,"bucket"):
				plan.append_array(gear.plan_fetch(d,"bucket"))
			plan.append({"call": func() -> Array:
				if not gear.holding(d,"bucket"):
					env.release_job(job_id,d.id)
					return []
				var spot := _spread(d,well,func(t): return not env.is_burning(t))
				if not env.reachable_clear(d.tile,spot) or spot.distance_to(well) > 2:
					env.release_job(job_id,d.id)
					return []
				return [{"walk":spot,"text":"Running to the well for water"},
					{"act":"fetch_water","mins":1.0,"text":"Hauling up a bucket of water","done":func():
						var h = gear.hand_of(d)
						if gear.holding(d,"bucket") and d.tile.distance_to(well) <= 2:
							h["fire_water"] = true}]})
			plan.append({"call": func() -> Array:
				var h = gear.hand_of(d)
				if h == null or h.kind != "bucket" or not h.get("fire_water",false) or not env.is_burning(j.tile):
					env.release_job(job_id,d.id)
					return []
				var spot := _spread(d,stand,func(t): return not env.is_burning(t))
				if not env.reachable_clear(d.tile,spot) or spot.distance_to(j.tile) > 4:
					env.release_job(job_id,d.id)
					return []
				return [{"walk":spot,"text":"Carrying water to the fire in the %s" % j.room},
					{"act":"douse","mins":1.0,"text":"Throwing water on the flames","done":func():
						var held = gear.hand_of(d)
						if held != null and held.kind == "bucket" and held.get("fire_water",false) and d.tile.distance_to(j.tile) <= 4 and d.map.in_view(d.tile,j.tile):
							held["fire_water"] = false
							work.call()
						else:
							env.release_job(job_id,d.id)}]})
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
