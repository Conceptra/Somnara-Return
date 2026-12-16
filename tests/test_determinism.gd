extends SceneTree

const TestUtils = preload("res://tests/test_utils.gd")


func _init() -> void:
	var coords: Array[Vector2i] = []
	for cz in range(0, 20):
		for cx in range(-10, 10):
			coords.append(Vector2i(cx, cz))

	# 1. Forward order
	var fwd_map: Dictionary = {}
	for c in coords:
		fwd_map[c] = FieldRNG.make_chunk_plan(FieldRNG.DEFAULT_SEED, c.x, c.y)

	# 2. Reverse order
	var rev_coords := coords.duplicate()
	rev_coords.reverse()
	var rev_map: Dictionary = {}
	for c in rev_coords:
		rev_map[c] = FieldRNG.make_chunk_plan(FieldRNG.DEFAULT_SEED, c.x, c.y)

	# 3. Deterministic pseudo-shuffled order
	var shuf_coords := coords.duplicate()
	var prng := RandomNumberGenerator.new()
	prng.seed = 987654321
	for i in range(shuf_coords.size() - 1, 0, -1):
		var j := prng.randi_range(0, i)
		var tmp: Vector2i = shuf_coords[i]
		shuf_coords[i] = shuf_coords[j]
		shuf_coords[j] = tmp
	var shuf_map: Dictionary = {}
	for c in shuf_coords:
		shuf_map[c] = FieldRNG.make_chunk_plan(FieldRNG.DEFAULT_SEED, c.x, c.y)

	# Reorder each result dictionary into canonical key order before hashing
	var fwd_list: Array[Dictionary] = []
	var rev_list: Array[Dictionary] = []
	var shuf_list: Array[Dictionary] = []
	for c in coords:
		fwd_list.append(fwd_map[c])
		rev_list.append(rev_map[c])
		shuf_list.append(shuf_map[c])

	var h_fwd := TestUtils.hash_plans(fwd_list)
	var h_rev := TestUtils.hash_plans(rev_list)
	var h_shuf := TestUtils.hash_plans(shuf_list)

	# 4. Seed sensitivity: seed 23117 vs seed 1001
	var other_list: Array[Dictionary] = []
	for c in coords:
		other_list.append(FieldRNG.make_chunk_plan(1001, c.x, c.y))
	var h_seed_1001 := TestUtils.hash_plans(other_list)

	print("TEST_DETERMINISM hashes (400 chunks):")
	print("  seed=23117 forward : ", h_fwd)
	print("  seed=23117 reverse : ", h_rev)
	print("  seed=23117 shuffled: ", h_shuf)
	print("  seed=1001  forward : ", h_seed_1001)

	if h_fwd != h_rev or h_fwd != h_shuf:
		printerr("FAIL: Determinism hash mismatch!")
		quit(1)
		return
	if h_fwd == h_seed_1001:
		printerr("FAIL: Seed sensitivity check failed (seed 23117 == seed 1001)!")
		quit(1)
		return

	print("TEST_DETERMINISM PASS")
	quit(0)
