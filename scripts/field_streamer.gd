class_name FieldStreamer
extends Node3D

## Deterministic 7x7 (LOAD_RADIUS=3) chunk streamer for the Yellow Rooms beyond EDGE_Z.

@export_range(0.0, 1.0, 0.01) var mutation_rate := 0.78
@export_range(0.0, 1.0, 0.01) var echo_chance := 0.16
@export_range(0.0, 1.0, 0.01) var remove_bias := 0.20

@export_group("Stage 3A Spatial Regimes")
@export_range(1, 8, 1) var open_region_cap := 2
@export_range(1, 8, 1) var tight_region_cap := 4
@export_range(0.1, 2.0, 0.05) var drift_wavelength_scale := 0.5
@export_range(0.0, 1.0, 0.05) var contrast_bias := 0.30
@export_range(0.0, 1.0, 0.05) var braid := 0.15
@export_enum("1.5", "2.0") var maze_pitch_mode := 1
@export_range(0.0, 1.0, 0.01) var weight_vista := 0.05
@export_range(0.0, 1.0, 0.01) var weight_open := 0.14
@export_range(0.0, 1.0, 0.01) var weight_normal := 0.35
@export_range(0.0, 1.0, 0.01) var weight_tight := 0.34
@export_range(0.0, 1.0, 0.01) var weight_maze := 0.12

signal chunk_loaded(plan: Dictionary, chunk: Node3D)

var seed_val := FieldRNG.DEFAULT_SEED
var mats: MaterialLibrary
var chunks: Dictionary = {}
var current_address := ""
var rules
var fringe: Array[Vector2i] = []
var previous_cell := Vector2i.ZERO


func setup(p_seed: int, p_mats: MaterialLibrary) -> void:
	seed_val = p_seed
	mats = p_mats
	_sync_dials()


func _sync_dials() -> void:
	FieldRNG.mutation_rate = mutation_rate
	FieldRNG.echo_chance = echo_chance
	FieldRNG.remove_bias = remove_bias
	FieldRNG.open_region_cap = open_region_cap
	FieldRNG.tight_region_cap = tight_region_cap
	FieldRNG.drift_wavelength_scale = drift_wavelength_scale
	FieldRNG.contrast_bias = contrast_bias
	FieldRNG.braid = braid
	FieldRNG.maze_pitch = 1.5 if maze_pitch_mode == 0 else 2.0
	FieldRNG.weight_vista = weight_vista
	FieldRNG.weight_open = weight_open
	FieldRNG.weight_normal = weight_normal
	FieldRNG.weight_tight = weight_tight
	FieldRNG.weight_maze = weight_maze


func sync_around(world_pos: Vector3) -> void:
	if mats == null:
		return
	_sync_dials()
	var coords := FieldRNG.coordinates(world_pos.x, world_pos.z)
	var address := "%d,%d" % [coords.x, coords.y]
	if address == current_address:
		return
	# Large jumps and new worlds are synchronous. During ordinary walking,
	# build only the distant incoming strip over successive render frames.
	var stagger := current_address != "" and coords.distance_squared_to(previous_cell) <= 2
	previous_cell = coords
	fringe.clear()
	current_address = address

	var to_remove: Array[String] = []
	for key: String in chunks.keys():
		var entry: Dictionary = chunks[key]
		var plan: Dictionary = entry["plan"]
		if absi(int(plan["cx"]) - coords.x) > FieldRNG.LOAD_RADIUS or absi(int(plan["cz"]) - coords.y) > FieldRNG.LOAD_RADIUS:
			var node: Node3D = entry["node"]
			node.queue_free()
			to_remove.append(key)
	for key in to_remove:
		chunks.erase(key)

	var min_z := maxi(0, coords.y - FieldRNG.LOAD_RADIUS)
	var max_z := coords.y + FieldRNG.LOAD_RADIUS
	for cz in range(min_z, max_z + 1):
		for cx in range(coords.x - FieldRNG.LOAD_RADIUS, coords.x + FieldRNG.LOAD_RADIUS + 1):
			var key := "%d,%d" % [cx, cz]
			if chunks.has(key):
				continue
			if stagger and maxi(absi(cx - coords.x), absi(cz - coords.y)) > 1:
				fringe.append(Vector2i(cx, cz))
			else:
				_load_cell(cx, cz)


func _process(_delta: float) -> void:
	if not fringe.is_empty():
		var cell: Vector2i = fringe.pop_front()
		_load_cell(cell.x, cell.y)


func _load_cell(x: int, z: int) -> void:
	var plan := FieldRNG.make_chunk_plan(seed_val, x, z)
	var chunk_node := _build_chunk(plan)
	add_child(chunk_node)
	chunk_loaded.emit(plan, chunk_node)
	chunks["%d,%d" % [x,z]] = {"plan": plan, "node": chunk_node}


func set_seed_and_rebuild(new_seed: int, world_pos: Vector3) -> void:
	seed_val = new_seed
	for key: String in chunks.keys():
		var entry: Dictionary = chunks[key]
		var node: Node3D = entry.get("node") as Node3D
		if is_instance_valid(node):
			node.queue_free()
	chunks.clear()
	current_address = ""
	sync_around(world_pos)

func _build_chunk(plan: Dictionary) -> Node3D:
	var root := Node3D.new()
	var cx: int = plan["cx"]
	var cz: int = plan["cz"]
	root.name = "Chunk_%d_%d" % [cx, cz]

	var area: Rect2 = plan["area"]
	var h := float(plan.get("ceiling_y", FieldRNG.WALL_HEIGHT))

	DenBuilder.add_slab(root, "Floor", area, -0.05, 0.0, mats.field_carpet, true)
	DenBuilder.add_slab(root, "Ceiling", area, h, h + 0.05, mats.ceiling_grid_field, true)

	var has_baseboard := bool(plan.get("has_baseboard", true))
	if cz == 0 and not bool(plan["threshold"]):
		var south_wall := FieldRNG.make_bounds(area.position.x, FieldRNG.EDGE_Z - 0.145, area.end.x, FieldRNG.EDGE_Z)
		DenBuilder.add_wall(root, "EdgeWall", south_wall, 0.0, h, mats.field_yellow_wall, mats.trim_field, true, has_baseboard)

	var obstacles: Array = plan["obstacles"]
	for i in range(obstacles.size()):
		var box: Rect2 = obstacles[i]
		DenBuilder.add_wall(root, "Partition_%d" % i, box, 0.0, h, mats.field_yellow_wall, mats.trim_field, true, has_baseboard)

	var soffits: Array = plan.get("soffits", [])
	for i in range(soffits.size()):
		var sf: Dictionary = soffits[i]
		var sr: Rect2 = sf["rect"]
		var y_lo := float(sf["y_low"])
		var y_hi := float(sf["y_high"])
		var has_col := bool(sf.get("collider", y_lo < 2.10))
		DenBuilder.add_wall(root, "Soffit_%d" % i, sr, y_lo, y_hi, mats.field_yellow_wall, mats.trim_field, has_col, false)

	var columns: Array = plan.get("columns", [])
	for i in range(columns.size()):
		var col_box: Rect2 = columns[i]
		DenBuilder.add_column(
			root,
			"Column_%d" % i,
			col_box,
			0.0,
			h,
			mats.field_yellow_wall,
			mats.trim_field,
			has_baseboard,
			true
		)
	var slots: Array = plan.get("slots", [])
	for i in range(slots.size()):
		var sl: Dictionary = slots[i]
		var sr: Rect2 = sl["rect"]
		var y_lo := float(sl["y_low"])
		var y_hi := float(sl["y_high"])
		DenBuilder.add_wall(root, "Slot_%d" % i, sr, y_lo, y_hi, mats.field_yellow_wall, mats.trim_field, y_lo <= 2.10, has_baseboard)
	
	var oddities: Array = plan.get("oddities", [])
	for i in range(oddities.size()):
		var odd: Dictionary = oddities[i]
		DenBuilder.add_oddity(root, "Oddity_%d" % i, odd, mats, has_baseboard, h)

	var lamps: Array = plan["lamps"]
	var lit_shadows_used := 0
	for i in range(lamps.size()):
		var lamp: Dictionary = lamps[i]
		var is_lit := bool(lamp.get("lit", true))
		var shadows := is_lit and bool(plan["threshold"]) and lit_shadows_used < 2
		if shadows:
			lit_shadows_used += 1
		var flicker_amt := 0.030 if (is_lit and (cx * 7 + cz * 13 + i) % 7 == 0 and not bool(plan["threshold"])) else 0.006
		var flicker_seed := float(cx * 31 + cz * 17 + i * 5)
		var diff_mat := mats.make_diffuser_material(true, flicker_amt, flicker_seed, is_lit)
		DenBuilder.add_lamp(
			root,
			"Lamp_%d" % i,
			float(lamp["x"]),
			float(lamp["z"]),
			bool(lamp["long_z"]),
			float(lamp["power"]),
			lamp["color"] as Color,
			diff_mat,
			shadows,
			is_lit,
			h
		)

	if rules != null and not plan.threshold:
		_apply_rules(root, plan)
	mats.apply_surfaces(root)
	return root


func _apply_rules(chunk: Node3D, plan: Dictionary) -> void:
	var center: Vector2 = plan.area.get_center()
	var mix: Dictionary = rules.sample(center)
	var axes: Dictionary = mix.axes
	plan["field_mix"] = mix
	var floor_mesh := chunk.get_node("Floor") as MeshInstance3D
	var tone: Color = plan.carpet_tone
	floor_mesh.set_instance_shader_parameter("field_gain", tone.r * lerpf(1.06, 0.88, axes.wear))
	# A deterministic, non-blocking worn patch from the original wear material.
	var rng := FieldRNG.chunk_random(seed_val, plan.cx, plan.cz, 13041)
	if rng.next_float() < (axes.wear - 0.25) * 0.55:
		var mark := center + Vector2(rng.next_float()-0.5, rng.next_float()-0.5) * 8.0
		var size := Vector2(0.18 + axes.wear * 0.25, 0.35 + axes.residue * 1.9)
		var patch := Rect2(mark - size * 0.5, size)
		var clear := true
		for rect in plan.obstacles + plan.columns:
			if patch.intersects(rect):
				clear = false
		if clear:
			DenBuilder.add_slab(chunk, "WornPatch", patch, 0.001, 0.002, mats.field_carpet_wear, false)
	for i in plan.lamps.size():
		var light := chunk.get_node_or_null("Lamp_%d_Light" % i) as OmniLight3D
		if not light:
			continue
		var point := Vector2(light.position.x, light.position.z)
		var profile: Dictionary = rules.sample(point).axes
		light.light_energy *= lerpf(0.66, 1.22, profile.light)
		light.light_color = light.light_color.lerp(Color(0.76, 0.91, 1.0), 0.35 * profile.hum)
		var hum := chunk.get_node("Lamp_%d_Hum" % i) as AudioStreamPlayer3D
		hum.pitch_scale *= float(plan.hum_pitch) * lerpf(0.974, 1.026, profile.hum)
