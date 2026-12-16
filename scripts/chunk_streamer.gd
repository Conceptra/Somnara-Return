class_name Chunk_Streamer
extends Node3D

## Deterministic 5x5 (LOAD_RADIUS=2) chunk streamer for the Yellow Rooms beyond EDGE_Z.
## Change vs. previous version: missing chunks are queued nearest-first and built
## CHUNKS_PER_FRAME per frame (no hitch when crossing a chunk border), and chunks only
## unload once they are UNLOAD_MARGIN chunks past the load radius (no thrash at borders).
## _build_chunk() is unchanged.

const CHUNKS_PER_FRAME := 1
const UNLOAD_MARGIN := 1

var seed_val := FieldRNG.DEFAULT_SEED
var mats: MaterialLibrary
var chunks: Dictionary = {}
var current_address := ""

var _pending: Array[Vector2i] = []
var _center := Vector2i.ZERO


func setup(p_seed: int, p_mats: MaterialLibrary) -> void:
	seed_val = p_seed
	mats = p_mats


func _process(_delta: float) -> void:
	if not _pending.is_empty():
		_drain(CHUNKS_PER_FRAME)


func sync_around(world_pos: Vector3) -> void:
	if mats == null:
		return
	var coords := FieldRNG.coordinates(world_pos.x, world_pos.z)
	var address := "%d,%d" % [coords.x, coords.y]
	if address == current_address:
		return
	current_address = address
	_center = Vector2i(int(coords.x), int(coords.y))

	# unload, with hysteresis
	var unload_radius: int = FieldRNG.LOAD_RADIUS + UNLOAD_MARGIN
	var to_remove: Array[String] = []
	for key: String in chunks.keys():
		var entry: Dictionary = chunks[key]
		var plan: Dictionary = entry["plan"]
		if absi(int(plan["cx"]) - _center.x) > unload_radius or absi(int(plan["cz"]) - _center.y) > unload_radius:
			var node: Node3D = entry["node"]
			node.queue_free()
			to_remove.append(key)
	for key in to_remove:
		chunks.erase(key)

	# queue whatever is missing, nearest first
	_pending.clear()
	var min_z := maxi(0, _center.y - FieldRNG.LOAD_RADIUS)
	var max_z := _center.y + FieldRNG.LOAD_RADIUS
	for cz in range(min_z, max_z + 1):
		for cx in range(_center.x - FieldRNG.LOAD_RADIUS, _center.x + FieldRNG.LOAD_RADIUS + 1):
			if not chunks.has("%d,%d" % [cx, cz]):
				_pending.append(Vector2i(cx, cz))
	_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - _center).length_squared() < (b - _center).length_squared())

	# very first sync: build the whole ring at once so the player never spawns into a void
	if chunks.is_empty():
		_drain(_pending.size())


func _drain(count: int) -> void:
	while count > 0 and not _pending.is_empty():
		var c: Vector2i = _pending.pop_front()
		var key := "%d,%d" % [c.x, c.y]
		if chunks.has(key):
			continue
		if absi(c.x - _center.x) > FieldRNG.LOAD_RADIUS or absi(c.y - _center.y) > FieldRNG.LOAD_RADIUS:
			continue  # player moved on before this one got built
		var plan := FieldRNG.make_chunk_plan(seed_val, c.x, c.y)
		var chunk_node := _build_chunk(plan)
		add_child(chunk_node)
		chunks[key] = {"plan": plan, "node": chunk_node}
		count -= 1


func _build_chunk(plan: Dictionary) -> Node3D:
	var root := Node3D.new()
	var cx: int = plan["cx"]
	var cz: int = plan["cz"]
	root.name = "Chunk_%d_%d" % [cx, cz]

	var area: Rect2 = plan["area"]
	var h := FieldRNG.WALL_HEIGHT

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
			is_lit
		)

	return root
