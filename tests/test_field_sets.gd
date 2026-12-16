extends SceneTree

const Rules := preload("res://scripts/field_rules.gd")
const Store := preload("res://scripts/world_memory.gd")
var failed := 0
var base := "user://field_test_%s_%s" % [OS.get_process_id(),Time.get_ticks_usec()]
var game
var p
var field
var h
var r


func _init():
	call_deferred("run")


func expect(ok: bool, label: String):
	if not ok:
		failed += 1
	print("PASS " if ok else "FAIL ",label)


func start():
	game = load("res://scenes/Main.tscn").instantiate()
	game.memory_directory = base
	game.packs = preload("res://scripts/material_packs.gd").new(base+"/palettes",base+"/palette.cfg")
	game.get_node("NotebookUI").notes_path = base+"/notes.txt"
	game.get_node("NotebookUI").den_settings.config_path = base+"/seat.cfg"
	root.add_child(game)
	p = game.player
	field = game.field_memory
	h = field.history
	r = field.rules
	game.room_audio.ensure_started()
	await wait_frames()


func wait_frames():
	for i in 4:await physics_frame


func key(code):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	var release := event.duplicate()
	release.pressed = false
	root.push_input(release)


func run():
	await start()
	var rule = Rules.BUILTIN.duplicate(true)
	var digest = Rules.fingerprint(rule)
	rule.packs.reverse()
	rule.links.reverse()
	expect(digest == Rules.fingerprint(rule), "input order has no influence")
	expect(Rules.fingerprint(JSON.parse_string(JSON.stringify(rule, "", false, true))) == digest, "integer and JSON float round trip")
	var signs = []
	var hard = false
	var fluid = false
	var reference = []
	for i in 120:
		var pos = Vector2(i*4,-i*11)
		var v = r.sample(pos)
		reference.append(v)
		if v.hard != "":
			hard = true
			if v.weights[v.hard] != 1.0:failed += 1
		elif v.raw.drain > 0.05 and v.raw.chalk > 0.05 and v.raw.undertone > 0.05:
			fluid = true
			var unlinked = r.current.links
			r.current.links = []
			var neutral = r.sample(pos)
			r.current.links = unlinked
			signs.append(v.weights != neutral.weights)
	expect(hard and fluid and signs.has(true),"hard exclusion, overlapping flows and signed influences")
	r.current = Rules.canonical(rule)
	var stable = true
	for i in 120:
		stable = stable and r.sample(Vector2(i*4,-i*11)) == reference[i]
	expect(stable, "120 sites reproduce under reordered definitions")
	var bad = rule.duplicate(true)
	bad.links[0].a = "missing"
	expect(Rules.problem(bad) != "", "unknown partner rejected")
	bad = rule.duplicate(true)
	bad.links[0].gain[1] = -1.1
	expect(Rules.problem(bad) != "", "invalid axis rejected")
	bad = rule.duplicate(true)
	bad.generation = "wrong"
	expect(Rules.problem(bad) != "", "incompatible generation rejected")
	var spec = rule.duplicate(true)
	spec.id = "other"
	spec.packs[0].axes.light = 0.13
	var file := FileAccess.open(base+"/test.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(spec))
	file.close()
	expect(r.install(base+"/test.json") == "" and r.selected == "other" and r.current.id != "other", "new set loads without changing existing seed")
	expect(r.install(base+"/test.json") != "", "duplicate refused")
	game.apply_seed(1001)
	await wait_frames()
	expect(r.current.id == "other","new seed uses selection")
	DirAccess.remove_absolute(base+"/field_sets/set_other.json")
	r.rescan()
	expect(r.current.id == "other" and not r.warnings.is_empty(), "missing dependency warns and preserves active world")
	game.apply_seed(23117)
	await wait_frames()
	expect(Rules.fingerprint(r.current)==digest, "original seed restores prior set")
	p.restore_view(Vector3(-18.32,0,-24.05),0,-0.06)
	await wait_frames()
	var hit = field.contact._hit()
	expect(not hit.is_empty(), "character faces a real Field partition")
	r.quiet = true
	key(KEY_C)
	key(KEY_E)
	key(KEY_G)
	await wait_frames()
	expect(h.data.marks.is_empty() and h.data.events.is_empty() and h.data.pending.is_empty(), "quiet exploration makes no new contact")
	r.quiet = false
	key(KEY_E)
	await wait_frames()
	expect(h.data.events.size()==1 and h.data.pending.size()==1 and h.data.observations.size()==1, "wall tap and scheduled echo")
	if h.data.pending.is_empty():
		quit(1)
		return
	h.data.pending.values()[0].due = 0
	await wait_frames()
	expect(h.data.events.back().kind=="echo" and h.data.observations.size()==2 and field.contact.voice.playing,"delayed spatial sound plays and is witnessed")
	await create_timer(0.36).timeout
	key(KEY_C)
	await wait_frames()
	expect(h.data.marks.size()==1 and h.data.events.back().kind=="chalk","chalk persists at aimed wall")
	r.hold_seconds=1.0
	p.restore_view(p.position,PI,0)
	await create_timer(1.6).timeout
	expect(h.data.pending.is_empty(),"stillness away from a mark does nothing")
	p.restore_view(p.position,0,-0.06)
	await create_timer(1.58).timeout
	expect(h.data.pending.size()==1 and h.data.events.back().kind=="still","watchful stillness arms a single change")
	var seen=h.data.observations.size()
	await create_timer(0.3).timeout
	p.restore_view(p.position,PI,0)
	if h.data.pending.size():
		h.data.pending.values()[0].due = 0
	await wait_frames()
	expect(h.data.events.back().kind=="bloom" and h.data.observations.size()==seen,"looking away hides the physical consequence")
	var tag_count=0
	for mesh in get_nodes_in_group("pack_placeholders"):
		if mesh.get_meta("asset_tag") == "drifter_chalk":tag_count+=1
	expect(tag_count==2,"both chalk lines are tagged")
	game._switch_pack("pass_a")
	game._switch_pack("clay")
	h.save()
	game.queue_free()
	await create_timer(0.32).timeout
	await start()
	expect(h.data.events.size()==5 and h.data.marks.size()==1 and h.data.pending.is_empty(),"marks and once-only effects survive restart")
	print("restored ",Rules.fingerprint(r.current)," warnings ",r.warnings)
	expect(Rules.fingerprint(r.current)==digest and r.warnings.is_empty(),"canonical identity reload")
	game.apply_seed(1001)
	await wait_frames()
	expect(r.current.id == "other" and not r.warnings.is_empty(),"saved copy recovers missing pack on a later visit")
	game.apply_seed(23117)
	await wait_frames()
	p.restore_view(Vector3(1.5,0,-1.3),0,0)
	game.notebook_ui.open_notebook()
	game.notebook_ui.pages.reveal()
	game.notebook_ui.pages._keep()
	game.notebook_ui.pages.travel.pressed.emit()
	await wait_frames()
	expect(p.position.distance_to(Vector3(-18.32,0,-24.05))<0.01 and not game.notebook_ui.is_notebook_open(),"kept chalk record returns to viewpoint")
	game.queue_free()
	await create_timer(0.4).timeout
	for name in ["/test.json","/field_sets","/palettes","/palette.cfg","/history0.json","/history1.json",""]:
		DirAccess.remove_absolute(base+name)
	print("TEST_FIELD_SETS ", "PASS" if failed==0 else "FAIL")
	quit(0 if failed==0 else 1)
