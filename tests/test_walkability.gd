extends SceneTree

const GRID_STEP := 0.5
const MIN_CX := -10
const MAX_CX := 9
const MIN_CZ := 0
const MAX_CZ := 19
const SEEDS := [23117, 1001, 4242, 77777, 99999]


func _init() -> void:
	for seed_val: int in SEEDS:
		if not _check_seed(seed_val):
			quit(1)
			return
	print("TEST_WALKABILITY PASS")
	quit(0)


func _check_seed(seed_val: int) -> bool:
	var min_x := float(MIN_CX) * FieldRNG.CELL_SIZE - FieldRNG.HALF_CHUNK
	var max_z := FieldRNG.EDGE_Z
	var cols := int(round((float(MAX_CX - MIN_CX + 1) * FieldRNG.CELL_SIZE) / GRID_STEP))
	var rows := int(round((float(MAX_CZ - MIN_CZ + 1) * FieldRNG.CELL_SIZE) / GRID_STEP))

	var all_blockers: Array[Rect2] = []
	var maze_plans: Array[Dictionary] = []
	for cz in range(MIN_CZ, MAX_CZ + 1):
		for cx in range(MIN_CX, MAX_CX + 1):
			var plan := FieldRNG.make_chunk_plan(seed_val, cx, cz)
			if str(plan.get("spatial_regime", "")) == "MAZE":
				maze_plans.append(plan)
			var area: Rect2 = plan["area"]
			for box: Rect2 in plan["obstacles"]:
				all_blockers.append(box)
			if cz == 0 and not bool(plan["threshold"]):
				all_blockers.append(FieldRNG.make_bounds(area.position.x, FieldRNG.EDGE_Z - 0.145, area.end.x, FieldRNG.EDGE_Z))
			for col_box: Variant in plan.get("columns", []):
				if col_box is Rect2:
					all_blockers.append(col_box as Rect2)
			for slot: Variant in plan.get("slots", []):
				if slot is Dictionary and float((slot as Dictionary).get("y_low", 99.0)) <= 2.1:
					var r: Variant = (slot as Dictionary).get("rect", null)
					if r is Rect2:
						all_blockers.append(r as Rect2)
			for soffit: Variant in plan.get("soffits", []):
				if soffit is Dictionary and float((soffit as Dictionary).get("y_low", 99.0)) < 2.1:
					var sr: Variant = (soffit as Dictionary).get("rect", null)
					if sr is Rect2:
						all_blockers.append(sr as Rect2)
			for odd: Dictionary in plan.get("oddities", []):
				if odd.has("collision_rects"):
					for collider_rect: Rect2 in odd.get("collision_rects", []):
						all_blockers.append(collider_rect)
				elif bool(odd.get("has_collider", true)) and odd.get("rect", null) is Rect2:
					all_blockers.append(odd["rect"] as Rect2)

	var res_base := _flood_fill_pass(all_blockers, min_x, max_z, cols, rows, FieldRNG.PLAYER_RADIUS + 0.02)
	print("TEST_WALKABILITY seed=%d (clearance=0.42m) grid=%dx%d obstacles=%d open=%d reachable=%d unreachable=%d" % [
		seed_val, cols, rows, all_blockers.size(), res_base["open"], res_base["reachable"], res_base["unreachable"]
	])

	var res_mid := _flood_fill_pass(all_blockers, min_x, max_z, cols, rows, 0.45)
	print("TEST_WALKABILITY_09 seed=%d (clearance=0.90m) open=%d reachable=%d unreachable=%d" % [
		seed_val, res_mid["open"], res_mid["reachable"], res_mid["unreachable"]
	])

	var res_wide := _flood_fill_pass(all_blockers, min_x, max_z, cols, rows, 0.60)
	print("TEST_WALKABILITY_12 seed=%d (clearance=1.20m) open=%d reachable=%d unreachable=%d (informational)" % [
		seed_val, res_wide["open"], res_wide["reachable"], res_wide["unreachable"]
	])

	var maze_errs := _check_maze_chunks(maze_plans)
	print("TEST_MAZE_CHUNKS seed=%d checked=%d errors=%d" % [seed_val, maze_plans.size(), maze_errs.size()])
	for me in maze_errs.slice(0, 10):
		printerr("  MAZE_ERR: ", me)

	if int(res_base["unreachable"]) > 0 or bool(res_base["start_blocked"]):
		printerr("FAIL: Walkability failed at clearance=0.42m! unreachable=%d start_blocked=%s" % [
			res_base["unreachable"], str(res_base["start_blocked"])
		])
		return false
	if FieldRNG.USE_V2 and (int(res_mid["unreachable"]) > 0 or bool(res_mid["start_blocked"])):
		printerr("FAIL: Walkability failed at clearance=0.90m! unreachable=%d start_blocked=%s" % [
			res_mid["unreachable"], str(res_mid["start_blocked"])
		])
		return false
	if not maze_errs.is_empty():
		printerr("FAIL: Maze interior/border reachability check failed!")
		return false
	return true


static func _check_maze_chunks(maze_plans: Array[Dictionary]) -> Array[String]:
	var errs: Array[String] = []
	for p in maze_plans:
		var area: Rect2 = p["area"]
		var cx := int(p["cx"])
		var cz := int(p["cz"])
		var eo: Dictionary = p.get("edge_openings", {})
		var openings: Array[Vector2] = []
		for dir_k in ["west", "east", "north", "south"]:
			for o: Dictionary in eo.get(dir_k, []):
				var c := float(o["center"])
				if dir_k == "west":
					openings.append(Vector2(area.position.x + 0.5, c))
				elif dir_k == "east":
					openings.append(Vector2(area.end.x - 0.5, c))
				elif dir_k == "north":
					openings.append(Vector2(c, area.position.y + 0.5))
				else:
					openings.append(Vector2(c, area.end.y - 0.5))
		if openings.is_empty():
			errs.append("Maze chunk (%d,%d) has 0 border openings" % [cx, cz])
			continue

		var obs: Array[Rect2] = []
		for b: Rect2 in p["obstacles"]:
			obs.append(b)
		var step := 0.25
		var n := 48
		var margin := 0.30 # 0.60m clearance resolution inside 12m chunk
		var grid := PackedByteArray()
		grid.resize(n * n)
		grid.fill(0)
		for b in obs:
			var ix0 := clampi(int(floor((b.position.x - margin - area.position.x) / step)), 0, n - 1)
			var ix1 := clampi(int(floor((b.end.x + margin - area.position.x) / step)), 0, n - 1)
			var iz0 := clampi(int(floor((b.position.y - margin - area.position.y) / step)), 0, n - 1)
			var iz1 := clampi(int(floor((b.end.y + margin - area.position.y) / step)), 0, n - 1)
			for gz in range(iz0, iz1 + 1):
				for gx in range(ix0, ix1 + 1):
					grid[gz * n + gx] = 1

		var open_cnt := 0
		var seed_idx := -1
		for i in range(n * n):
			if grid[i] == 0:
				open_cnt += 1
				if seed_idx == -1:
					seed_idx = i
		if seed_idx == -1:
			errs.append("Maze chunk (%d,%d) has no open space" % [cx, cz])
			continue

		var vis := PackedByteArray()
		vis.resize(n * n)
		vis.fill(0)
		var q := PackedInt32Array()
		q.resize(n * n)
		var h := 0
		var t := 0
		vis[seed_idx] = 1
		q[t] = seed_idx
		t += 1
		while h < t:
			var cur := q[h]; h += 1
			var gx := cur % n; var gz := cur / n
			for nb: int in [
				cur - 1 if gx > 0 else -1,
				cur + 1 if gx + 1 < n else -1,
				cur - n if gz > 0 else -1,
				cur + n if gz + 1 < n else -1,
			]:
				if nb >= 0 and grid[nb] == 0 and vis[nb] == 0:
					vis[nb] = 1; q[t] = nb; t += 1
		if t != open_cnt:
			errs.append("Maze chunk (%d,%d) open cells not mutually reachable (%d/%d)" % [cx, cz, t, open_cnt])
			continue
		for op in openings:
			var ox := clampi(int(floor((op.x - area.position.x) / step)), 0, n - 1)
			var oz := clampi(int(floor((op.y - area.position.y) / step)), 0, n - 1)
			if vis[oz * n + ox] == 0:
				errs.append("Maze chunk (%d,%d) cannot reach border opening at %s" % [cx, cz, str(op)])
	return errs


static func _flood_fill_pass(blockers: Array[Rect2], min_x: float, max_z: float, cols: int, rows: int, margin: float) -> Dictionary:
	var grid := PackedByteArray()
	grid.resize(cols * rows)
	grid.fill(0)

	for b in blockers:
		var ix0 := clampi(int(ceil((b.position.x - margin - min_x) / GRID_STEP - 0.5)), 0, cols - 1)
		var ix1 := clampi(int(floor((b.end.x + margin - min_x) / GRID_STEP - 0.5)), 0, cols - 1)
		var iz0 := clampi(int(ceil((max_z - (b.end.y + margin)) / GRID_STEP - 0.5)), 0, rows - 1)
		var iz1 := clampi(int(floor((max_z - (b.position.y - margin)) / GRID_STEP - 0.5)), 0, rows - 1)
		for gz in range(iz0, iz1 + 1):
			var wz := max_z - (float(gz) + 0.5) * GRID_STEP
			for gx in range(ix0, ix1 + 1):
				var wx := min_x + (float(gx) + 0.5) * GRID_STEP
				if FieldRNG.overlaps_circle(b, wx, wz, margin):
					grid[gz * cols + gx] = 1

	var start_x := clampi(int(round((0.0 - min_x) / GRID_STEP)), 0, cols - 1)
	var start_z := clampi(int(round((max_z - (FieldRNG.EDGE_Z - 1.5)) / GRID_STEP)), 0, rows - 1)
	var open_count := 0
	for v in grid:
		if v == 0:
			open_count += 1

	if grid[start_z * cols + start_x] != 0:
		return {"open": open_count, "reachable": 0, "unreachable": open_count, "start_blocked": true}

	var visited := PackedByteArray()
	visited.resize(cols * rows)
	visited.fill(0)

	var queue := PackedInt32Array()
	queue.resize(cols * rows)
	var head := 0
	var tail := 0
	var start_idx := start_z * cols + start_x
	visited[start_idx] = 1
	queue[tail] = start_idx
	tail += 1

	while head < tail:
		var cur := queue[head]
		head += 1
		var gx := cur % cols
		var gz := cur / cols

		if gx > 0:
			var ni := cur - 1
			if grid[ni] == 0 and visited[ni] == 0:
				visited[ni] = 1
				queue[tail] = ni
				tail += 1
		if gx + 1 < cols:
			var ni := cur + 1
			if grid[ni] == 0 and visited[ni] == 0:
				visited[ni] = 1
				queue[tail] = ni
				tail += 1
		if gz > 0:
			var ni := cur - cols
			if grid[ni] == 0 and visited[ni] == 0:
				visited[ni] = 1
				queue[tail] = ni
				tail += 1
		if gz + 1 < rows:
			var ni := cur + cols
			if grid[ni] == 0 and visited[ni] == 0:
				visited[ni] = 1
				queue[tail] = ni
				tail += 1

	return {"open": open_count, "reachable": tail, "unreachable": open_count - tail, "start_blocked": false}
