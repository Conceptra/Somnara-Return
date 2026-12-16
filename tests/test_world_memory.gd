extends SceneTree

# Uses a unique profile. Run with --headless --script res://tests/test_world_memory.gd
const VIEW := Vector3(-24, 0, -14.5)
const History := preload("res://scripts/world_memory.gd")
var base := "user://test_walk_%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()]
var game
var p
var ui
var pages
var mem
var history
var failed := 0


func _init() -> void:
	call_deferred("run")


func test(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
	print("PASS " if ok else "FAIL ", label)


func key(k: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = k
	event.pressed = true
	root.push_input(event)
	var up := event.duplicate()
	up.pressed = false
	root.push_input(up)


func tick(n := 3) -> void:
	for i in n:
		await physics_frame


func load_game() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	game.memory_directory = base
	game.packs = preload("res://scripts/material_packs.gd").new(base + "/packs", base + "/palette.cfg")
	ui = game.get_node("NotebookUI")
	ui.notes_path = base + "/prose.txt"
	ui.den_settings.config_path = base + "/seat.cfg"
	root.add_child(game)
	p = game.player
	pages = ui.pages
	mem = game.field_memory
	history = mem.history
	await tick()


func unload_game() -> void:
	game.queue_free()
	await create_timer(0.3).timeout


func lamp():
	return game.field_streamer.chunks["-2,1"].node.get_node("Lamp_1_Light")


func run() -> void:
	DirAccess.make_dir_recursive_absolute(base)
	var f := FileAccess.open(base + "/prose.txt", FileAccess.WRITE)
	f.store_string("I remember the chair.\r\nPrivate line stays here.\r\n")
	f.close()
	var original := FileAccess.get_sha256(base + "/prose.txt")
	await load_game()
	p.restore_view(Vector3(0, 0, -4), 0, 0)
	await tick()
	key(KEY_G)
	await tick()
	p.restore_view(Vector3(1.5, 0, -1.3), 0, 0)
	await tick()
	key(KEY_E)
	test(ui.is_notebook_open() and pages.cover.visible and not pages.ledger.visible, "writing before reveal")
	pages.reveal()
	test(pages.items.is_empty() and history.data.events.is_empty(), "quiet walk, protected first room")
	ui.close_notebook()
	test(FileAccess.get_sha256(ui.notes_path) == original, "private prose and original line endings unchanged")
	p.restore_view(VIEW, 0, 0.52)
	await tick()
	var normal: float = lamp().light_energy
	var screen := Node3D.new()
	game.add_child(screen)
	DenBuilder.add_collider(screen, "Screen", FieldRNG.make_bounds(-25, -16.2, -23, -16.0), 0, 3.3)
	await tick()
	test(mem._target().is_empty() and mem._witness({"cx": -2, "cz": 1, "lamp": 1}).is_empty(), "solid partition prevents contact and sight")
	screen.queue_free()
	await tick()
	var plan = game.field_streamer.chunks["-2,1"].plan
	history.data.preferences.delay = 0.5
	test(mem._target().get("index") == 1, "aim identifies existing light")
	key(KEY_G)
	await tick()
	test(history.data.pending.size() == 1, "one delayed response")
	p.restore_view(VIEW, PI, 0)
	await create_timer(0.65).timeout
	test(history.data.events.size() == 1 and history.data.observations.is_empty() and lamp().light_energy < normal, "unseen change persists outside notebook")
	p.restore_view(VIEW, 0, 0.52)
	await tick()
	test(history.data.observations.is_empty(), "looking back does not reveal missed event")
	key(KEY_G)
	await create_timer(0.65).timeout
	test(history.data.observations.size() == 1 and is_equal_approx(lamp().light_energy, normal), "witnessed restoration")
	key(KEY_G)
	await create_timer(0.65).timeout
	test(history.data.observations.size() == 2, "new witnessed dim")
	var low: float = lamp().light_energy
	test(is_equal_approx(low, normal * 0.20), "physical light output matches the selected level")
	game._switch_pack("pass_a")
	game._switch_pack("clay")
	test(is_equal_approx(lamp().light_energy, normal * 0.20), "pack switching preserves light without compounding")
	p.restore_view(Vector3(1.5, 0, -1.3), 0, 0)
	await tick()
	key(KEY_E)
	pages.reveal()
	if pages.items.is_empty():
		quit(1)
		return
	test(pages.items.size() == 2 and not pages.source_info.visible and pages.travel.disabled, "only witnessed records, source initially folded")
	pages.older.pressed.emit()
	test(pages.fact.text.contains("full brightness"), "older witnessed fact available")
	pages.newer.pressed.emit()
	pages.keep.pressed.emit()
	ui.notebook_text.select(0, 0, 0, 21)
	pages.pair.pressed.emit()
	pages.note.grab_focus()
	pages.note.insert_text_at_caret("A second look.")
	await tick()
	pages.origin.pressed.emit()
	test(pages.source_info.visible and pages.source_info.text.contains("23117"), "reveal provenance")
	ui.close_notebook()
	ui.open_notebook()
	test(pages.cover.visible and not pages.ledger.visible, "reopening always begins with writing")
	pages._settings()
	pages.sliders.reach.value = 7.5
	ui.close_notebook()
	game.apply_seed(1001)
	await tick()
	test(history.data.lights.size() == 1 and not history.data.lights.has(history.feature(plan, 1)), "another seed cannot inherit the lamp")
	await unload_game()
	await load_game()
	test(is_equal_approx(history.data.preferences.reach, 7.5), "notebook settings survive restart")
	test(game.world_seed == 1001 and history.data.events.size() == 3, "restart restores seed and event history")
	test(not JSON.stringify(history.data).contains("Private line") and FileAccess.get_sha256(ui.notes_path) == original, "no private prose imported or rewritten")
	p.restore_view(Vector3(1.5, 0, -1.3), 0, 0)
	ui.den_settings.values.reduced = true
	key(KEY_F)
	await tick()
	key(KEY_E)
	pages.reveal()
	pages.filter.pressed.emit()
	test(pages.items.size() == 1 and pages.note.text == "A second look." and pages.items[0].pair == "I remember the chair.", "kept passage and note survived reload")
	var obs = pages.items[0]
	var saved = history.configuration
	history.configuration = "other"
	test(history.source(obs).is_empty(), "incompatible source refused")
	history.configuration = saved
	var blocker := Node3D.new()
	game.add_child(blocker)
	DenBuilder.add_collider(blocker, "Block", FieldRNG.make_bounds(-24.5, -15, -23.5, -14), 0, 1.8)
	await tick()
	pages.travel.pressed.emit()
	await tick(8)
	test(game.world_seed == 1001 and ui.is_notebook_open() and p.seat.phase == p.seat.Phase.SEATED and pages.message.text.contains("obstructed"), "blocked return stays at desk in original seed")
	blocker.queue_free()
	await tick()
	pages.travel.pressed.emit()
	await tick(8)
	test(game.world_seed == 23117 and p.position.distance_to(VIEW) < 0.001 and is_equal_approx(p.pitch, 0.52) and is_zero_approx(p.yaw), "return from seated notebook restores seed, position and direction")
	test(not ui.is_notebook_open() and not p.get_node("CollisionShape3D").disabled and p.seat.phase == p.seat.Phase.WALK, "source return restores walk and chair")
	test(is_equal_approx(lamp().light_energy, low), "light level survives restart")
	var place_key: String = history.place(-2, 0)
	test(history.data.visits[place_key].count >= 2, "revisiting a place increments its walk count")
	p.restore_view(Vector3(58, 0, -57), 0, 0)
	await tick()
	test(not game.field_streamer.chunks.has("-2,1"), "room genuinely streamed out")
	p.restore_view(VIEW, 0, 0.52)
	await tick()
	test(is_equal_approx(lamp().light_energy, low) and plan.obstacles == game.field_streamer.chunks["-2,1"].plan.obstacles, "regenerated room retains geometry and change")
	key(KEY_R)
	await tick()
	test(p.position.z > 0 and not mem.returning_to_desk, "one-step trip home")
	history.visit(VIEW)
	history.request(plan, 1, Time.get_unix_time_from_system() - 4.0)
	mem.set_physics_process(false)
	await unload_game()
	await load_game()
	test(history.data.pending.is_empty() and history.data.events.size() == 4 and history.data.observations.size() == 2, "overdue response resolved once, unseen")
	await unload_game()
	await load_game()
	test(history.data.events.size() == 4 and history.data.lights.is_empty(), "no repeated delayed response")
	history.save()
	var slot: int = history.revision % 2
	await unload_game()
	f = FileAccess.open(base + "/history%d.json" % slot, FileAccess.WRITE)
	f.store_string("{")
	f.close()
	await load_game()
	test(history.data.events.size() == 4 and history.warning != "", "corrupted newest slot falls back to intact snapshot")
	await unload_game()
	for item in ["/packs", "/prose.txt", "/history0.json", "/history1.json", "/palette.cfg", ""]:
		DirAccess.remove_absolute(base + item)
	print("TEST_WORLD_MEMORY ", "PASS" if failed == 0 else "FAIL")
	quit(0 if failed == 0 else 1)
