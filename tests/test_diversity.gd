extends SceneTree

const SEEDS := [23117, 1001, 4242, 77777, 99999]
const MIN_STAGE1_7X7_SIGNATURES := 35.62


func _init() -> void:
	var window_sig_sum := 0.0
	var window_count := 0
	var oddity_errors: Array[String] = []
	var oddity_total := 0

	for seed_val: int in SEEDS:
		var sigs: Dictionary = {}
		var seed_plans: Array[Dictionary] = []
		for cz in range(0, 20):
			for cx in range(-10, 10):
				var p := FieldRNG.make_chunk_plan(seed_val, cx, cz)
				sigs[Vector2i(cx, cz)] = _layout_signature(p)
				seed_plans.append(p)
		var oddity_result := _report_oddities(seed_val, seed_plans)
		oddity_total += int(oddity_result["total"])
		oddity_errors.append_array(oddity_result["errors"])

		for wz in range(3, 17):
			for wx in range(-7, 7):
				var uniq := {}
				for dz in range(-3, 4):
					for dx in range(-3, 4):
						uniq[sigs[Vector2i(wx + dx, wz + dz)]] = true
				window_sig_sum += float(uniq.size())
				window_count += 1

	var avg_sig := window_sig_sum / float(window_count)
	print("TEST_DIVERSITY avg_7x7_signatures=%.2f (min_required=%.2f across %d windows)" % [
		avg_sig, MIN_STAGE1_7X7_SIGNATURES, window_count
	])

	if avg_sig < MIN_STAGE1_7X7_SIGNATURES:
		printerr("FAIL: Distinct 7x7 layout signatures dropped below Stage 1 baseline (%.2f < %.2f)" % [
			avg_sig, MIN_STAGE1_7X7_SIGNATURES
		])
		quit(1)
		return
	if not oddity_errors.is_empty():
		for error in oddity_errors:
			printerr("ODDITY_ERR: ", error)
		quit(1)
		return
	print("TEST_ODDITY_SAMPLE chunks=2000 total=%d" % oddity_total)

	print("TEST_DIVERSITY PASS")
	quit(0)


static func _report_oddities(seed_val: int, plans: Array[Dictionary]) -> Dictionary:
	var types := {"lone_chair": 0, "wrong_scale_doorway": 0, "carpet_wear_dead_end": 0}
	var errors: Array[String] = []
	var positions: Array[Vector2i] = []
	var description: PackedStringArray = []
	var eligible := 0
	var gate_selected := 0
	var empty_run := 0
	var max_empty_run := 0
	for plan in plans:
		var coordinate := Vector2i(int(plan["cx"]), int(plan["cz"]))
		var valid_chunk := not bool(plan["threshold"]) and str(plan.get("spatial_regime", "")) != "MAZE"
		if valid_chunk:
			eligible += 1
			if FieldRNG.hash_ints(seed_val, FieldRNG.CH_V2_ODDITY, coordinate.x, coordinate.y).next_float() < 0.02:
				gate_selected += 1
		var oddities: Array = plan.get("oddities", [])
		if oddities.is_empty():
			empty_run += 1
			max_empty_run = maxi(max_empty_run, empty_run)
			continue
		empty_run = 0
		if not valid_chunk:
			errors.append("seed=%d forbidden oddity at %s" % [seed_val, coordinate])
		if oddities.size() > 1:
			errors.append("seed=%d multiple oddities at %s" % [seed_val, coordinate])
		positions.append(coordinate)
		for odd: Dictionary in oddities:
			var kind := str(odd.get("kind", ""))
			if not types.has(kind):
				errors.append("seed=%d unknown oddity %s at %s" % [seed_val, kind, coordinate])
				continue
			types[kind] = int(types[kind]) + 1
			description.append("%s:%s" % [coordinate, kind])
			_validate_oddity(plan, odd, errors)
	var adjacent: PackedStringArray = []
	var nearby: PackedStringArray = []
	for i in range(positions.size()):
		for j in range(i + 1, positions.size()):
			var delta := positions[i] - positions[j]
			var distance := maxi(absi(delta.x), absi(delta.y))
			if distance == 1:
				adjacent.append("%s/%s" % [positions[i], positions[j]])
			if distance <= 2:
				nearby.append("%s/%s" % [positions[i], positions[j]])
	print("TEST_ODDITIES seed=%d chunks=%d eligible=%d hash_selected=%d total=%d chair=%d doorway=%d carpet=%d rate=%.3f%%" % [
		seed_val, plans.size(), eligible, gate_selected, positions.size(), types["lone_chair"], types["wrong_scale_doorway"],
		types["carpet_wear_dead_end"], 100.0 * float(positions.size()) / maxf(1.0, float(eligible))
	])
	print("  locations=", "; ".join(description))
	print("  adjacent8_pairs=%d %s nearby2_pairs=%d %s longest_empty_scan=%d" % [
		adjacent.size(), "; ".join(adjacent), nearby.size(), "; ".join(nearby), max_empty_run
	])
	# The report describes the sample. It imposes no minimum, maximum gap, or cluster requirement.
	return {"total": positions.size(), "errors": errors}


static func _validate_oddity(plan: Dictionary, odd: Dictionary, errors: Array[String]) -> void:
	var area := plan["area"] as Rect2
	var kind := str(odd["kind"])
	var colliders: Array = odd.get("collision_rects", [])
	for rect: Rect2 in colliders:
		if rect.size.x <= 0.0 or rect.size.y <= 0.0 or not area.encloses(rect):
			errors.append("Invalid collider %s for %s at (%s,%s)" % [rect, kind, plan["cx"], plan["cz"]])
	if kind == "lone_chair":
		if not ["OPEN", "VISTA"].has(str(plan.get("spatial_regime", ""))):
			errors.append("Chair outside OPEN/VISTA")
		if colliders.size() != 1 or not bool(odd.get("has_collider", false)):
			errors.append("Chair needs its matching collider")
	elif kind == "wrong_scale_doorway":
		var jambs: Array = odd.get("jambs", [])
		var opening: Rect2 = odd.get("opening_rect", Rect2())
		var lintel: Rect2 = odd.get("lintel_rect", Rect2())
		var low := float(odd.get("lintel_y_low", 0.0))
		if jambs.size() != 2 or opening.size.x <= 0.0 or lintel.size.x <= 0.0:
			errors.append("Doorway needs two jambs, opening and lintel")
		if low < 2.10 and not colliders.has(opening):
			errors.append("Low doorway lintel missing from standing-height blockers")
		if low >= 2.10 and colliders.has(opening):
			errors.append("Tall doorway opening is incorrectly blocked")
		for wall: Rect2 in plan["obstacles"]:
			if wall.intersects(opening.grow(-0.01)):
				errors.append("Doorway opening was not cut out of its wall")
	elif kind == "carpet_wear_dead_end":
		if bool(odd.get("has_collider", true)) or not colliders.is_empty():
			errors.append("Carpet wear must not obstruct the floor")
		var runner: Rect2 = odd.get("rect", Rect2())
		var wall: Rect2 = odd.get("wall_rect", Rect2())
		if runner.size.x <= 0.0 or runner.size.y <= 0.0 or not runner.grow(0.015).intersects(wall):
			errors.append("Carpet runner does not end against its wall")


static func _layout_signature(plan: Dictionary) -> String:
	var area: Rect2 = plan["area"]
	var center := area.position + area.size * 0.5
	var parts: PackedStringArray = [str(plan["profile"])]
	for b: Rect2 in plan["obstacles"]:
		parts.append("r(%.2f,%.2f,%.2f,%.2f)" % [
			b.position.x - center.x,
			b.position.y - center.y,
			b.size.x,
			b.size.y,
		])
	var muts: Array = plan.get("mutations", [])
	if not muts.is_empty():
		parts.append("m=" + ",".join(PackedStringArray(muts)))
	return "|".join(parts)
