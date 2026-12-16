extends SceneTree

const MAX_DELTA_WALL_DENSITY := 0.25
const MAX_DELTA_LAMP_SPACING := 0.30
const MAX_DELTA_HUM_PITCH := 0.007
const MAX_DELTA_CARPET_TONE := 0.026


func _init() -> void:
	var errors: Array[String] = []
	var plans: Dictionary = {}
	for cz in range(0, 20):
		for cx in range(-10, 10):
			plans[Vector2i(cx, cz)] = FieldRNG.make_chunk_plan(FieldRNG.DEFAULT_SEED, cx, cz)

	var max_dw := 0.0
	var max_dl := 0.0
	var max_dp := 0.0
	var max_dc := 0.0
	var pairs_checked := 0
	var cell_ceilings: Dictionary = {}

	for cz in range(0, 20):
		for cx in range(-10, 10):
			var p: Dictionary = plans[Vector2i(cx, cz)]
			var macro := FieldRNG.macro_cell_of(cx, cz)
			var ceil_y := float(p.get("ceiling_y", FieldRNG.WALL_HEIGHT))

			if FieldRNG.is_macro_adjacent_to_threshold(macro.x, macro.y):
				if not is_equal_approx(ceil_y, FieldRNG.WALL_HEIGHT):
					errors.append("Threshold-adjacent macro (%d,%d) chunk (%d,%d) ceiling_y=%f != WALL_HEIGHT" % [
						macro.x, macro.y, cx, cz, ceil_y
					])

			if cell_ceilings.has(macro):
				if not is_equal_approx(float(cell_ceilings[macro]), ceil_y):
					errors.append("Macro cell (%d,%d) ceiling_y not constant: %f vs %f" % [
						macro.x, macro.y, float(cell_ceilings[macro]), ceil_y
					])
			else:
				cell_ceilings[macro] = ceil_y

			if bool(p["threshold"]):
				continue

			for n_coord: Vector2i in [Vector2i(cx + 1, cz), Vector2i(cx, cz + 1)]:
				if not plans.has(n_coord):
					continue
				var np: Dictionary = plans[n_coord]
				if bool(np["threshold"]):
					continue
				pairs_checked += 1

				max_dw = maxf(max_dw, absf(float(p.get("wall_density", 0.5)) - float(np.get("wall_density", 0.5))))
				max_dl = maxf(max_dl, absf(float(p.get("lamp_spacing", 0.5)) - float(np.get("lamp_spacing", 0.5))))
				max_dp = maxf(max_dp, absf(float(p.get("hum_pitch", 1.0)) - float(np.get("hum_pitch", 1.0))))
				var ca := p.get("carpet_tone", Color.WHITE) as Color
				var cb := np.get("carpet_tone", Color.WHITE) as Color
				var dc := maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b)))
				max_dc = maxf(max_dc, dc)

	var wl_inv := 1.0 / maxf(0.1, FieldRNG.drift_wavelength_scale)
	var th_w := MAX_DELTA_WALL_DENSITY * wl_inv
	var th_l := MAX_DELTA_LAMP_SPACING * wl_inv
	var th_p := MAX_DELTA_HUM_PITCH * wl_inv
	var th_c := MAX_DELTA_CARPET_TONE * wl_inv

	print("TEST_CONTINUITY pairs=%d macro_cells=%d (wl_scale=%.2f)" % [pairs_checked, cell_ceilings.size(), FieldRNG.drift_wavelength_scale])
	print("  wall_density max_delta=%.5f (threshold=%.5f)" % [max_dw, th_w])
	print("  lamp_spacing max_delta=%.5f (threshold=%.5f)" % [max_dl, th_l])
	print("  hum_pitch    max_delta=%.5f (threshold=%.5f)" % [max_dp, th_p])
	print("  carpet_tone  max_delta=%.5f (threshold=%.5f)" % [max_dc, th_c])

	if max_dw > th_w:
		errors.append("wall_density jump %f > %f" % [max_dw, th_w])
	if max_dl > th_l:
		errors.append("lamp_spacing jump %f > %f" % [max_dl, th_l])
	if max_dp > th_p:
		errors.append("hum_pitch jump %f > %f" % [max_dp, th_p])
	if max_dc > th_c:
		errors.append("carpet_tone jump %f > %f" % [max_dc, th_c])

	if not errors.is_empty():
		for e in errors:
			printerr("  CONT_ERR: ", e)
		quit(1)
		return

	print("TEST_CONTINUITY PASS")
	quit(0)
