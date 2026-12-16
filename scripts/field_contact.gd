extends RefCounted

var field
var player
var history
var rules
var intent := ""
var held := ""
var elapsed := 0.0
var last_pos := Vector3.ZERO
var last_view := Vector3.ZERO
var chalk_mat := StandardMaterial3D.new()
var tap := AudioStreamWAV.new()
var voice: AudioStreamPlayer3D
var cooldown := 0.0
var pressure_key := ""


func setup(system) -> void:
	field = system
	player = system.player
	history = system.history
	rules = system.rules
	player.contact_requested.connect(func(chalk: bool): intent = "chalk" if chalk else "touch")
	chalk_mat.albedo_color = Color("fffbe6")
	chalk_mat.emission_enabled = true
	chalk_mat.emission = Color("676348")
	# Short damped contact test tone, local to the touched surface.
	var pcm := PackedByteArray()
	pcm.resize(9600)
	for i in 4800:
		var t := i / 24000.0
		var wave := sin(TAU * t * 327) + 0.42 * sin(TAU * t * 897)
		pcm.encode_s16(i * 2, int(15000 * wave * exp(-32*t)))
	tap.mix_rate = 24000
	tap.format = AudioStreamWAV.FORMAT_16_BITS
	tap.data = pcm
	voice = AudioStreamPlayer3D.new()
	voice.stream = tap
	voice.bus = &"FixturesDirect"
	voice.max_distance = 12.0
	field.add_child(voice)


func _hit() -> Dictionary:
	var cam: Camera3D = player.camera
	var ray := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * rules.touch_range)
	ray.exclude = [player.get_rid()]
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or absf(hit.normal.y) > 0.01 or hit.position.y < 0.22:
		return {}
	var body: Node = hit.collider
	var name := str(body.name)
	if not (name.begins_with("Partition_") or name.begins_with("Column_") or name.begins_with("Slot_")):
		return {}
	var chunk := body.get_parent()
	var address := str(chunk.get_meta("field_address", ""))
	if not field.stream.chunks.has(address):
		return {}
	var plan: Dictionary = field.stream.chunks[address].plan
	if plan.threshold:
		return {}
	var p: Vector3 = hit.position
	var n: Vector3 = hit.normal
	var local: Dictionary = rules.sample(Vector2(p.x,p.z))
	var key: String = history.place(plan.cx, plan.cz) + "/" + name + "/" + str((p*5).round()) + str(n.round())
	return {"key": key, "anchor": key, "version": history.configuration, "seed": int(history.data.seed),
		"cx": plan.cx, "cz": plan.cz, "x": p.x, "y": p.y, "z": p.z, "nx": n.x, "nz": n.z,
		"walk": history.walk, "axes": local.axes, "set": rules.current.id, "place_label": "Wall"}


func _point(e: Dictionary) -> Vector3:
	return Vector3(e.x,e.y,e.z) + Vector3(e.nx,0,e.nz) * 0.012


func _send(base: Dictionary, kind: String, now: float, delay := 0.0) -> void:
	var e := base.duplicate(true)
	e.kind = kind
	e.time = now
	e.due = now + delay
	e.walk = history.walk
	e.key = e.anchor + "/" + kind
	e.place_label = "Chalk" if kind in ["chalk","bloom","still"] else "Wall"
	history.data.pending[e.key] = e


func _active() -> bool:
	return not rules.quiet and not history.locked and history.walk != 0 and not field.ui.is_blocking_input() and player.position.z < FieldRNG.EDGE_Z and (DisplayServer.get_name() == "headless" or field.game.get_window().has_focus())


func advance(dt: float, now: float) -> void:
	cooldown = maxf(0, cooldown - dt)
	# A held hand delays the reply. Once the player steps away, the
	# pending sound stays at the original surface instead of following.
	if not pressure_key.is_empty():
		var echo: Dictionary = history.data.pending.get(pressure_key, {})
		if echo.is_empty() or not _active() or not Input.is_key_pressed(KEY_E) or player.position.distance_to(last_pos) > 0.012:
			pressure_key = ""
		elif now - echo.time < 1.5:
			echo.due += dt
			echo.pressure = minf(1.0, (now - echo.time) / 1.5)
			history.dirty = true
	var action := intent
	intent = ""
	var pos: Vector3 = player.position
	var view: Vector3 = -player.camera.global_basis.z
	var resting := pos.distance_squared_to(last_pos) < 0.000001 and view.dot(last_view) > 0.999998
	last_pos = pos
	last_view = view
	if not _active():
		held = ""
		return
	if action != "" and cooldown <= 0:
		var target := _hit()
		if target.is_empty():
			field.ui.show_status_toast("Move closer to a Field wall beyond the first room")
			return
		var key: String = target.anchor
		if action == "chalk" and history.data.marks.has(key):
			return
		if history.data.pending.has(key + "/echo"):
			return
		_send(target, action, now)
		if action == "touch":
			var pace := clampf(player.velocity.length() / PlayerController.MOVE_SPEED, 0, 1)
			_send(target, "echo", now, lerpf(0.55, 3.5, target.axes.delay) * lerpf(1.0, 0.78, pace))
			pressure_key = key + "/echo"
		held = ""
		cooldown = 0.28
		return
	if not resting or history.data.marks.is_empty():
		held = ""
		return
	# Only a deliberately made, visible mark can respond to stillness.
	var mark: Dictionary = {}
	for candidate in history.data.marks.values():
		if candidate.seed != history.data.seed or candidate.version != history.configuration or candidate.kind != "chalk":
			continue
		var offset: Vector3 = _point(candidate) - player.camera.global_position
		if offset.length() > rules.touch_range + 0.6 or view.dot(offset.normalized()) < 0.965:
			continue
		if not field._clear(_point(candidate)) or history.data.pending.has(candidate.anchor + "/bloom"):
			continue
		mark = candidate
		break
	if mark.is_empty():
		held = ""
		return
	if held != mark.anchor:
		held = mark.anchor
		elapsed = 0
	elapsed += dt
	if elapsed >= rules.hold_seconds * lerpf(1.5, 0.60, mark.axes.stillness):
		_send(mark, "still", now)
		_send(mark, "bloom", now, lerpf(0.7, 4.8, mark.axes.delay))
		held = ""


func _hearing(e: Dictionary) -> bool:
	if not field.game.room_audio.enabled or field.ui.get_user_volume_linear() <= 0 or AudioServer.is_bus_mute(0):
		return false
	return player.camera.global_position.distance_to(_point(e)) <= lerpf(3.0, 10.0, e.axes.perception) and field._clear(_point(e))


func witness(e: Dictionary) -> Dictionary:
	if not _active():
		return {}
	if e.kind in ["touch","echo"]:
		if not _hearing(e):
			return {}
	else:
		var pos := _point(e)
		if not player.camera.is_position_in_frustum(pos) or pos.distance_to(player.camera.global_position) > lerpf(3.0, 9.0, e.axes.perception) or not field._clear(pos):
			return {}
	return {"x": player.position.x, "z": player.position.z, "yaw": player._render_yaw, "pitch": player._render_pitch}


func apply(e: Dictionary) -> void:
	var address := "%d,%d" % [e.cx,e.cz]
	if not field.stream.chunks.has(address):
		return
	if e.kind in ["touch", "echo"]:
		if _active() and _hearing(e):
			voice.global_position = _point(e)
			voice.volume_db = lerpf(-14, -3, e.axes.contact) - (7 if e.kind == "echo" else 0) + 3.0 * float(e.get("pressure", 0))
			voice.pitch_scale = lerpf(0.72, 1.18, e.axes.hum) * (0.82 if e.kind == "echo" else 1.0)
			voice.play()
		return
	_draw_mark(e, field.stream.chunks[address].node)


func rebuild(plan: Dictionary, chunk: Node3D) -> void:
	chunk.set_meta("field_address", "%d,%d" % [plan.cx,plan.cz])
	for e in history.data.marks.values():
		if e.seed == history.data.seed and e.version == history.configuration and e.cx == plan.cx and e.cz == plan.cz:
			_draw_mark(e, chunk)


func _draw_mark(e: Dictionary, chunk: Node3D) -> void:
	var id := "Chalk_" + str(e.anchor).sha256_text().left(16)
	var node := chunk.get_node_or_null(id) as Node3D
	if node == null:
		node = Node3D.new()
		node.name = id
		chunk.add_child(node)
		node.position = _point(e)
		node.rotation.y = atan2(e.nx, e.nz)
	var count := 2 if e.kind == "bloom" else 1
	while node.get_child_count() < count:
		var line := MeshInstance3D.new()
		var box := BoxMesh.new()
		var second := node.get_child_count() == 1
		box.size = Vector3(0.016, lerpf(0.10, 0.24, e.axes.residue) * (0.72 if second else 1.0), 0.004)
		line.mesh = box
		line.material_override = chalk_mat
		line.position.x = 0.043 if second else 0.0
		line.rotation.z = -0.16
		line.set_meta("asset_tag", "drifter_chalk")
		line.add_to_group("pack_placeholders")
		node.add_child(line)
	if e.kind == "still":
		var bright := chalk_mat.duplicate() as StandardMaterial3D
		bright.emission_energy_multiplier = 4.0
		node.get_child(0).material_override = bright
	else:
		node.get_child(0).material_override = chalk_mat
