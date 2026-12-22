extends "res://tests/lib/talk_case.gd"

func test_form_can_edit_tone_without_losing_subject_or_volume() -> void:
	_compose(["group:questions","check_in","tone:0","volume:1"])
	var fields: Array = c.Composer.form_fields(c)
	assert_eq(fields.size(),4)
	assert_eq(fields[1].selected,"compose:check_in")
	assert_eq(fields[2].selected,"compose:tone:0")
	assert_eq(fields[3].selected,"compose:volume:1")
	var panel = s.mode._conversation_panel
	assert_true(panel != null)
	var old_count: int = c.active.lines.size()
	var old_time: float = s.total_minutes
	panel._edit_field(2,"compose:tone:1")
	assert_eq(c.active.compose.action,"check_in")
	assert_eq(c.active.compose.tone,1)
	assert_eq(c.active.compose.volume,1)
	assert_eq(c.active.compose.stage,"preview")
	assert_eq(c.active.lines.size(),old_count)
	assert_eq(s.total_minutes,old_time)
	var preview: String = c.Composer.preview(c)
	_compose(["say"])
	assert_true(preview.contains(c.active.lines[old_count].text))
	assert_eq(c.active.lines.size(),old_count+2)


func test_sick_disciple_care_requires_actual_physician_handoff() -> void:
	var doc = s.by_id[s.outdoors.physician_id]
	assert_true(doc != n and doc != p)
	n.wounds["cut"] = 0.5
	_compose(["group:questions","check_in","tone:0","volume:1","say"])
	_compose(["support:promise","tone:1","volume:1","cancel"])
	assert_true(s.outdoors.social_care.is_empty())
	_compose(["support:promise","tone:1","volume:1","say"])
	assert_eq(s.outdoors.social_care[n.id].state,"promised")
	assert_false(s.outdoors.notified_care(n.id))
	var health: float = n.health()
	s.mode.act("conversation_leave")
	doc._abort()
	doc.tile = p.tile + Vector2i.DOWN
	doc.pos = s.map.tile_center(doc.tile)
	n.tile = p.tile + Vector2i.UP
	n.pos = s.map.tile_center(n.tile)
	c.cooldowns.clear()
	s.mode.act("talk_to",[doc.id])
	_compose(["support:notify:%d" % n.id,"tone:0","volume:1","say"])
	assert_eq(s.outdoors.social_care[n.id].state,"notified")
	assert_true(s.outdoors.notified_care(n.id))
	assert_eq(n.health(),health)
	doc.tile = n.tile + Vector2i.DOWN
	assert_eq(s.outdoors._next_patient(doc,true),n)
	s.outdoors._treated(doc,n)
	assert_eq(s.outdoors.social_care[n.id].state,"examined")
	assert_false(s.outdoors.notified_care(n.id))
	assert_true(s.outdoors.care_to_report(p,doc).is_empty())
