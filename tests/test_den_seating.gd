extends SceneTree

# Run headless. Use unique preference paths and leave the personal notebook alone.
var failures := 0
var main
var player


func _init() -> void:
	call_deferred("_run")


func verify(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)


func key(code: Key, echo := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	e.echo = echo
	player._unhandled_input(e)


func step(count: int) -> void:
	for i in count:
		player._physics_process(1.0 / 60)


func ray(start: Vector3, end: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(start, end)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


func tags() -> void:
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	var frame := 0
	var missing := 0
	for mesh in meshes:
		if str(mesh.get_meta("asset_tag", "")).is_empty() or not mesh.is_in_group("pack_placeholders"):
			missing += 1
		if mesh.get_meta("asset_tag", "") == "den_window":
			frame += 1
	verify(missing == 0 and frame == 4, "%d meshes, %d missing tags, %d window parts" % [meshes.size(), missing, frame])


func _run() -> void:
	var base := "user://den_test_%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	main = load("res://scenes/Main.tscn").instantiate()
	main.memory_directory = base
	main.get_node("NotebookUI").notes_path = base + "/prose.txt"
	main.packs = preload("res://scripts/material_packs.gd").new(base + "/packs", base + "/palette.cfg")
	main.get_node("NotebookUI").den_settings.config_path = base + "/den.cfg"
	root.add_child(main)
	player = main.player
	player.set_physics_process(false)
	player.set_process(false)
	var ui = main.notebook_ui
	var controls = ui.den_settings
	var seat = player.seat
	var cam = player.camera
	await physics_frame
	await physics_frame
	tags()
	player.position = Vector3(1.79, 0, -3.9)
	key(KEY_F)
	verify(seat.phase == seat.Phase.WALK, "Field cannot activate Den chair")
	player.position = Vector3(0, 0, -2.5)
	verify(not player.test_move(player.transform, Vector3.FORWARD * 1.5), "door clear for walking capsule")
	var approach := Vector3(1.27, 0, -0.91)
	player.position = approach
	key(KEY_F, true)
	verify(seat.phase == seat.Phase.WALK, "key repeat ignored")
	key(KEY_F)
	step(18)
	var first: float = seat.chair.position.z
	key(KEY_F)
	ui.open_pause()
	step(30)
	key(KEY_F)
	verify(seat.phase == seat.Phase.LOWER and seat.chair.position.z == first, "pause freezes slide and blocks input")
	ui.close_pause()
	var last_y: float = cam.position.y
	var last_z := first
	var smooth := true
	for i in 60:
		step(1)
		smooth = smooth and cam.position.y <= last_y + 0.001 and absf(cam.position.y - last_y) < 0.02
		smooth = smooth and seat.chair.position.z >= last_z and seat.collider.position.is_equal_approx(seat.chair.position + Vector3.UP * 0.45)
		last_y = cam.position.y
		last_z = seat.chair.position.z
	verify(smooth and first > seat.rest.z and is_equal_approx(last_z, seat.rest.z + 0.43) and is_equal_approx(last_y, 1.17), "one slide, matched collider and continuous descent")
	var seated: Vector3 = player.position
	var walk := InputEventKey.new()
	walk.keycode = KEY_W
	walk.pressed = true
	Input.parse_input_event(walk)
	Input.flush_buffered_events()
	step(65)
	verify(Input.is_key_pressed(KEY_W) and player.position == seated and player.velocity.is_zero_approx(), "held walk cannot move seated player")
	walk = walk.duplicate()
	walk.pressed = false
	Input.parse_input_event(walk)
	Input.flush_buffered_events()
	var eye: Vector3 = cam.global_position
	verify(player.pitch > 0 and ray(eye, eye - cam.global_basis.z * 2.5).is_empty(), "gaze crosses both wall layers")
	verify(not ray(Vector3(1.78, 0.83, -2.8), Vector3(1.78, 0.83, -3.6)).is_empty(), "solid below sill")
	var landmark := Vector3(2.65, 1.45, -16)
	var a := ray(eye, landmark)
	var b := ray(Vector3(0, 1.45, -3.1), a.get("position", landmark) + Vector3.FORWARD * 0.10)
	print("Shared partition at ", a.get("position"), " / ", b.get("position"))
	verify(a.get("collider") != null and a.get("collider") == b.get("collider") and main.field_streamer.is_ancestor_of(a.collider), "door and window show same streamed partition")
	key(KEY_SPACE)
	step(12)
	var mid: float = player.pitch
	seat.interrupt()
	step(35)
	verify(not seat.turning and is_equal_approx(mid, player.pitch), "interrupt holds intermediate angle")
	key(KEY_SPACE)
	step(45)
	key(KEY_SPACE)
	step(45)
	var page: Vector3 = seat.page.global_position + Vector3.UP * 0.018
	verify((-cam.global_basis.z).dot(eye.direction_to(page)) > 0.999 and player.can_write_notebook(), "page centered and within writing range")
	main._switch_pack("pass_a")
	main._switch_pack("clay")
	tags()
	verify(main.world_seed == 23117 and player.position == seated, "pack changes preserve seat and seed")
	key(KEY_F)
	step(80)
	await physics_frame
	await physics_frame
	verify(player.position.is_equal_approx(approach) and seat.chair.position.is_equal_approx(seat.rest) and not player.get_node("CollisionShape3D").disabled and not player.test_move(player.transform, Vector3.BACK * 0.18), "stand returns to clear approach with collision")
	ui.open_pause()
	controls.open()
	for id in controls.RANGES:
		controls.inputs[id].value = controls.inputs[id].max_value
	controls.inputs.reduced.button_pressed = true
	controls.inputs.auto.button_pressed = false
	ui.close_pause()
	await physics_frame
	await physics_frame
	var cfg := ConfigFile.new()
	verify(cfg.load(base + "/den.cfg") == OK and cfg.get_value("den", "reduced") and is_equal_approx(cfg.get_value("den", "eye"), 1.35), "pause settings saved")
	verify(is_equal_approx(main.den_room.window_dimensions.x, 2.15) and main.den_room.get_node("WindowBay/DenWindowLeft").position.x > FieldRNG.DOOR_HALF, "opening rebuilt inside wall")
	tags()
	key(KEY_F)
	verify(seat.phase == seat.Phase.SEATED and is_equal_approx(cam.position.y, 1.35) and player.pitch < 0, "reduced motion with automatic glance disabled")
	key(KEY_SPACE)
	verify(player.pitch > 0 and not seat.turning, "instant glance")
	key(KEY_F)
	verify(seat.phase == seat.Phase.WALK and player.position.is_equal_approx(approach), "instant stand")
	key(KEY_F)
	key(KEY_E)
	key(KEY_F)
	verify(ui.is_notebook_open() and seat.phase == seat.Phase.SEATED, "E opens editor and typing F cannot stand")
	for i in 5:
		await process_frame
	main.queue_free()
	# Allow the dummy audio driver to drain the fixture players.
	await create_timer(0.25).timeout
	for path in ["/den.cfg", "/palette.cfg", "/history0.json", "/history1.json", "/packs", ""]:
		DirAccess.remove_absolute(base + path)
	print("TEST_DEN_SEATING ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
