extends Node

const History := preload("res://scripts/world_memory.gd")
var history := History.new()
var rules := preload("res://scripts/field_rules.gd").new()
var contact := preload("res://scripts/field_contact.gd").new()
var game
var player
var ui
var stream
var returning := false
var returning_to_desk := false
var requested := false
var _save_time := 0.0
var _reported := ""


func setup(owner_node, directory: String) -> void:
	game = owner_node
	player = game.player
	ui = game.notebook_ui
	stream = game.field_streamer
	history.directory = directory
	history.setup(stream)
	rules.setup(history)
	stream.rules = rules
	contact.setup(self)
	ui.rule_panel.setup(self, ui.pause_panel)
	apply_effects()
	if not rules.warnings.is_empty():
		ui.show_status_toast(rules.warnings[0])
	# A consequence that matured between runs was not witnessed on startup.
	history.resolve(Time.get_unix_time_from_system(), func(_event): return {}, func(_event): pass)
	game.world_seed = int(history.data.seed)
	stream.chunk_loaded.connect(apply_chunk)
	ui.pages.setup(history, ui)
	ui.pages.return_requested.connect(recall)
	player.field_action.connect(func(): requested = true)
	player.desk_requested.connect(back_to_desk)


func apply_effects() -> void:
	var env: Environment = game.get_node("WorldEnvironment").environment
	env.sdfgi_enabled = rules.full_effects
	env.ssil_enabled = rules.full_effects
	env.volumetric_fog_enabled = rules.full_effects
	game.get_viewport().msaa_3d = Viewport.MSAA_2X if rules.full_effects else Viewport.MSAA_DISABLED


func _exit_tree() -> void:
	if history.dirty:
		history.save()


func apply_chunk(plan: Dictionary, chunk: Node3D) -> void:
	contact.rebuild(plan, chunk)
	if plan.threshold or history.data.lights.is_empty():
		return
	for i in plan.lamps.size():
		var key := history.feature(plan, i)
		if history.data.lights.has(key):
			_set_level(chunk, i, history.data.lights[key])


func refresh() -> void:
	for entry in stream.chunks.values():
		apply_chunk(entry.plan, entry.node)


func _set_level(chunk: Node3D, i: int, level: float) -> void:
	var light := chunk.get_node_or_null("Lamp_%d_Light" % i) as OmniLight3D
	if not light:
		return
	if not light.has_meta("initial_energy"):
		light.set_meta("initial_energy", light.light_energy)
	light.light_energy = float(light.get_meta("initial_energy")) * level
	for mesh in chunk.get_node("Lamp_%d" % i).find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh.get_surface_count() < 2:
			continue
		var diffuser := mesh.get_surface_override_material(1) as ShaderMaterial
		if diffuser:
			if not diffuser.has_meta("initial_emission"):
				diffuser.set_meta("initial_emission", diffuser.get_shader_parameter("emission_strength"))
			diffuser.set_shader_parameter("emission_strength", float(diffuser.get_meta("initial_emission")) * level)


func _apply_event(event: Dictionary) -> void:
	if event.has("kind"):
		contact.apply(event)
		return
	var address := "%d,%d" % [event.cx, event.cz]
	if stream.chunks.has(address):
		var entry: Dictionary = stream.chunks[address]
		_set_level(entry.node, int(event.lamp), event.level)


func _clear(target: Vector3) -> bool:
	var camera: Camera3D = player.camera
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, target)
	ray.exclude = [player.get_rid()]
	return camera.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _point(plan: Dictionary, i: int) -> Vector3:
	var lamp: Dictionary = plan.lamps[i]
	return Vector3(lamp.x, float(plan.ceiling_y) - 0.10, lamp.z)


func _target() -> Dictionary:
	var best := {}
	var score := 0.0
	var camera: Camera3D = player.camera
	for entry in stream.chunks.values():
		var plan: Dictionary = entry.plan
		if plan.threshold or not plan.area.grow(history.data.preferences.reach).has_point(Vector2(player.position.x, player.position.z)):
			continue
		for i in plan.lamps.size():
			if not plan.lamps[i].lit or plan.lamps[i].power <= 0.01:
				continue
			var point := _point(plan, i)
			var offset := point - camera.global_position
			if offset.length() > history.data.preferences.reach:
				continue
			var alignment := -camera.global_basis.z.dot(offset.normalized())
			if alignment > maxf(score, 0.98) and _clear(point):
				score = alignment
				best = {"plan": plan, "index": i}
	return best


func _witness(event: Dictionary) -> Dictionary:
	if rules.quiet or returning or ui.is_blocking_input() or player.position.z >= FieldRNG.EDGE_Z or (DisplayServer.get_name() != "headless" and not game.get_window().has_focus()):
		return {}
	var address := "%d,%d" % [event.cx, event.cz]
	if not stream.chunks.has(address):
		return {}
	if event.has("kind"):
		return contact.witness(event)
	var point := _point(stream.chunks[address].plan, int(event.lamp))
	var camera: Camera3D = player.camera
	if not camera.is_position_in_frustum(point) or camera.global_position.distance_to(point) > history.data.preferences.reach or not _clear(point):
		return {}
	return {"x": player.position.x, "z": player.position.z, "yaw": player._render_yaw, "pitch": player._render_pitch}


func _physics_process(delta: float) -> void:
	if returning:
		requested = false
		return
	var now := Time.get_unix_time_from_system()
	if not (game.armed_seed != -1 and not game._was_in_field and player.position.z < FieldRNG.EDGE_Z):
		history.visit(player.position)
		if player.position.z >= FieldRNG.EDGE_Z:
			returning_to_desk = false
	contact.advance(delta, now)
	if not rules.quiet and (requested or player._render_pitch > 0.15) and not ui.is_blocking_input() and player.position.z < FieldRNG.EDGE_Z:
		var target := _target()
		if not target.is_empty() and not history.locked:
			var key := history.feature(target.plan, target.index)
			if requested:
				history.request(target.plan, target.index, now)
			if not history.data.pending.has(key):
				ui.notebook_hint.text = "[G] Restore light" if history.data.lights.has(key) else "[G] Dim light"
				ui.notebook_hint.visible = true
		elif requested:
			ui.show_status_toast(history.warning if history.locked else "Face a nearby lit fixture beyond the first room")
	requested = false
	history.resolve(now, _witness, _apply_event)
	_save_time += delta
	if _save_time >= 2.0:
		_save_time = 0.0
		if history.dirty:
			history.save()
		if history.warning != "" and _reported != history.warning:
			ui.show_status_toast(history.warning)
		_reported = history.warning


func _clear_stance(pos: Vector3) -> bool:
	var body: CollisionShape3D = player.get_node("CollisionShape3D")
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body.shape
	query.transform = Transform3D(Basis.IDENTITY, pos + body.position + Vector3.UP * 0.01)
	query.exclude = [player.get_rid()]
	var space = player.get_world_3d().direct_space_state
	var floor_ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.05, pos - Vector3.UP * 0.1)
	floor_ray.exclude = [player.get_rid()]
	return not space.intersect_ray(floor_ray).is_empty() and space.intersect_shape(query, 1).is_empty()


func recall(observation: Dictionary) -> void:
	if returning or not ui.is_notebook_open():
		return
	var destination := history.source(observation)
	if destination.is_empty():
		ui.pages.message.text = "This source needs its original generation settings."
		return
	returning = true
	ui.pages.set_busy(true)
	var previous: int = game.world_seed
	var old_arm: int = game.armed_seed
	var pose: Dictionary = destination.pose
	var pos := Vector3(pose.x, 0, pose.z)
	# Keep the desk pose intact until the exact destination passes physics.
	# Stage the destination without committing a seed change on disk.
	history.data.seed = destination.seed
	rules.bind_seed(destination.seed)
	stream.set_seed_and_rebuild(destination.seed, pos)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not _clear_stance(pos):
		history.data.seed = previous
		rules.bind_seed(previous)
		stream.set_seed_and_rebuild(previous, player.position)
		game.armed_seed = old_arm
		ui.pages.message.text = "The source is obstructed. You are still at the desk."
	else:
		history.dirty = true
		game.world_seed = destination.seed
		game.armed_seed = -1
		game._was_in_field = true
		game._refresh_seed_hud()
		history.leave()
		player.restore_view(pos, pose.yaw, pose.pitch)
		returning_to_desk = true
		ui.pages.set_busy(false)
		ui.close_notebook()
		ui.show_status_toast("R  ·  Return to the Den")
	ui.pages.set_busy(false)
	returning = false


func back_to_desk() -> void:
	if returning or not returning_to_desk or ui.is_blocking_input():
		return
	returning_to_desk = false
	history.leave()
	player.restore_view(Vector3(0, 0, 2.10), 0.0, -0.05)
	stream.sync_around(player.position)
	game._was_in_field = false
