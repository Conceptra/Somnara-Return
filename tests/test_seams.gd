extends SceneTree


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var inject_axis_flip := args.has("--fail-axis")
	var inject_offset := args.has("--fail-offset")
	var inject_ceiling_step := args.has("--fail-ceiling-step")

	var plans: Dictionary = {}
	for cz in range(0, 20):
		for cx in range(-10, 10):
			plans[Vector2i(cx, cz)] = FieldRNG.make_chunk_plan(FieldRNG.DEFAULT_SEED, cx, cz)

	if inject_axis_flip:
		# Flip cz -> +Z direction on chunk (0, 1) to prove axis-flip detection fails.
		var p1 := (plans[Vector2i(0, 1)] as Dictionary).duplicate(true)
		var old_a := p1["area"] as Rect2
		p1["area"] = Rect2(Vector2(old_a.position.x, FieldRNG.EDGE_Z + 12.0), old_a.size)
		plans[Vector2i(0, 1)] = p1

	if inject_offset:
		# Inject an asymmetric cross-edge opening offset by 0.5 m between (2,2) and (3,2).
		var pa := (plans[Vector2i(2, 2)] as Dictionary).duplicate(true)
		var pb := (plans[Vector2i(3, 2)] as Dictionary).duplicate(true)
		pa["edge_openings"] = {"east": [{"center": -32.0, "width": 2.4}]}
		pb["edge_openings"] = {"west": [{"center": -32.5, "width": 2.4}]}
		plans[Vector2i(2, 2)] = pa
		plans[Vector2i(3, 2)] = pb

	if inject_ceiling_step:
		# Inject an uncovered macro ceiling height difference on border (7,4)<->(8,4).
		var p_hi := (plans[Vector2i(7, 4)] as Dictionary).duplicate(true)
		var p_lo := (plans[Vector2i(8, 4)] as Dictionary).duplicate(true)
		p_hi["ceiling_y"] = 3.85
		p_lo["ceiling_y"] = 2.75
		p_hi["soffits"] = []
		p_lo["soffits"] = []
		plans[Vector2i(7, 4)] = p_hi
		plans[Vector2i(8, 4)] = p_lo

	var res := _run_seam_checks(plans)
	var errors: Array = res["errors"]
	var crossings := int(res["crossings"])
	print("TEST_SEAMS pairs=%d crossings=%d errors=%d" % [
		int(res["pairs"]), crossings, errors.size()
	])
	if FieldRNG.USE_V2 and crossings <= 0 and not inject_axis_flip and not inject_offset:
		errors.append("Stage 2 seam check must verify crossings > 0 (got %d)" % crossings)
	if not errors.is_empty():
		for e in errors.slice(0, 20):
			printerr("  SEAM_ERR: ", e)
		quit(1)
		return

	print("TEST_SEAMS PASS")
	quit(0)


static func _run_seam_checks(plans: Dictionary) -> Dictionary:
	var errors: Array[String] = []

	# Verify coordinate axis convention: cz increases toward -Z.
	var c0 := plans[Vector2i(0, 0)] as Dictionary
	var c1 := plans[Vector2i(0, 1)] as Dictionary
	var a0 := c0["area"] as Rect2
	var a1 := c1["area"] as Rect2
	if not is_equal_approx(a0.end.y, FieldRNG.EDGE_Z):
		errors.append("cz=0 south edge (%f) != EDGE_Z (%f)" % [a0.end.y, FieldRNG.EDGE_Z])
	if not (a1.end.y < a0.end.y and is_equal_approx(a1.end.y, a0.position.y)):
		errors.append("cz axis must increase toward -Z: cz0=%s cz1=%s" % [str(a0), str(a1)])

	var checked_pairs := 0
	var checked_crossings := 0

	for cz in range(0, 20):
		for cx in range(-10, 10):
			var p: Dictionary = plans[Vector2i(cx, cz)]
			var pa := p["area"] as Rect2
			var macro := FieldRNG.macro_cell_of(cx, cz)
			var ceil_p := float(p.get("ceiling_y", FieldRNG.WALL_HEIGHT))
			if FieldRNG.is_macro_adjacent_to_threshold(macro.x, macro.y) and not is_equal_approx(ceil_p, FieldRNG.WALL_HEIGHT):
				errors.append("Macro cell (%d,%d) touching Threshold must have WALL_HEIGHT at chunk (%d,%d)" % [macro.x, macro.y, cx, cz])

			# East neighbor (+X)
			var east_key := Vector2i(cx + 1, cz)
			if plans.has(east_key):
				checked_pairs += 1
				var ep: Dictionary = plans[east_key]
				var ea := ep["area"] as Rect2
				if not is_equal_approx(pa.end.x, ea.position.x):
					errors.append("E/W area seam mismatch at (%d,%d): %f vs %f" % [cx, cz, pa.end.x, ea.position.x])
				var emacro := FieldRNG.macro_cell_of(cx + 1, cz)
				var ceil_e := float(ep.get("ceiling_y", FieldRNG.WALL_HEIGHT))
				if macro == emacro and not is_equal_approx(ceil_p, ceil_e):
					errors.append("Same-cell E/W ceiling step at (%d,%d)<->(%d,%d): %f vs %f" % [cx, cz, cx + 1, cz, ceil_p, ceil_e])
				elif macro != emacro and not is_equal_approx(ceil_p, ceil_e) and not _has_border_cover(p, ep, "east", "west"):
					errors.append("Uncovered E/W cell ceiling step at (%d,%d)<->(%d,%d) (%.2f vs %.2f)" % [cx, cz, cx + 1, cz, ceil_p, ceil_e])
				var cross_info := _check_edge_openings(p, ep, "east", "west")
				checked_crossings += int(cross_info["count"])
				for err in cross_info["errors"]:
					errors.append("E/W seam (%d,%d)<->(%d,%d): %s" % [cx, cz, cx + 1, cz, err])

			# North neighbor (+cz -> more negative Z)
			var north_key := Vector2i(cx, cz + 1)
			if plans.has(north_key):
				checked_pairs += 1
				var np: Dictionary = plans[north_key]
				var na := np["area"] as Rect2
				if not is_equal_approx(pa.position.y, na.end.y):
					errors.append("N/S (-Z) area seam mismatch at (%d,%d): %f vs %f" % [cx, cz, pa.position.y, na.end.y])
				var nmacro := FieldRNG.macro_cell_of(cx, cz + 1)
				var ceil_n := float(np.get("ceiling_y", FieldRNG.WALL_HEIGHT))
				if macro == nmacro and not is_equal_approx(ceil_p, ceil_n):
					errors.append("Same-cell N/S ceiling step at (%d,%d)<->(%d,%d): %f vs %f" % [cx, cz, cx, cz + 1, ceil_p, ceil_n])
				elif macro != nmacro and not is_equal_approx(ceil_p, ceil_n) and not _has_border_cover(p, np, "north", "south"):
					errors.append("Uncovered N/S cell ceiling step at (%d,%d)<->(%d,%d) (%.2f vs %.2f)" % [cx, cz, cx, cz + 1, ceil_p, ceil_n])
				var cross_info := _check_edge_openings(p, np, "north", "south")
				checked_crossings += int(cross_info["count"])
				for err in cross_info["errors"]:
					errors.append("N/S seam (%d,%d)<->(%d,%d): %s" % [cx, cz, cx, cz + 1, err])

	return {"pairs": checked_pairs, "crossings": checked_crossings, "errors": errors}


static func _has_border_cover(a: Dictionary, b: Dictionary, dir_a: String, dir_b: String) -> bool:
	var ceil_a := float(a.get("ceiling_y", FieldRNG.WALL_HEIGHT))
	var ceil_b := float(b.get("ceiling_y", FieldRNG.WALL_HEIGHT))
	var higher := a if ceil_a > ceil_b else b
	var edge_dir := dir_a if ceil_a > ceil_b else dir_b
	var lo_c := minf(ceil_a, ceil_b)
	var hi_c := maxf(ceil_a, ceil_b)
	var area := higher["area"] as Rect2
	var soffits: Array = higher.get("soffits", [])
	for sf: Dictionary in soffits:
		var r := sf["rect"] as Rect2
		var y_lo := float(sf.get("y_low", 99.0))
		var y_hi := float(sf.get("y_high", -99.0))
		if y_lo > lo_c + 0.005 or y_hi < hi_c - 0.005:
			continue
		var touches := false
		var full_span := false
		if edge_dir == "west":
			touches = absf(r.position.x - area.position.x) <= 0.02 and r.size.x >= 0.08
			full_span = r.position.y <= area.position.y + 0.02 and r.end.y >= area.end.y - 0.02
		elif edge_dir == "east":
			touches = absf(r.end.x - area.end.x) <= 0.02 and r.size.x >= 0.08
			full_span = r.position.y <= area.position.y + 0.02 and r.end.y >= area.end.y - 0.02
		elif edge_dir == "north":
			touches = absf(r.position.y - area.position.y) <= 0.02 and r.size.y >= 0.08
			full_span = r.position.x <= area.position.x + 0.02 and r.end.x >= area.end.x - 0.02
		elif edge_dir == "south":
			touches = absf(r.end.y - area.end.y) <= 0.02 and r.size.y >= 0.08
			full_span = r.position.x <= area.position.x + 0.02 and r.end.x >= area.end.x - 0.02
		if touches and full_span:
			return true
	return false


static func _check_edge_openings(a: Dictionary, b: Dictionary, dir_a: String, dir_b: String) -> Dictionary:
	var errs: Array[String] = []
	var map_a: Dictionary = a.get("edge_openings", {})
	var map_b: Dictionary = b.get("edge_openings", {})
	var list_a: Array = map_a.get(dir_a, [])
	var list_b: Array = map_b.get(dir_b, [])

	if list_a.size() != list_b.size():
		errs.append("opening count mismatch (%s=%d vs %s=%d)" % [dir_a, list_a.size(), dir_b, list_b.size()])
		return {"count": max(list_a.size(), list_b.size()), "errors": errs}

	for i in range(list_a.size()):
		var oa: Dictionary = list_a[i]
		var ob: Dictionary = list_b[i]
		if not is_equal_approx(float(oa.get("center", 0.0)), float(ob.get("center", -9999.0))):
			errs.append("opening[%d] center mismatch: %s vs %s" % [i, str(oa.get("center")), str(ob.get("center"))])
		if not is_equal_approx(float(oa.get("width", 0.0)), float(ob.get("width", -9999.0))):
			errs.append("opening[%d] width mismatch: %s vs %s" % [i, str(oa.get("width")), str(ob.get("width"))])
	return {"count": list_a.size(), "errors": errs}
