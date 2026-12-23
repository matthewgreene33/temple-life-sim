extends SceneTree
## Watch a whole Season in watch mode (no player control) and log everything.
## Each sim minute is stepped exactly as _process does at any speed (1-minute chunks),
## so this is the same Season the 32x watch view would show.
##   headless:  godot --headless --path . -s res://tools/watch_season.gd -- --seed=N --out=DIR
##   with shots: xvfb-run godot --path . --resolution 1600x1000 -s res://tools/watch_season.gd -- --seed=N --out=DIR --shots

const MainScene := preload("res://scenes/main.tscn")
const PlayMode := preload("res://scripts/watch/play_mode.gd")
const Director := preload("res://scripts/watch/director.gd")

var out := "user://watch"
var seed := 4242
var shots := false
var max_days := 20
var strict_audit := false
var log_f: FileAccess
var custody_f: FileAccess
var last_n := 0
var shot_count := 0
var last_shot_t := -999.0
var re := RegEx.new()


func _initialize() -> void:
	_run.call_deferred()


func plain(s: String) -> String:
	return re.sub(s, "", true)


func _run() -> void:
	re.compile("\\[[^\\]]*\\]")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed = int(a.substr(7))
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--shots":
			shots = true
		elif a == "--strict-audit":
			strict_audit = true
		elif a.begins_with("--max-days="):
			max_days = int(a.substr(11))
	DirAccess.make_dir_recursive_absolute(out + "/shots")
	PlayMode.start_watch = true
	var sim = MainScene.instantiate()
	sim.season_seed = seed
	sim.set("_next_seed", 0)
	root.add_child(sim)
	sim.speed_index = 0
	if sim.mode != null and not sim.mode.watch:
		sim.mode.set_watch(true)
	sim.set_all_seeing(true)
	log_f = FileAccess.open(out + "/feed.jsonl", FileAccess.WRITE)
	# A separate trace of committed transfers, independent of narrative feed text.
	custody_f = FileAccess.open(out + "/custody.jsonl", FileAccess.WRITE)
	sim.item_world.moved.connect(func(it,source,destination,actor,reason):
		custody_f.store_line(JSON.stringify({"minute":sim.total_minutes,"item_id":it.id,
			"owner":it.owner_id,"from":source,"to":destination,"actor":actor,"reason":reason})))
	_dump_start(sim)
	var movement: FileAccess
	if "--movement" in OS.get_cmdline_user_args():
		movement = FileAccess.open(out + "/movement.tsv",FileAccess.WRITE)
		if movement:
			movement.store_line("minute\tid\tposition\tsteps_left\tactivity\tgoal\thunger\tenergy\tdown")
	var last_day: int = sim.day()
	_snapshot(sim, "start")
	if shots:
		await _overview(sim, "day1_start")
	while not sim.season.ended and sim.day() <= max_days:
		sim._sim_step(1.0)
		if strict_audit:
			var errors: Array = _audit(sim).errors
			if not errors.is_empty():
				_drain(sim)
				_snapshot(sim,"integrity_failure")
				log_f.close()
				custody_f.close()
				printerr("INTEGRITY FAILURE minute=%d: %s" % [sim.total_minutes,str(errors)])
				quit(1)
				return
		if movement:
			for d in sim.cast:
				movement.store_line("%d\t%d\t%s\t%d\t%s\t%s\t%s\t%s\t%s" % [sim.total_minutes,d.id,d.pos,d.path.size(),d.activity,d.goal_key,d.hunger,d.energy,d.is_down()])
		var big: Dictionary = _drain(sim)
		if sim.day() != last_day:
			_snapshot(sim, "day%d" % sim.day())
			last_day = sim.day()
			if shots:
				await _overview(sim, "day%d_dawn" % sim.day())
		if shots and not big.is_empty() and sim.total_minutes - last_shot_t >= 45.0 and shot_count < 60:
			await _shot_at(sim, big)
	_drain(sim)
	_snapshot(sim, "end")
	_dump_end(sim)
	if shots:
		for _f in 40:
			await process_frame
		var img := root.get_texture().get_image()
		img.save_png(out + "/shots/zz_chronicle_scroll.png")
	if movement:
		movement.close()
	log_f.close()
	custody_f.close()
	print("DONE day=%d ended=%s" % [sim.day(), str(sim.season.ended)])
	quit()


## Writes every new feed entry; returns the most interesting one this minute (interest >= 0.8).
func _drain(sim) -> Dictionary:
	var best := {}
	for e in sim.feed:
		if int(e["n"]) <= last_n:
			continue
		last_n = int(e["n"])
		var sc: Array = Director.score(e["text"])
		var w: Vector2i = e.get("where", Vector2i(-1, -1))
		var row := {"n": e["n"], "t": e["t"], "day": sim.day(), "time": sim.fmt_time(sim.minute_of_day()),
			"public": e["public"], "text": plain(e["text"]), "ids": e.get("ids", []),
			"where": [w.x, w.y], "interest": sc[0], "tag": sc[1]}
		log_f.store_line(JSON.stringify(row))
		if float(sc[0]) >= 0.8 and w.x >= 0 and (best.is_empty() or float(sc[0]) > float(best["interest"])):
			best = row
	return best


func _who(sim, d) -> Dictionary:
	var rels := []
	for k in d.rel:
		var r: Dictionary = d.rel[k]
		rels.append({"id": k, "aff": snappedf(float(r.get("affection", 0.0)), 0.01), "resp": snappedf(float(r.get("respect", 0.0)), 0.01), "grudge": snappedf(float(r.get("grudge", 0.0)), 0.01)})
	return {"id": d.id, "name": d.short_name(), "full": d.full_title(), "role": d.role, "rank": d.rank,
		"down": d.is_down(), "gone": d.gone, "mood": snappedf(d.mood, 0.01), "face": snappedf(d.face, 0.01),
		"fame": snappedf(d.fame, 0.01), "coins": d.coins, "realm": d.realm, "layer": d.layer,
		"wounds": d.wounds.duplicate(), "player": sim.mode != null and sim.mode.is_player(d),
		"hook": d.mind.hook if d.get("mind") != null else "", "rel": rels,
		"scheme": str(d.scheme), "items": d.items.map(func(i): return "%s@%s" % [i["name"], i.get("location", "?")])}


func _snapshot(sim, label: String) -> void:
	var people := []
	for d in sim.cast:
		people.append(_who(sim, d))
	var s = sim.season
	var row := {"snapshot": label, "day": sim.day(), "t": sim.total_minutes, "favour": s.favour,
		"seal": s.seal_strength(), "state": s.state, "people": people}
	row["audit"] = _audit(sim)
	var f := FileAccess.open("%s/snap_%s.json" % [out, label], FileAccess.WRITE)
	f.store_string(JSON.stringify(row, " "))
	f.close()


func _dump_start(sim) -> void:
	var f := FileAccess.open(out + "/start.txt", FileAccess.WRITE)
	f.store_line("seed %d" % seed)
	f.store_line("temple: %s" % str(sim.temple.get("name", "")))
	if sim.temple.has("god"):
		f.store_line("god: %s" % JSON.stringify(sim.temple["god"]))
	f.store_line("season length days: %s" % str(sim.season.length_days))
	f.store_line("layout plan: %s" % str(sim.map.layout.get("plan", "?")))
	for d in sim.cast:
		f.store_line("\n== %s (%s) id %d%s" % [d.full_title(), d.role, d.id, "  [PLAYER, autopilot]" if sim.mode.is_player(d) else ""])
		f.store_line(plain(sim.describe_all_seeing(d) if sim.has_method("describe_all_seeing") else d.mind.describe(true)))
	f.close()


func _dump_end(sim) -> void:
	var f := FileAccess.open(out + "/end.txt", FileAccess.WRITE)
	f.store_line(JSON.stringify(sim.season.ending, " "))
	f.store_line(JSON.stringify(sim.season.chronicle_data(), " "))
	f.store_line("\n==== season.moments (all)")
	for m in sim.season.moments:
		f.store_line(JSON.stringify(m))
	f.store_line("\n==== chronicle.moments (all)")
	for m in sim.chronicle.moments:
		f.store_line(JSON.stringify(m))
	f.store_line("\n==== chronicle.last_data")
	f.store_line(JSON.stringify(sim.chronicle.last_data, " "))
	f.store_line("\n==== chronicle_text")
	f.store_line(plain(sim.season.chronicle_text()))
	for d in sim.cast:
		f.store_line("\n== %s" % d.full_title())
		f.store_line(plain(sim.describe_all_seeing(d) if sim.has_method("describe_all_seeing") else d.mind.describe(true)))
		f.store_line("memories:")
		for m in d.memories:
			f.store_line("  " + plain(str(m)))
	f.close()


func _frame_on(sim, pos: Vector2, zoom: float) -> void:
	sim.follow = false
	sim.mode.set("detached", true)
	sim.mode.director.user_hold = 999.0
	for _f in 6:
		sim.camera.zoom = Vector2(zoom, zoom * sim.map.OBLIQUE_Y)
		sim.camera.position = pos
		await process_frame


func _shot_at(sim, row: Dictionary) -> void:
	last_shot_t = sim.total_minutes
	shot_count += 1
	var t := Vector2i(int(row["where"][0]), int(row["where"][1]))
	await _frame_on(sim, sim.map.tile_center(t), 1.6)
	var img := root.get_texture().get_image()
	var nm := "d%d_%s_%03d" % [sim.day(), str(row["time"]).replace(":", ""), shot_count]
	img.save_png("%s/shots/%s.png" % [out, nm])
	var f := FileAccess.open("%s/shots/%s.txt" % [out, nm], FileAccess.WRITE)
	f.store_string(str(row["text"]))
	f.close()


func _overview(sim, label: String) -> void:
	var map = sim.map
	var T: float = map.TILE
	var vp := root.get_visible_rect().size
	var tw: float = map.temple_w * T
	var th: float = map.temple_h * T
	var z := minf(vp.x / (tw + 480.0), vp.y / ((th + 640.0) * map.OBLIQUE_Y))
	await _frame_on(sim, Vector2(tw * 0.5, th * 0.5 - 40.0), z)
	root.get_texture().get_image().save_png("%s/shots/%s.png" % [out, label])


# Check actual storage, excluding non-owning references (e.g. theft records).
func _count_item(item, seen: Dictionary, errors: Array) -> void:
	if item == null or not item.has("uid"):
		return
	if seen.has(item.uid):
		errors.append("duplicate gear %s" % item.uid)
	seen[item.uid] = true
	for pocket in item.get("pockets",[]):
		_count_item(pocket,seen,errors)
	_count_item(item.get("sword"),seen,errors)


func _tracked_item(it,where: String,rows: Array) -> void:
	if it==null:
		return
	if it.get("kind") in ["knife","snack","bucket"]:
		rows.append({"uid":it.uid,"kind":it.kind,"where":where,"water":it.get("garden_water",0),"expires":it.get("expires",0)})
	for pocket in it.get("pockets",[]):
		_tracked_item(pocket,where+"/robe sleeve",rows)
	_tracked_item(it.get("sword"),where+"/scabbard",rows)


func _tracked_items(sim) -> Array:
	var rows := []
	var gear = sim.gear
	for slot in ["hands","offhands","robes"]:
		var holders: Dictionary = gear.get(slot)
		for id in holders:
			_tracked_item(holders[id],"%s:%d" % [slot,id],rows)
	for id in sim.wardrobe.stored:
		for it in sim.wardrobe.stored[id]:
			_tracked_item(it,"chest:%s" % str(id),rows)
	for tile in gear.ground:
		for it in gear.ground[tile]:
			_tracked_item(it,"ground:%s" % str(tile),rows)
	for tile in gear.containers:
		for it in gear.containers[tile].items:
			_tracked_item(it,"container:%s" % str(tile),rows)
	return rows


func _audit(sim) -> Dictionary:
	var seen := {}
	var errors := []
	var g = sim.gear
	for list in g.ground.values() + sim.wardrobe.stored.values():
		for item in list:
			_count_item(item,seen,errors)
	for box in g.containers.values():
		for item in box.items:
			_count_item(item,seen,errors)
	for item in g.hands.values() + g.offhands.values() + g.robes.values():
		_count_item(item,seen,errors)
	for sc in g.scabbards.values():
		_count_item(sc.item,seen,errors)
		if sc.item.get("sword") == null:
			_count_item(sc.sword,seen,errors)
	for d in sim.cast:
		if sim.wardrobe.used(d)>sim.wardrobe.CAPACITY:
			errors.append("overfull chest %d" % d.id)
		if d.carrying != null and not sim.item_world.contains(d.carrying.item_id,sim.item_world.pouch_of(d.id)):
			errors.append("pouch disagreement %d" % d.id)
		for it in sim.items:
			var id: String = it.get("item_id","")
			if sim.item_world.contains(id,sim.item_world.pouch_of(d.id)) and d.carrying != it:
				errors.append("unrepresented pouch item %s on %d" % [id,d.id])
	for it in sim.items:
		if sim.item_world.get_item(it.get("item_id","")) == null:
			errors.append("unregistered legacy item %s (%s)" % [it.get("id","?"),it.get("name","?")])
	var animals := []
	var owners := {}
	for a in sim.animals.all:
		animals.append({"name":a.pet_name,"kind":a.kind,"owner":a.owner_id,"temple":a.temple,"tile":[a.tile.x,a.tile.y],"lessons":a.lessons,"mourning":a.mourning_until>0.0,"playmate":a.playmate_id})
		if a.owner_id>=0:
			if owners.has(a.owner_id):
				errors.append("duplicate pet owner %d" % a.owner_id)
			owners[a.owner_id]=a
	for d in sim.cast:
		if d.mind!=null and not d.dead and (d.mind.pet!="") != owners.has(d.id):
			errors.append("pet ownership disagreement %d" % d.id)
	errors.append_array(sim.item_world.integrity_errors())
	var held := {}
	for container in sim.item_world.containers.values():
		for iid in container.items:
			if sim.item_world.contains(iid,container.id):
				held[iid]=true
	var c = sim.conversations
	var night_blades := []
	for h in sim.season.hearts.hearts:
		if h.type=="night_blade":
			night_blades.append({"who":h.who,"target":h.data.target,"knife_uid":h.data.get("knife_uid",-1),"tries":h.data.tries,"goals":h.goals})
	return {"tracked_items":_tracked_items(sim),"night_blades":night_blades,"visitor_stats":sim.visitors.stats.duplicate(),
		"escort_state":sim.elders.escorts.journey.get("state","") if sim.elders.escorts!=null else "",
		"animals":animals,"keepsakes_in_containers":held.size(),"unique_gear":seen.size(),"errors":errors,"washed":sim.wardrobe.washed,
		"memories":c.history.serial,"callbacks":c.history.conversations,"recent":c.history.entries,
		"plans":c.threads.plans,"promises":c.obligations.jobs,"restitution":c.restitution.cases}
