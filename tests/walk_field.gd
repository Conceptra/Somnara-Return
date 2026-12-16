extends Node

var root: Window

# Offline telemetry harness. Pass a duration in seconds after --, use an isolated user profile.
const STEP := 0.4
var duration := 600
var main
var player
var route := PackedVector2Array()
var index := 0
var direction := 1
var distance := 0.0
var previous := Vector2.ZERO
var moving := false
var changes := 0
var last_address := ""
var rooms := {}
var frames := PackedInt32Array()
var minimum := 100000.0
var below := 0
var slow := 0
var loads := 0
var buckets := []
var stalled := 0.0
var releases := 0
var anchor := Vector2.ZERO
var seen_hard := {}
var seen_fluid := {}
var start_ticks := 0


func begin(seconds: int) -> void:
	root = get_tree().root
	duration = seconds
	main = get_parent()
	call_deferred("_run")


func _plan() -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-120, 0, 241, 346)
	grid.cell_size = Vector2.ONE * STEP
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for z in 12:
		for x in range(-4,5):
			var plan := FieldRNG.make_chunk_plan(main.world_seed,x,z)
			var rects: Array = []
			rects.append_array(plan.obstacles)
			rects.append_array(plan.columns)
			for box in plan.slots + plan.soffits:
				if box.y_low < 2.1:
					rects.append(box.rect)
			for odd in plan.oddities:
				if odd.has("collision_rects"):
					rects.append_array(odd.collision_rects)
				elif odd.get("has_collider",true) and odd.has("rect"):
					rects.append(odd.rect)
			for r in rects:
				var b: Rect2 = r.grow(0.56)
				var first := Vector2i(ceil(b.position.x/STEP),ceil((-4.4-b.end.y)/STEP))
				var last := Vector2i(floor(b.end.x/STEP),floor((-4.4-b.position.y)/STEP))
				var region := Rect2i(first,last-first+Vector2i.ONE).intersection(grid.region)
				if region.has_area():
					grid.fill_solid_region(region)
	var source := Vector2i.ZERO
	for target in [Vector2i(-60,46),Vector2i(70,110),Vector2i(-82,218),Vector2i(0,335),Vector2i(110,274),Vector2i(-98,130)]:
		var segment := grid.get_id_path(source,target,true)
		if segment.size() < 6:
			continue
		for node in segment:
			route.append(Vector2(node.x*STEP,-4.4-node.y*STEP))
		source = segment[-1]
	print("waypoints ",route.size(), " far ",source)


func _step() -> void:
	if not moving:
		return
	# Windows can release simulated keys when focus changes. Reassert only
	# the local test event. Keep the controller and collision path unchanged.
	if not Input.is_key_pressed(KEY_W):
		releases += 1
		var forward := InputEventKey.new()
		forward.keycode = KEY_W
		forward.pressed = true
		Input.parse_input_event(forward)
		Input.flush_buffered_events()
	var pos := Vector2(player.position.x, player.position.z)
	distance += pos.distance_to(previous)
	previous = pos
	if pos.distance_to(anchor) > 0.35:
		stalled = 0.0
		anchor = pos
	else:
		stalled += 1.0/Engine.physics_ticks_per_second
	if stalled > 3.0:
		printerr("BLOCKED ",pos," target ",route[index]," at ",index," key ",Input.is_key_pressed(KEY_W)," menu ",main.notebook_ui.is_blocking_input()," collisions ",player.get_slide_collision_count()," yaw ",player.yaw)
		get_tree().quit(2)
		return
	while pos.distance_to(route[index]) < 0.28:
		if index+direction < 0 or index+direction >= route.size():
			direction *= -1
		index += direction
	var delta := route[index] - pos
	player.yaw = atan2(-delta.x,-delta.y)
	var address: String = main.field_streamer.current_address
	if last_address != address:
		changes += 1
		last_address = address
		rooms[address] = true
		if main.field_streamer.chunks.has(address):
			var info: Dictionary = main.field_streamer.chunks[address].plan.get("field_mix",{})
			if not info.is_empty():
				if info.hard != "":
					seen_hard[address] = true
				else:
					seen_fluid[address] = true


func _run() -> void:
	player = main.player
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	await get_tree().process_frame
	root.size = Vector2i(1920,1080)
	if OS.get_cmdline_user_args().has("--offscreen-walk"):
		root.position = Vector2i(-4250,100)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	main.room_audio.ensure_started()
	_plan()
	if route.size() < 150:
		get_tree().quit(3)
		return
	main.field_streamer.chunk_loaded.connect(func(_plan,_chunk): loads += 1)
	get_tree().physics_frame.connect(_step)
	await get_tree().create_timer(8).timeout
	if root.size != Vector2i(1920,1080):
		printerr("Unexpected viewport ",root.size)
		get_tree().quit(4)
		return
	print("start ",root.size," scale ",root.scaling_3d_scale," vsync ",DisplayServer.window_get_vsync_mode()," tags ",main.packs.show_tags," quiet ",main.field_memory.rules.quiet)
	previous = Vector2(player.position.x,player.position.z)
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	moving = true
	var last := Time.get_ticks_usec()
	start_ticks = last
	var stamp := last
	var counter := 0
	var worst := 0
	while last - start_ticks < duration * 1000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := now-last
		last = now
		frames.append(dt)
		counter += 1
		worst = maxi(worst, dt)
		if dt >= 16667:
			slow += 1
		if now - stamp >= 1000000:
			var fps := counter * 1000000.0 / (now-stamp)
			minimum = minf(minimum,fps)
			if fps <= 60:
				below += 1
			buckets.append([now-start_ticks,counter,now-stamp,worst,distance,changes,loads,OS.get_static_memory_usage()])
			if root.size != Vector2i(1920,1080):
				printerr("Resized ",root.size)
				get_tree().quit(4)
				return
			if buckets.size()%10 == 0:
				var progress := FileAccess.open("user://progress.json", FileAccess.WRITE)
				progress.store_string(JSON.stringify({"releases":releases,"size":str(root.size),"seconds":buckets.size(),"distance":distance,"min_fps":minimum,"slow":slow,"rooms":rooms.size(),"loads":loads}))
				progress.close()
				print("walk ",buckets.size()," s  ",roundi(distance)," m  min fps ",minimum,"  slow ",slow,"  chunks ",loads)
			worst = 0
			counter = 0
			stamp = now
	moving = false
	var file := FileAccess.open("user://frame_times.bin",FileAccess.WRITE)
	file.store_buffer(frames.to_byte_array())
	file.close()
	var n := frames.size()
	frames.sort()
	var summary := {"releases":releases,"size":str(root.size),"seconds":(last-start_ticks)*0.000001, "frames":n,"mean_fps":n*1000000.0/(last-start_ticks),
		"worst_second":minimum,"seconds_at_or_below_60":below,"slow_frames":slow,"max_ms":frames[-1]*0.001,
		"p99_ms":frames[int(n*0.99)]*0.001,"p999_ms":frames[int(n*0.999)]*0.001,
		"distance":distance,"changes":changes,"unique":rooms.size(),"loads":loads,"hard":seen_hard.size(),"fluid":seen_fluid.size()}
	print("RESULT ",JSON.stringify(summary))
	file = FileAccess.open("user://walk.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"summary":summary,"samples":buckets}))
	file.close()
	get_tree().quit()
