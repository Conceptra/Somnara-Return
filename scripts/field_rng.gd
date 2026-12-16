class_name FieldRNG
extends RefCounted

## Deterministic 32-bit mulberry32 PRNG and chunk planner matching Somnara Den - Return Desk.html.

const CELL_SIZE := 12.0
const HALF_CHUNK := 6.0
const LOAD_RADIUS := 3
const EDGE_Z := -3.2
const DEN_HALF_X := 3.15
const DEN_SOUTH := 3.20
const WALL_HEIGHT := 3.30
const PLAYER_RADIUS := 0.19
const DOOR_HALF := 0.72
const NOTE_POSITION := Vector2(1.77, -2.62)
const DEFAULT_SEED := 23117

const USE_V2 := true
const MACRO_CHUNKS := 4
const MUTATE_BORDER_BAND := 0.90

# Runtime-configurable generation dials (synced from FieldStreamer @export vars)
static var mutation_rate := 0.78
static var echo_chance := 0.16
static var remove_bias := 0.20
static var open_region_cap := 2
static var tight_region_cap := 4
static var drift_wavelength_scale := 0.5
static var contrast_bias := 0.30
static var braid := 0.15
static var maze_pitch := 2.0
static var weight_vista := 0.05
static var weight_open := 0.14
static var weight_normal := 0.35
static var weight_tight := 0.34
static var weight_maze := 0.12

const CHANNEL_SHAPE := 0xD35A2D97
const CHANNEL_LIGHT := 0xA0758CED
const CHANNEL_REGIME := 0x517CC1B7
const CHANNEL_REGION := 0x6C8E9CF5
const CHANNEL_TRIM := 0x9E3779B9

# Dedicated V2 hash channels (100+ range; never collide with v1 chunk channels)
const CH_V2_DRIFT := 101
const CH_V2_CELL_CEIL := 102
const CH_V2_EDGE_OPEN := 103
const CH_V2_CELL_ARCH := 104
const CH_V2_ODDITY := 131
const CH_V2_MUTATE := 106
const CH_V2_ECHO := 107
const CH_V2_RUN := 108
const CH_V2_SPATIAL_REGIME := 109
const CH_V2_MAZE_EDGE := 110
const CH_V2_MAZE_GRID := 111
const CH_V2_CAP_PRIO := 112
const CH_V2_CONNECT := 113
const CH_V2_STAGE3B := 114

const PROFILES := [
	{
		"id": "I_divider",
		"pillars": false,
		"segs": [[-0.22, 0.0, 0.22, 0.0]],
	},
	{
		"id": "L_corner",
		"pillars": false,
		"segs": [[-0.24, -0.06, 0.12, -0.06], [0.12, -0.06, 0.12, 0.24]],
	},
	{
		"id": "T_junction",
		"pillars": false,
		"segs": [[-0.22, -0.10, 0.22, -0.10], [0.0, -0.10, 0.0, 0.22]],
	},
	{
		"id": "U_pocket",
		"pillars": false,
		"segs": [[-0.22, -0.20, -0.22, 0.16], [-0.22, 0.16, 0.22, 0.16], [0.22, 0.16, 0.22, -0.20]],
	},
	{
		"id": "Z_stagger",
		"pillars": false,
		"segs": [[-0.26, -0.14, 0.02, -0.14], [0.0, -0.14, 0.0, 0.14], [-0.02, 0.14, 0.26, 0.14]],
	},
	{
		"id": "pillared",
		"pillars": true,
		"segs": [],
	},
	{
		"id": "open",
		"pillars": false,
		"segs": [],
	},
]


class Mulberry32:
	var a: int

	func _init(seed_val: int) -> void:
		a = seed_val & 0xFFFFFFFF

	func next_float() -> float:
		a = (a + 0x6D2B79F5) & 0xFFFFFFFF
		var t := FieldRNG.imul32(a ^ (a >> 15), 1 | a)
		t = (t + FieldRNG.imul32(t ^ (t >> 7), 61 | t)) ^ t
		t = (t ^ (t >> 14)) & 0xFFFFFFFF
		return float(t) / 4294967296.0


static func imul32(a: int, b: int) -> int:
	var ua := a & 0xFFFFFFFF
	var ub := b & 0xFFFFFFFF
	var a_lo := ua & 0xFFFF
	var a_hi := (ua >> 16) & 0xFFFF
	var b_lo := ub & 0xFFFF
	var b_hi := (ub >> 16) & 0xFFFF
	var lo := a_lo * b_lo
	var mid := ((a_hi * b_lo + a_lo * b_hi) & 0xFFFF) << 16
	return (lo + mid) & 0xFFFFFFFF


static func chunk_random(seed_val: int, cx: int, cz: int, channel: int) -> Mulberry32:
	var h := (seed_val & 0xFFFFFFFF) ^ (channel & 0xFFFFFFFF)
	h = h ^ imul32(cx, 0x9E3779B1) ^ imul32(cz, 0x85EBCA77)
	h &= 0xFFFFFFFF
	h = imul32(h ^ (h >> 16), 0x7FEB352D)
	h = imul32(h ^ (h >> 15), 0x846CA68B)
	h = (h ^ (h >> 16)) & 0xFFFFFFFF
	return Mulberry32.new(h)


static func hash_ints(seed_val: int, channel: int, a: int, b: int = 0, c: int = 0, d: int = 0) -> Mulberry32:
	var h := (seed_val & 0xFFFFFFFF) ^ imul32(channel, 0x9E3779B1)
	for v: int in [a, b, c, d]:
		h = (h ^ (v & 0xFFFFFFFF)) & 0xFFFFFFFF
		h = imul32(h ^ (h >> 16), 0x7FEB352D)
		h = imul32(h ^ (h >> 15), 0x846CA68B)
	h = (h ^ (h >> 16)) & 0xFFFFFFFF
	return Mulberry32.new(h)


static func macro_cell_of(cx: int, cz: int) -> Vector2i:
	return Vector2i(floori(float(cx) / float(MACRO_CHUNKS)), floori(float(cz) / float(MACRO_CHUNKS)))


static func is_macro_adjacent_to_threshold(mx: int, mz: int) -> bool:
	return absi(mx) <= 1 and absi(mz) <= 1


static func sample_drift_field(seed_val: int, fx: float, fz: float, wavelength_chunks: float, param_id: int) -> float:
	var sx := fx / wavelength_chunks
	var sz := fz / wavelength_chunks
	var x0 := floori(sx)
	var z0 := floori(sz)
	var tx := sx - float(x0)
	var tz := sz - float(z0)
	var ux := tx * tx * (3.0 - 2.0 * tx)
	var uz := tz * tz * (3.0 - 2.0 * tz)

	var v00 := hash_ints(seed_val, CH_V2_DRIFT, x0, z0, param_id).next_float()
	var v10 := hash_ints(seed_val, CH_V2_DRIFT, x0 + 1, z0, param_id).next_float()
	var v01 := hash_ints(seed_val, CH_V2_DRIFT, x0, z0 + 1, param_id).next_float()
	var v11 := hash_ints(seed_val, CH_V2_DRIFT, x0 + 1, z0 + 1, param_id).next_float()
	return lerpf(lerpf(v00, v10, ux), lerpf(v01, v11, ux), uz)


static func coordinates(x: float, z: float) -> Vector2i:
	var cx := floori((x + HALF_CHUNK) / CELL_SIZE)
	var cz := maxi(0, floori((EDGE_Z - z) / CELL_SIZE))
	return Vector2i(cx, cz)


static func overlaps_circle(box: Rect2, x: float, z: float, radius: float) -> bool:
	var clamped_x := clampf(x, box.position.x, box.end.x)
	var clamped_z := clampf(z, box.position.y, box.end.y)
	var dx := x - clamped_x
	var dz := z - clamped_z
	return dx * dx + dz * dz < radius * radius


static func make_bounds(min_x: float, min_z: float, max_x: float, max_z: float) -> Rect2:
	return Rect2(Vector2(min_x, min_z), Vector2(max_x - min_x, max_z - min_z))


static func make_chunk_plan(seed_val: int, cx: int, cz: int) -> Dictionary:
	if USE_V2:
		return make_chunk_plan_v2(seed_val, cx, cz)
	return make_chunk_plan_v1(seed_val, cx, cz)


static func make_chunk_plan_v1(seed_val: int, cx: int, cz: int) -> Dictionary:
	var center_x := float(cx) * CELL_SIZE
	var center_z := EDGE_Z - (float(cz) + 0.5) * CELL_SIZE
	var area := make_bounds(
		center_x - HALF_CHUNK,
		center_z - HALF_CHUNK,
		center_x + HALF_CHUNK,
		center_z + HALF_CHUNK
	)

	var shape := chunk_random(seed_val, cx, cz, CHANNEL_SHAPE)
	var light := chunk_random(seed_val, cx, cz, CHANNEL_LIGHT)
	var threshold := (cx == 0 and cz == 0)

	var profile: Dictionary
	if threshold:
		profile = PROFILES[PROFILES.size() - 1]
	else:
		var idx := int(floor(shape.next_float() * float(PROFILES.size())))
		profile = PROFILES[idx]

	var rotation := int(floor(shape.next_float() * 4.0))
	var half := 0.105 + shape.next_float() * 0.055
	var offset_x := float(int(floor(shape.next_float() * 3.0)) - 1) * 0.6
	var offset_z := float(int(floor(shape.next_float() * 3.0)) - 1) * 0.6

	var angles := [
		Vector2(1.0, 0.0),
		Vector2(0.0, 1.0),
		Vector2(-1.0, 0.0),
		Vector2(0.0, -1.0),
	]
	var rot_vec: Vector2 = angles[rotation]
	var cos_a := rot_vec.x
	var sin_a := rot_vec.y

	var place := func(lx: float, lz: float) -> Vector2:
		return Vector2(
			center_x + offset_x + (lx * cos_a - lz * sin_a) * 16.2,
			center_z + offset_z + (lx * sin_a + lz * cos_a) * 16.2
		)

	var obstacles: Array[Rect2] = []
	for seg in profile["segs"]:
		var a: Vector2 = place.call(float(seg[0]), float(seg[1]))
		var b: Vector2 = place.call(float(seg[2]), float(seg[3]))
		obstacles.append(make_bounds(
			minf(a.x, b.x) - half,
			minf(a.y, b.y) - half,
			maxf(a.x, b.x) + half,
			maxf(a.y, b.y) + half
		))

	if bool(profile["pillars"]):
		var pillar_coords := [
			Vector2(-0.155, -0.135),
			Vector2(0.155, -0.135),
			Vector2(-0.155, 0.135),
			Vector2(0.155, 0.135),
		]
		for pc: Vector2 in pillar_coords:
			var p: Vector2 = place.call(pc.x, pc.y)
			obstacles.append(make_bounds(p.x - 0.27, p.y - 0.27, p.x + 0.27, p.y + 0.27))

	if threshold:
		obstacles.append(make_bounds(-4.43, center_z + 0.45, -1.24, center_z + 0.70))
		obstacles.append(make_bounds(1.88, center_z - 1.86, 4.55, center_z - 1.61))

	var grid: Array[Vector2]
	if threshold:
		grid = [
			Vector2(0.0, 3.9),
			Vector2(0.0, 0.3),
			Vector2(0.0, -3.3),
			Vector2(-3.6, 0.3),
			Vector2(3.6, -0.9),
		]
	else:
		grid = [
			Vector2(-3.6, 3.9), Vector2(0.0, 3.9), Vector2(3.6, 3.9),
			Vector2(-3.6, 0.3), Vector2(0.0, 0.3), Vector2(3.6, 0.3),
			Vector2(-3.6, -3.3), Vector2(0.0, -3.3), Vector2(3.6, -3.3),
		]

	var lamps: Array[Dictionary] = []
	var row_orientation := threshold or (light.next_float() < 0.67)
	var lighting := 0.67 + light.next_float() * 0.51

	# Deterministic lighting regime: ~65% dim/sparse, ~25% dark/unlit, ~10% bright pockets.
	var regime := "dim"
	if not threshold:
		var reg_x := floori(float(cx) / 2.0)
		var reg_z := floori(float(cz) / 2.0)
		var region_rng := chunk_random(seed_val, reg_x, reg_z, CHANNEL_REGION)
		var chunk_reg_rng := chunk_random(seed_val, cx, cz, CHANNEL_REGIME)
		var region_roll := region_rng.next_float()
		var chunk_roll := chunk_reg_rng.next_float()
		var mix_roll := chunk_reg_rng.next_float()
		var roll := region_roll if mix_roll < 0.70 else chunk_roll
		if roll < 0.25:
			regime = "dark"
		elif roll >= 0.90:
			regime = "bright"
		else:
			regime = "dim"

	var lit_count := 0
	for gp: Vector2 in grid:
		var keep_roll := light.next_float()
		var power_roll := light.next_float()
		var lamp_x := center_x + gp.x
		var lamp_z := center_z + gp.y
		var blocked := false
		for box in obstacles:
			if overlaps_circle(box, lamp_x, lamp_z, 0.79):
				blocked = true
				break
		if blocked:
			continue

		if threshold:
			# Quietly lit threshold hall with 3 spaced fixtures and 2 unlit outer panels.
			var is_thresh_lit := (gp.x == 0.0 and gp.y >= 0.0) or (gp.x == 3.6)
			lamps.append({
				"x": lamp_x,
				"z": lamp_z,
				"long_z": row_orientation,
				"lit": is_thresh_lit,
				"power": 0.72 * (0.88 + power_roll * 0.22) if is_thresh_lit else 0.0,
				"color": Color(1.0, 0.89, 0.62),
			})
		elif regime == "dark":
			if keep_roll < 0.45:
				lamps.append({
					"x": lamp_x,
					"z": lamp_z,
					"long_z": row_orientation,
					"lit": false,
					"power": 0.0,
					"color": Color(1.0, 0.88, 0.58),
				})
		elif regime == "bright":
			if keep_roll < 0.84:
				lamps.append({
					"x": lamp_x,
					"z": lamp_z,
					"long_z": row_orientation,
					"lit": true,
					"power": lighting * (0.95 + power_roll * 0.35),
					"color": Color(1.0, 0.89, 0.58),
				})
		else:
			# Dim regime (~65%): sparse lit fixtures (max 3) plus occasional unlit ceiling panels.
			if keep_roll < 0.34 and lit_count < 3:
				lit_count += 1
				lamps.append({
					"x": lamp_x,
					"z": lamp_z,
					"long_z": row_orientation,
					"lit": true,
					"power": 0.62 * (0.85 + power_roll * 0.28),
					"color": Color(1.0, 0.87, 0.56),
				})
			elif keep_roll < 0.52:
				lamps.append({
					"x": lamp_x,
					"z": lamp_z,
					"long_z": row_orientation,
					"lit": false,
					"power": 0.0,
					"color": Color(1.0, 0.87, 0.56),
				})

	if lamps.is_empty():
		lamps.append({
			"x": center_x - 4.8,
			"z": center_z + 4.5,
			"long_z": true,
			"lit": regime != "dark",
			"power": 0.58 if regime != "dark" else 0.0,
			"color": Color(1.0, 0.87, 0.56),
		})

	# Deterministic baseboard mix: ~55% dark-wood baseboard chunks, ~45% flush plain chunks
	var has_baseboard := true
	if not threshold:
		var trim_reg_rng := chunk_random(seed_val, floori(float(cx) / 2.0), floori(float(cz) / 2.0), CHANNEL_TRIM)
		var trim_chunk_rng := chunk_random(seed_val, cx, cz, CHANNEL_TRIM ^ 0x13579BDF)
		var trim_roll := trim_reg_rng.next_float() if trim_chunk_rng.next_float() < 0.72 else trim_chunk_rng.next_float()
		has_baseboard = trim_roll < 0.55

	return {
		"cx": cx,
		"cz": cz,
		"profile": profile["id"],
		"threshold": threshold,
		"regime": regime,
		"has_baseboard": has_baseboard,
		"area": area,
		"obstacles": obstacles,
		"lamps": lamps,
	}


static func make_chunk_plan_v2(seed_val: int, cx: int, cz: int) -> Dictionary:
	# Protect Threshold chunk (0, 0) untouched except optional Stage 1/3A metadata defaults.
	if cx == 0 and cz == 0:
		var thresh := make_chunk_plan_v1(seed_val, cx, cz)
		thresh["ceiling_y"] = WALL_HEIGHT
		thresh["wall_density"] = 0.5
		thresh["lamp_spacing"] = 0.5
		thresh["hum_pitch"] = 1.0
		thresh["carpet_tone"] = Color(1.0, 1.0, 1.0)
		thresh["spatial_regime"] = "NORMAL"
		thresh["cap_status"] = "threshold_lock"
		thresh["soffits"] = []
		thresh["columns"] = []
		thresh["slots"] = []
		thresh["oddities"] = []
		return thresh

	var center_x := float(cx) * CELL_SIZE
	var center_z := EDGE_Z - (float(cz) + 0.5) * CELL_SIZE
	var area := make_bounds(
		center_x - HALF_CHUNK,
		center_z - HALF_CHUNK,
		center_x + HALF_CHUNK,
		center_z + HALF_CHUNK
	)

	# Continuous smooth drift fields (wavelengths scaled by drift_wavelength_scale, default 0.5).
	var wl_scale := maxf(0.1, drift_wavelength_scale)
	var wall_density := clampf(sample_drift_field(seed_val, float(cx), float(cz), 6.0 * wl_scale, 1), 0.0, 1.0)
	var lamp_spacing := clampf(sample_drift_field(seed_val, float(cx), float(cz), 5.0 * wl_scale, 2), 0.0, 1.0)
	var hum_pitch := lerpf(0.985, 1.015, sample_drift_field(seed_val, float(cx), float(cz), 7.0 * wl_scale, 3))
	var tone_shift := sample_drift_field(seed_val, float(cx), float(cz), 6.5 * wl_scale, 4) * 2.0 - 1.0
	var carpet_tone := Color(1.0 + tone_shift * 0.055, 1.0 + tone_shift * 0.025, 1.0 - tone_shift * 0.045)

	# Stage 3B: Per-macro-cell ceiling_y (3.30 m on all cells touching Threshold; biased lower in tight/maze macro cells)
	var _macro := macro_cell_of(cx, cz)
	var ceiling_y := macro_ceiling_y(seed_val, _macro.x, _macro.y)

	var reg_info := spatial_regime_info(seed_val, cx, cz)
	var spatial_regime: String = str(reg_info["regime"])
	var cap_status: String = str(reg_info["cap_status"])
	var w_sr := spatial_regime_at(seed_val, cx - 1, cz)
	var e_sr := spatial_regime_at(seed_val, cx + 1, cz)
	var n_sr := spatial_regime_at(seed_val, cx, cz + 1)
	var s_sr := spatial_regime_at(seed_val, cx, cz - 1) if cz > 0 else "EDGE"

	var grid_n := 6 if absf(maze_pitch - 2.0) < 0.25 else 8

	# Stage 2: World-space parametric corridor runs per 4x4 macro cell (48m x 48m), clipped per chunk.
	var macro_data := _get_macro_runs(seed_val, _macro.x, _macro.y)
	var run_walls: Array[Rect2] = []
	var run_clear_lanes: Array[Rect2] = []
	var edge_openings: Dictionary = {"west": [], "east": [], "south": [], "north": []}

	if spatial_regime != "MAZE":
		for w: Rect2 in macro_data["walls"]:
			var clipped := w.intersection(area)
			if clipped.size.x >= 0.14 and clipped.size.y >= 0.14:
				run_walls.append(clipped)

		var lx := cx - _macro.x * MACRO_CHUNKS
		var lz := cz - _macro.y * MACRO_CHUNKS
		for lane: Rect2 in macro_data["lanes"]:
			var lclip := lane.intersection(area)
			if lclip.size.x > 0.05 and lclip.size.y > 0.05:
				run_clear_lanes.append(lclip)
				if lclip.size.x >= 0.25 and lclip.size.y >= 0.25:
					if absf(lclip.position.x - area.position.x) < 0.01 and (lane.position.x <= area.position.x - 0.25 or lx == 0):
						_append_unique_opening(edge_openings["west"], lclip.position.y + lclip.size.y * 0.5, lclip.size.y)
					if absf(lclip.end.x - area.end.x) < 0.01 and (lane.end.x >= area.end.x + 0.25 or lx == MACRO_CHUNKS - 1):
						_append_unique_opening(edge_openings["east"], lclip.position.y + lclip.size.y * 0.5, lclip.size.y)
					if absf(lclip.position.y - area.position.y) < 0.01 and (lane.position.y <= area.position.y - 0.25 or lz == MACRO_CHUNKS - 1):
						_append_unique_opening(edge_openings["north"], lclip.position.x + lclip.size.x * 0.5, lclip.size.x)
					if absf(lclip.end.y - area.end.y) < 0.01 and (lane.end.y >= area.end.y + 0.25 or lz == 0):
						_append_unique_opening(edge_openings["south"], lclip.position.x + lclip.size.x * 0.5, lclip.size.x)

	# Synchronize any border shared with a MAZE chunk cleanly via shared maze portals + portal entry collars
	var portal_collars: Array[Rect2] = []
	if spatial_regime == "MAZE" or w_sr == "MAZE":
		var wo := _maze_edge_openings_world(seed_val, 0, cx - 1, cz, grid_n, area)
		edge_openings["west"] = wo
		if spatial_regime != "MAZE":
			for o: Dictionary in wo:
				var c := float(o["center"])
				var hw := float(o["width"]) * 0.5 + 0.25
				portal_collars.append(make_bounds(area.position.x - 0.2, c - hw, area.position.x + 1.45, c + hw))
	if spatial_regime == "MAZE" or e_sr == "MAZE":
		var eo := _maze_edge_openings_world(seed_val, 0, cx, cz, grid_n, area)
		edge_openings["east"] = eo
		if spatial_regime != "MAZE":
			for o: Dictionary in eo:
				var c := float(o["center"])
				var hw := float(o["width"]) * 0.5 + 0.25
				portal_collars.append(make_bounds(area.end.x - 1.45, c - hw, area.end.x + 0.2, c + hw))
	if spatial_regime == "MAZE" or n_sr == "MAZE":
		var no := _maze_edge_openings_world(seed_val, 1, cx, cz, grid_n, area)
		edge_openings["north"] = no
		if spatial_regime != "MAZE":
			for o: Dictionary in no:
				var c := float(o["center"])
				var hw := float(o["width"]) * 0.5 + 0.25
				portal_collars.append(make_bounds(c - hw, area.position.y - 0.2, c + hw, area.position.y + 1.45))
	if cz > 0 and (spatial_regime == "MAZE" or s_sr == "MAZE"):
		var so := _maze_edge_openings_world(seed_val, 1, cx, cz - 1, grid_n, area)
		edge_openings["south"] = so
		if spatial_regime != "MAZE":
			for o: Dictionary in so:
				var c := float(o["center"])
				var hw := float(o["width"]) * 0.5 + 0.25
				portal_collars.append(make_bounds(c - hw, area.end.y - 1.45, c + hw, area.end.y + 0.2))

	# A maze owns a solid boundary outside its portals. Leave room to turn
	# around the tips of perpendicular runs, even between two maze edges.
	if spatial_regime != "MAZE":
		run_walls = _clear_run_ends(run_walls, area, w_sr == "MAZE", e_sr == "MAZE",
			n_sr == "MAZE", s_sr == "MAZE")

	# Never report openings on cz=0 south border (EDGE_Z) or into Threshold chunk (0,0) when Threshold doesn't match
	if cz == 0:
		edge_openings["south"] = []
	if cx == -1 and cz == 0 and spatial_regime != "MAZE":
		edge_openings["east"] = []
	if cx == 1 and cz == 0 and spatial_regime != "MAZE":
		edge_openings["west"] = []
	if cx == 0 and cz == 1 and spatial_regime != "MAZE":
		edge_openings["south"] = []

	for dir_key: String in edge_openings.keys():
		var arr: Array = edge_openings[dir_key]
		if arr.size() > 1:
			arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return float(a["center"]) < float(b["center"])
			)

	var light := hash_ints(seed_val, CH_V2_CELL_CEIL, cx, cz)
	var profile_id := "open"
	var obstacles: Array[Rect2] = []
	var mut_ops: Array[String] = []

	var tight_lane_horiz := false
	var tight_lane_spacing := 2.0
	if spatial_regime == "MAZE":
		obstacles = _build_maze_chunk(seed_val, cx, cz, area, grid_n, w_sr, e_sr, n_sr, s_sr)
		profile_id = "maze_%d" % grid_n
	elif spatial_regime == "TIGHT":
		var tight_res := _build_tight_chunk(seed_val, cx, cz, area, run_walls, run_clear_lanes, portal_collars)
		obstacles = tight_res["obstacles"]
		profile_id = str(tight_res["profile_id"])
		tight_lane_horiz = bool(tight_res["horiz"])
		tight_lane_spacing = float(tight_res["spacing"])
		# Lighter, gap-preserving mutation in TIGHT (mirror only inside _build_tight_chunk perimeter; never stretch across doorways)
		var tmut := hash_ints(seed_val, CH_V2_MUTATE + 3, cx, cz)
		if tmut.next_float() < mutation_rate * 0.25 and not obstacles.is_empty():
			var m_obs: Array[Rect2] = obstacles.duplicate()
			var flip_c := area.position + area.size * 0.5
			if tmut.next_float() < 0.5:
				for i in range(m_obs.size()):
					var r := m_obs[i]
					if area.grow(-MUTATE_BORDER_BAND).encloses(r):
						m_obs[i] = make_bounds(2.0 * flip_c.x - r.end.x, r.position.y, 2.0 * flip_c.x - r.position.x, r.end.y)
				mut_ops.append("mirror_x")
			else:
				for i in range(m_obs.size()):
					var r := m_obs[i]
					if area.grow(-MUTATE_BORDER_BAND).encloses(r):
						m_obs[i] = make_bounds(r.position.x, 2.0 * flip_c.y - r.end.y, r.end.x, 2.0 * flip_c.y - r.position.y)
				mut_ops.append("mirror_z")
			if _chunk_clearance_ok_tol(m_obs, area, 0.52, cz == 0):
				obstacles = m_obs
	elif spatial_regime == "VISTA":
		profile_id = "vista"
		# Expansive sightlines: keep only border-safe wide run walls if present, carved clear of portals
		obstacles = run_walls.duplicate()
		for pc in portal_collars:
			obstacles = _subtract_rect_from_list(obstacles, pc)
		if not run_walls.is_empty():
			profile_id = "vista+run"
	elif spatial_regime == "OPEN":
		var open_rng := hash_ints(seed_val, CH_V2_CELL_ARCH, cx, cz)
		if open_rng.next_float() < 0.42:
			profile_id = "pillared"
			for pc_rel: Vector2 in [Vector2(-3.2, -3.2), Vector2(3.2, -3.2), Vector2(-3.2, 3.2), Vector2(3.2, 3.2)]:
				var p := Vector2(center_x + pc_rel.x, center_z + pc_rel.y)
				obstacles.append(make_bounds(p.x - 0.27, p.y - 0.27, p.x + 0.27, p.y + 0.27))
		else:
			profile_id = "open"
		if not run_walls.is_empty() or not run_clear_lanes.is_empty():
			var kept: Array[Rect2] = []
			for ob in obstacles:
				var ok := true
				for rw in run_walls:
					if ob.intersects(rw.grow(1.25)):
						ok = false; break
				if ok:
					for cl in run_clear_lanes:
						if ob.intersects(cl.grow(0.45)):
							ok = false; break
				if ok:
					kept.append(ob)
			obstacles = kept
		var comb_open: Array[Rect2] = run_walls.duplicate()
		for pc in portal_collars:
			comb_open = _subtract_rect_from_list(comb_open, pc)
		comb_open.append_array(obstacles)
		obstacles = comb_open
		if not run_walls.is_empty():
			profile_id = "%s+run" % profile_id
	else:
		# NORMAL regime: Stage 2 + Stage 1.5 behavior
		var base_res := _build_base_profile(seed_val, cx, cz, wall_density)
		profile_id = str(base_res["profile_id"])
		obstacles = base_res["obstacles"]

		var echo_rng := hash_ints(seed_val, CH_V2_ECHO, cx, cz)
		if echo_rng.next_float() < echo_chance:
			var dx := int(floor(echo_rng.next_float() * 13.0)) - 6
			var dz := int(floor(echo_rng.next_float() * 13.0)) - 6
			if dx == 0 and dz == 0:
				dx = 1
			var sx := cx + dx
			var sz := maxi(0, cz + dz)
			if sx != 0 or sz != 0:
				var src_density := clampf(sample_drift_field(seed_val, float(sx), float(sz), 6.0 * wl_scale, 1), 0.0, 1.0)
				var src_base := _build_base_profile(seed_val, sx, sz, src_density)
				var src_obs: Array[Rect2] = src_base["obstacles"]
				if not src_obs.is_empty():
					var src_area: Rect2 = src_base["area"]
					var src_center := src_area.position + src_area.size * 0.5
					var flip_x := echo_rng.next_float() < 0.65
					var flip_z := echo_rng.next_float() < 0.65
					var safe_interior := area.grow(-MUTATE_BORDER_BAND)
					var echoed: Array[Rect2] = []
					for b in src_obs:
						var rel_min := b.position - src_center
						var rel_max := b.end - src_center
						var nx0 := -rel_max.x if flip_x else rel_min.x
						var nx1 := -rel_min.x if flip_x else rel_max.x
						var nz0 := -rel_max.y if flip_z else rel_min.y
						var nz1 := -rel_min.y if flip_z else rel_max.y
						var eb := make_bounds(center_x + nx0, center_z + nz0, center_x + nx1, center_z + nz1)
						if safe_interior.encloses(eb):
							echoed.append(eb)
					if not echoed.is_empty() and _chunk_clearance_ok(echoed, area):
						obstacles = echoed
						profile_id = str(src_base["profile_id"])
						mut_ops.append("echo(%d,%d)" % [dx, sz - cz])

		if not run_walls.is_empty() or not run_clear_lanes.is_empty():
			var filtered_interior: Array[Rect2] = []
			for ob in obstacles:
				var keep := true
				for rw in run_walls:
					if ob.intersects(rw.grow(1.30)):
						keep = false
						break
				if keep:
					for cl in run_clear_lanes:
						if ob.intersects(cl.grow(0.45)):
							keep = false
							break
				if keep:
					filtered_interior.append(ob)
			obstacles = filtered_interior

		var clean_runs := run_walls.duplicate()
		for pc in portal_collars:
			clean_runs = _subtract_rect_from_list(clean_runs, pc)
		var mut_res := _mutate_obstacles_with_log(obstacles, area, seed_val, cx, cz)
		obstacles = mut_res["obstacles"]
		for op_name: String in mut_res["ops"]:
			mut_ops.append(op_name)
		var merged_normal := clean_runs.duplicate()
		merged_normal.append_array(obstacles)
		obstacles = merged_normal
		if not run_walls.is_empty():
			profile_id = "%s+run" % profile_id

	# Stage 3A.5: Connect isolated floating wall blocks into continuous bays, spines & corner enclosures
	if spatial_regime == "NORMAL" or spatial_regime == "OPEN":
		obstacles = _connect_floating_walls(obstacles, area, seed_val, cx, cz, run_clear_lanes, portal_collars, spatial_regime)

	# Carve any remaining obstacle overlap out of adjacent MAZE portal entry collars (for non-MAZE chunks)
	if spatial_regime != "MAZE" and not portal_collars.is_empty():
		for pc in portal_collars:
			obstacles = _subtract_rect_from_list(obstacles, pc)

	# Stage 3B: Border step fascia soffits + interior soffits, columns, and sightline slots
	var stage3b := _build_stage3b_interruptions(
		seed_val, cx, cz, _macro, area, ceiling_y, spatial_regime,
		obstacles, run_walls, run_clear_lanes, portal_collars
	)
	obstacles = stage3b["obstacles"]
	var soffits: Array[Dictionary] = stage3b["soffits"]
	var columns: Array[Rect2] = stage3b["columns"]
	var slots: Array[Dictionary] = stage3b["slots"]
	var stage4 := _build_oddities(seed_val, cx, cz, area, ceiling_y, spatial_regime,
		obstacles, columns, slots, soffits, run_clear_lanes, portal_collars)
	obstacles = stage4["obstacles"]
	var oddities: Array[Dictionary] = stage4["oddities"]

	var lamp_blockers: Array[Rect2] = obstacles.duplicate()
	lamp_blockers.append_array(columns)
	for sl: Dictionary in slots:
		var sr: Rect2 = sl["rect"]
		lamp_blockers.append(sr)
	for sf: Dictionary in soffits:
		if float(sf["y_low"]) < ceiling_y - 0.12:
			var sfr: Rect2 = sf["rect"]
			lamp_blockers.append(sfr)

	var grid: Array[Vector2] = [
		Vector2(-3.6, 3.9), Vector2(0.0, 3.9), Vector2(3.6, 3.9),
		Vector2(-3.6, 0.3), Vector2(0.0, 0.3), Vector2(3.6, 0.3),
		Vector2(-3.6, -3.3), Vector2(0.0, -3.3), Vector2(3.6, -3.3),
	]

	var lamps: Array[Dictionary] = []
	var row_orientation := light.next_float() < 0.67
	var lighting := 0.67 + light.next_float() * 0.51

	# Deterministic lighting regime using v1 channels unchanged
	var reg_x := floori(float(cx) / 2.0)
	var reg_z := floori(float(cz) / 2.0)
	var region_rng := chunk_random(seed_val, reg_x, reg_z, CHANNEL_REGION)
	var chunk_reg_rng := chunk_random(seed_val, cx, cz, CHANNEL_REGIME)
	var roll := region_rng.next_float() if chunk_reg_rng.next_float() < 0.70 else chunk_reg_rng.next_float()
	var regime := "dim"
	if roll < 0.25:
		regime = "dark"
	elif roll >= 0.90:
		regime = "bright"

	# Continuous lamp_spacing drift modulates keep density smoothly (0.65..1.25x around base keep rate).
	var spacing_density := lerpf(1.25, 0.62, lamp_spacing)
	var lit_count := 0

	if spatial_regime == "MAZE" or spatial_regime == "TIGHT":
		# Corridor-aware fixture placement: centerline/cell-center candidates every ~3-4m, oriented along corridor, exact fixture footprint exclusion
		var candidates: Array[Dictionary] = []
		if spatial_regime == "MAZE":
			var pitch := CELL_SIZE / float(grid_n)
			var cells_picks := [
				Vector2i(1, 1), Vector2i(3, 1), Vector2i(5, 1),
				Vector2i(0, 3), Vector2i(2, 3), Vector2i(4, 3),
				Vector2i(1, 5), Vector2i(3, 5), Vector2i(5, 5),
			] if grid_n == 6 else [
				Vector2i(1, 1), Vector2i(4, 1), Vector2i(6, 1),
				Vector2i(2, 4), Vector2i(5, 4),
				Vector2i(1, 6), Vector2i(4, 6), Vector2i(6, 6),
			]
			for cidx: Vector2i in cells_picks:
				var lx_p := area.position.x + (float(cidx.x) + 0.5) * pitch
				var lz_p := area.end.y - (float(cidx.y) + 0.5) * pitch
				var ns_clear := not _point_hits_obs(obstacles, lx_p, lz_p - 0.65, 0.20) and not _point_hits_obs(obstacles, lx_p, lz_p + 0.65, 0.20)
				var ew_clear := not _point_hits_obs(obstacles, lx_p - 0.65, lz_p, 0.20) and not _point_hits_obs(obstacles, lx_p + 0.65, lz_p, 0.20)
				var corr_long_z := ns_clear if (ns_clear != ew_clear) else row_orientation
				candidates.append({"x": lx_p, "z": lz_p, "long_z": corr_long_z})
		else:
			var lane_offs := [-tight_lane_spacing, 0.0, tight_lane_spacing]
			var axis_steps := [-3.2, 0.0, 3.2]
			for loff: float in lane_offs:
				for astep: float in axis_steps:
					var lx_p := center_x + (astep if tight_lane_horiz else loff)
					var lz_p := center_z + (loff if tight_lane_horiz else astep)
					if area.grow(-0.6).has_point(Vector2(lx_p, lz_p)):
						candidates.append({"x": lx_p, "z": lz_p, "long_z": not tight_lane_horiz})

		for cand: Dictionary in candidates:
			var keep_roll := light.next_float()
			var power_roll := light.next_float()
			var lamp_x := float(cand["x"])
			var lamp_z := float(cand["z"])
			var cand_long_z := bool(cand["long_z"])
			# Exclude only against actual rotated troffer footprint (0.58 m x 0.28 m + 0.04 m margin)
			var hx := 0.17 if cand_long_z else 0.32
			var hz := 0.32 if cand_long_z else 0.17
			var fx_box := make_bounds(lamp_x - hx, lamp_z - hz, lamp_x + hx, lamp_z + hz)
			var blocked := false
			for box in lamp_blockers:
				if box.intersects(fx_box):
					blocked = true
					break
			if blocked:
				continue

			if regime == "dark":
				if keep_roll < 0.45 * spacing_density:
					lamps.append({"x": lamp_x, "z": lamp_z, "long_z": cand_long_z, "lit": false, "power": 0.0, "color": Color(1.0, 0.88, 0.58)})
			elif regime == "bright":
				if keep_roll < minf(0.86, 0.68 * spacing_density) and lit_count < 5:
					lit_count += 1
					lamps.append({"x": lamp_x, "z": lamp_z, "long_z": cand_long_z, "lit": true, "power": lighting * (0.90 + power_roll * 0.30), "color": Color(1.0, 0.89, 0.58)})
			else:
				if keep_roll < clampf(0.46 * spacing_density, 0.28, 0.56) and lit_count < 3:
					lit_count += 1
					lamps.append({"x": lamp_x, "z": lamp_z, "long_z": cand_long_z, "lit": true, "power": 0.60 * (0.85 + power_roll * 0.26), "color": Color(1.0, 0.87, 0.56)})
				elif keep_roll < 0.68:
					lamps.append({"x": lamp_x, "z": lamp_z, "long_z": cand_long_z, "lit": false, "power": 0.0, "color": Color(1.0, 0.87, 0.56)})
	else:
		for gp: Vector2 in grid:
			var keep_roll := light.next_float()
			var power_roll := light.next_float()
			var lamp_x := center_x + gp.x
			var lamp_z := center_z + gp.y
			var blocked := false
			for box in lamp_blockers:
				if overlaps_circle(box, lamp_x, lamp_z, 0.79):
					blocked = true
					break
			if blocked:
				continue

			if regime == "dark":
				if keep_roll < 0.45 * spacing_density:
					lamps.append({
						"x": lamp_x,
						"z": lamp_z,
						"long_z": row_orientation,
						"lit": false,
						"power": 0.0,
						"color": Color(1.0, 0.88, 0.58),
					})
			elif regime == "bright":
				if keep_roll < minf(0.88, 0.80 * spacing_density):
					lamps.append({
						"x": lamp_x,
						"z": lamp_z,
						"long_z": row_orientation,
						"lit": true,
						"power": lighting * (0.95 + power_roll * 0.35),
						"color": Color(1.0, 0.89, 0.58),
					})
			else:
				if keep_roll < clampf(0.34 * spacing_density, 0.18, 0.42) and lit_count < 3:
					lit_count += 1
					lamps.append({
						"x": lamp_x,
						"z": lamp_z,
						"long_z": row_orientation,
						"lit": true,
						"power": 0.62 * (0.85 + power_roll * 0.28),
						"color": Color(1.0, 0.87, 0.56),
					})
				elif keep_roll < 0.52:
					lamps.append({
						"x": lamp_x,
						"z": lamp_z,
						"long_z": row_orientation,
						"lit": false,
						"power": 0.0,
						"color": Color(1.0, 0.87, 0.56),
					})

	if lamps.is_empty():
		var fb_x := center_x - (CELL_SIZE / float(grid_n) * 0.5 if spatial_regime == "MAZE" else 4.8)
		var fb_z := center_z + (CELL_SIZE / float(grid_n) * 0.5 if spatial_regime == "MAZE" else 4.5)
		lamps.append({
			"x": fb_x,
			"z": fb_z,
			"long_z": true,
			"lit": regime != "dark",
			"power": 0.58 if regime != "dark" else 0.0,
			"color": Color(1.0, 0.87, 0.56),
		})

	var trim_reg_rng := chunk_random(seed_val, floori(float(cx) / 2.0), floori(float(cz) / 2.0), CHANNEL_TRIM)
	var trim_chunk_rng := chunk_random(seed_val, cx, cz, CHANNEL_TRIM ^ 0x13579BDF)
	var trim_roll := trim_reg_rng.next_float() if trim_chunk_rng.next_float() < 0.72 else trim_chunk_rng.next_float()
	var has_baseboard := trim_roll < 0.55

	return {
		"cx": cx,
		"cz": cz,
		"profile": profile_id,
		"threshold": false,
		"regime": regime,
		"spatial_regime": spatial_regime,
		"cap_status": cap_status,
		"has_baseboard": has_baseboard,
		"area": area,
		"obstacles": obstacles,
		"lamps": lamps,
		"ceiling_y": ceiling_y,
		"wall_density": wall_density,
		"lamp_spacing": lamp_spacing,
		"hum_pitch": hum_pitch,
		"carpet_tone": carpet_tone,
		"mutations": mut_ops,
		"edge_openings": edge_openings,
		"soffits": soffits,
		"columns": columns,
		"slots": slots,
		"oddities": oddities,
	}


static func _oddity_floor_blockers(obstacles: Array[Rect2], columns: Array[Rect2], slots: Array[Dictionary]) -> Array[Rect2]:
	var blockers: Array[Rect2] = obstacles.duplicate()
	blockers.append_array(columns)
	for slot: Dictionary in slots:
		if float(slot["y_low"]) <= 2.10:
			blockers.append(slot["rect"] as Rect2)
	return blockers


static func _oddity_clear(rect: Rect2, blockers: Array[Rect2], margin: float) -> bool:
	for blocker: Rect2 in blockers:
		if rect.grow(margin).intersects(blocker):
			return false
	return true


static func _oddity_chair(
	rng: Mulberry32, area: Rect2, blockers: Array[Rect2], reserved: Array[Rect2],
	spatial_regime: String, cz: int
) -> Dictionary:
	if spatial_regime != "OPEN" and spatial_regime != "VISTA":
		return {}
	var center := area.get_center()
	var start := int(rng.next_float() * 25.0)
	var quarter_turn := int(rng.next_float() * 4.0)
	for attempt in range(25):
		var index := (start + attempt) % 25
		var point := center + Vector2(float(index % 5 - 2), float(index / 5 - 2)) * 1.65
		var hx := 0.235 if quarter_turn % 2 == 0 else 0.2225
		var hz := 0.2225 if quarter_turn % 2 == 0 else 0.235
		var footprint := make_bounds(point.x - hx, point.y - hz, point.x + hx, point.y + hz)
		if not area.grow(-1.45).encloses(footprint):
			continue
		if not _oddity_clear(footprint, blockers, 1.45) or not _oddity_clear(footprint, reserved, 0.20):
			continue
		var candidate: Array[Rect2] = blockers.duplicate()
		candidate.append(footprint)
		if not _chunk_clearance_ok_tol(candidate, area, 0.45, cz == 0):
			continue
		if not _chunk_clearance_ok_tol(candidate, area, 0.21, cz == 0):
			continue
		return {
			"kind": "lone_chair", "x": point.x, "z": point.y,
			"yaw": float(quarter_turn) * PI * 0.5, "rect": footprint,
			"has_collider": true, "collision_rects": [footprint],
		}
	return {}


static func _oddity_door(
	rng: Mulberry32, area: Rect2, ceiling_y: float, obstacles: Array[Rect2],
	other_blockers: Array[Rect2], reserved: Array[Rect2], soffits: Array[Dictionary], cz: int
) -> Dictionary:
	if obstacles.is_empty():
		return {}
	var start := int(rng.next_float() * float(obstacles.size()))
	var narrow := rng.next_float() < 0.5
	var sx := 0.62 if narrow else 1.15
	var sy := 1.28 if narrow else 0.72
	var half_outer := 0.786 * sx
	var half_inner := 0.688 * sx
	var lintel_y := 2.128 * sy
	if 2.22 * sy > ceiling_y - 0.05:
		return {}
	for attempt in range(obstacles.size()):
		var index := (start + attempt) % obstacles.size()
		var wall := obstacles[index]
		var along_x := wall.size.x >= wall.size.y
		var length := maxf(wall.size.x, wall.size.y)
		var thickness := minf(wall.size.x, wall.size.y)
		if length < half_outer * 2.0 + 0.75 or thickness > 0.48:
			continue
		var point := wall.get_center()
		var opening := make_bounds(point.x - half_inner, wall.position.y, point.x + half_inner, wall.end.y) if along_x else make_bounds(wall.position.x, point.y - half_inner, wall.end.x, point.y + half_inner)
		var cut := make_bounds(point.x - half_outer, wall.position.y, point.x + half_outer, wall.end.y) if along_x else make_bounds(wall.position.x, point.y - half_outer, wall.end.x, point.y + half_outer)
		if not area.grow(-1.05).encloses(cut):
			continue
		if not _oddity_clear(cut, reserved, 0.05):
			continue
		var others: Array[Rect2] = other_blockers.duplicate()
		for oi in range(obstacles.size()):
			if oi != index:
				others.append(obstacles[oi])
		var side_a := opening.grow(0.0)
		var side_b := opening.grow(0.0)
		if along_x:
			side_a = make_bounds(cut.position.x, wall.position.y - 1.10, cut.end.x, wall.position.y)
			side_b = make_bounds(cut.position.x, wall.end.y, cut.end.x, wall.end.y + 1.10)
		else:
			side_a = make_bounds(wall.position.x - 1.10, cut.position.y, wall.position.x, cut.end.y)
			side_b = make_bounds(wall.end.x, cut.position.y, wall.end.x + 1.10, cut.end.y)
		if not _oddity_clear(side_a, others, 0.16) or not _oddity_clear(side_b, others, 0.16):
			continue
		var header_clear := true
		for soffit: Dictionary in soffits:
			if (soffit["rect"] as Rect2).intersects(cut) and float(soffit["y_low"]) < 2.22 * sy:
				header_clear = false
				break
		if not header_clear:
			continue
		var jambs: Array[Rect2] = []
		if along_x:
			jambs.append(make_bounds(cut.position.x, wall.position.y, opening.position.x, wall.end.y))
			jambs.append(make_bounds(opening.end.x, wall.position.y, cut.end.x, wall.end.y))
		else:
			jambs.append(make_bounds(wall.position.x, cut.position.y, wall.end.x, opening.position.y))
			jambs.append(make_bounds(wall.position.x, opening.end.y, wall.end.x, cut.end.y))
		var revised: Array[Rect2] = _subtract_rect_from_list(obstacles, cut)
		var floor_projection: Array[Rect2] = jambs.duplicate()
		if lintel_y < 2.10:
			floor_projection.append(opening)
		# Each projected jamb and any low lintel stays inside the original wall.
		# Floor blockers are only removed. Clear floor on both faces ensures the
		# newly opened passage joins existing floor rather than exposing a pocket.
		return {
			"oddity": {
				"kind": "wrong_scale_doorway", "x": point.x, "z": point.y,
				"yaw": 0.0 if along_x else PI * 0.5,
				"width_scale": sx, "height_scale": sy, "depth_scale": thickness / 0.344,
				"opening_rect": opening, "jambs": jambs,
				"lintel_rect": cut, "lintel_y_low": lintel_y, "lintel_y_high": ceiling_y,
				"has_collider": true, "collision_rects": floor_projection,
			},
			"obstacles": revised,
		}
	return {}


static func _oddity_wear(rng: Mulberry32, area: Rect2, obstacles: Array[Rect2], other_blockers: Array[Rect2]) -> Dictionary:
	if obstacles.is_empty():
		return {}
	var start := int(rng.next_float() * float(obstacles.size()))
	var preferred_side := -1.0 if rng.next_float() < 0.5 else 1.0
	for attempt in range(obstacles.size()):
		var index := (start + attempt) % obstacles.size()
		var wall := obstacles[index]
		var along_x := wall.size.x >= wall.size.y
		if maxf(wall.size.x, wall.size.y) < 1.4:
			continue
		var others: Array[Rect2] = other_blockers.duplicate()
		for oi in range(obstacles.size()):
			if oi != index:
				others.append(obstacles[oi])
		var center := wall.get_center()
		for side: float in [preferred_side, -preferred_side]:
			var strip: Rect2
			if along_x:
				var end_z := wall.position.y if side < 0.0 else wall.end.y
				strip = make_bounds(center.x - 0.36, minf(end_z, end_z + side * 2.7), center.x + 0.36, maxf(end_z, end_z + side * 2.7))
			else:
				var end_x := wall.position.x if side < 0.0 else wall.end.x
				strip = make_bounds(minf(end_x, end_x + side * 2.7), center.y - 0.36, maxf(end_x, end_x + side * 2.7), center.y + 0.36)
			if area.grow(-0.70).encloses(strip) and _oddity_clear(strip, others, 0.45):
				return {"kind": "carpet_wear_dead_end", "rect": strip, "wall_rect": wall,
					"has_collider": false, "collision_rects": []}
	return {}


static func _build_oddities(
	seed_val: int, cx: int, cz: int, area: Rect2, ceiling_y: float, spatial_regime: String,
	obstacles: Array[Rect2], columns: Array[Rect2], slots: Array[Dictionary], soffits: Array[Dictionary],
	run_clear_lanes: Array[Rect2], portal_collars: Array[Rect2]
) -> Dictionary:
	var oddities: Array[Dictionary] = []
	var result := {"obstacles": obstacles, "oddities": oddities}
	if spatial_regime == "MAZE":
		return result
	var rng := hash_ints(seed_val, CH_V2_ODDITY, cx, cz)
	# A chunk has one independent 2% draw. There is no neighbor query, spacing,
	# cooldown, density correction or replacement draw for a missed occurrence.
	if rng.next_float() >= 0.02:
		return result
	var blockers := _oddity_floor_blockers(obstacles, columns, slots)
	var other_blockers := _oddity_floor_blockers([], columns, slots)
	var reserved: Array[Rect2] = run_clear_lanes.duplicate()
	reserved.append_array(portal_collars)
	var candidates: Array[Dictionary] = []
	var chair := _oddity_chair(rng, area, blockers, reserved, spatial_regime, cz)
	if not chair.is_empty():
		candidates.append({"oddity": chair, "obstacles": obstacles})
	var door := _oddity_door(rng, area, ceiling_y, obstacles, other_blockers, reserved, soffits, cz)
	if not door.is_empty():
		candidates.append(door)
	var wear := _oddity_wear(rng, area, obstacles, other_blockers)
	if not wear.is_empty():
		candidates.append({"oddity": wear, "obstacles": obstacles})
	if not candidates.is_empty():
		var chosen := candidates[int(rng.next_float() * float(candidates.size()))]
		oddities.append(chosen["oddity"] as Dictionary)
		result["obstacles"] = chosen["obstacles"]
	return result


static func _base_region_regime(seed_val: int, rx: int, rz: int) -> String:
	if rx == 0 and rz == 0:
		return "NORMAL"
	var rng := hash_ints(seed_val, CH_V2_SPATIAL_REGIME, rx, rz)
	var total := maxf(0.0001, weight_vista + weight_open + weight_normal + weight_tight + weight_maze)
	var r := rng.next_float() * total
	var acc := weight_vista
	if r < acc:
		return "VISTA"
	acc += weight_open
	if r < acc:
		return "OPEN"
	acc += weight_normal
	if r < acc:
		return "NORMAL"
	acc += weight_tight
	if r < acc:
		return "TIGHT"
	return "MAZE"


static func _contrasted_region_regime(seed_val: int, rx: int, rz: int) -> String:
	if rx == 0 and rz == 0:
		return "NORMAL"
	var b := _base_region_regime(seed_val, rx, rz)
	if b != "NORMAL" or contrast_bias <= 0.001:
		return b
	var has_open := false
	var has_tight := false
	for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var nrz := rz + d.y
		if nrz < 0:
			continue
		var nb := _base_region_regime(seed_val, rx + d.x, nrz)
		if nb == "VISTA" or nb == "OPEN":
			has_open = true
		elif nb == "TIGHT" or nb == "MAZE":
			has_tight = true
	var crng := hash_ints(seed_val, CH_V2_SPATIAL_REGIME + 20, rx, rz)
	if crng.next_float() < contrast_bias:
		if has_open and not has_tight:
			return "TIGHT" if crng.next_float() < 0.68 else "MAZE"
		if has_tight and not has_open:
			return "OPEN" if crng.next_float() < 0.70 else "VISTA"
	return b


static func _capped_region_info(seed_val: int, rx: int, rz: int) -> Dictionary:
	if rx == 0 and rz == 0:
		return {"regime": "NORMAL", "capped": false}
	var reg := _contrasted_region_regime(seed_val, rx, rz)
	# Deterministic finite lookback along -rx / -rz up to tight_region_cap (order-independent)
	if (reg == "TIGHT" or reg == "MAZE") and tight_region_cap >= 1:
		var streak_x := true
		for k in range(1, tight_region_cap + 1):
			var pr := _contrasted_region_regime(seed_val, rx - k, rz)
			if pr != "TIGHT" and pr != "MAZE":
				streak_x = false
				break
		var streak_z := (rz >= tight_region_cap)
		if streak_z:
			for k in range(1, tight_region_cap + 1):
				var pz := _contrasted_region_regime(seed_val, rx, rz - k)
				if pz != "TIGHT" and pz != "MAZE":
					streak_z = false
					break
		if streak_x or streak_z:
			var r_break := "OPEN" if hash_ints(seed_val, CH_V2_CAP_PRIO, rx, rz).next_float() < 0.45 else "NORMAL"
			return {"regime": r_break, "capped": true}
	return {"regime": reg, "capped": false}


static func _capped_region_regime(seed_val: int, rx: int, rz: int) -> String:
	return str(_capped_region_info(seed_val, rx, rz)["regime"])


static func spatial_regime_info(seed_val: int, cx: int, cz: int) -> Dictionary:
	# Protect Threshold chunk (0,0) and its immediate 1-chunk neighborhood as NORMAL
	if absi(cx) <= 1 and cz <= 1:
		return {"regime": "NORMAL", "cap_status": "threshold_lock"}
	var rx := floori(float(cx) / 2.0)
	var rz := floori(float(cz) / 2.0)
	var rinfo := _capped_region_info(seed_val, rx, rz)
	var reg: String = str(rinfo["regime"])
	var tight_capped := bool(rinfo["capped"])

	# Chunk-level open_region_cap (default 2 adjacent VISTA/OPEN chunks): finite -cx / -cz lookback
	var open_capped := false
	if (reg == "VISTA" or reg == "OPEN") and open_region_cap >= 1:
		var cap_streak_x := true
		for k in range(1, open_region_cap + 1):
			var ncx := cx - k
			if absi(ncx) <= 1 and cz <= 1:
				cap_streak_x = false; break
			var nr := _capped_region_regime(seed_val, floori(float(ncx) / 2.0), rz)
			if nr != "VISTA" and nr != "OPEN":
				cap_streak_x = false; break
		var cap_streak_z := (cz >= open_region_cap)
		if cap_streak_z:
			for k in range(1, open_region_cap + 1):
				var ncz := cz - k
				if absi(cx) <= 1 and ncz <= 1:
					cap_streak_z = false; break
				var nr := _capped_region_regime(seed_val, rx, floori(float(ncz) / 2.0))
				if nr != "VISTA" and nr != "OPEN":
					cap_streak_z = false; break
		if cap_streak_x or cap_streak_z:
			var hr := hash_ints(seed_val, CH_V2_CAP_PRIO + 1, cx, cz).next_float()
			reg = "TIGHT" if hr < 0.45 else "NORMAL"
			open_capped = true

	var cap_str := "none (open_cap=%d, tight_cap=%d)" % [open_region_cap, tight_region_cap]
	if open_capped and tight_capped:
		cap_str = "open_cap(%d)+tight_cap(%d)" % [open_region_cap, tight_region_cap]
	elif open_capped:
		cap_str = "open_cap(%d) -> %s" % [open_region_cap, reg]
	elif tight_capped:
		cap_str = "tight_cap(%d) -> %s" % [tight_region_cap, reg]
	return {"regime": reg, "cap_status": cap_str}


static func spatial_regime_at(seed_val: int, cx: int, cz: int) -> String:
	return str(spatial_regime_info(seed_val, cx, cz)["regime"])


static func _maze_edge_portal_indices(seed_val: int, orientation: int, e_cx: int, e_cz: int, grid_n: int) -> Array[int]:
	var rng := hash_ints(seed_val, CH_V2_MAZE_EDGE, orientation, e_cx, e_cz, grid_n)
	var lo := 1 if grid_n >= 4 else 0
	var hi := maxi(lo, grid_n - 2)
	var p1 := lo + int(floor(rng.next_float() * float(hi - lo + 1)))
	p1 = clampi(p1, lo, hi)
	var out: Array[int] = [p1]
	if rng.next_float() < 0.30 and (hi - lo) >= 2:
		var p2 := lo + int(floor(rng.next_float() * float(hi - lo + 1)))
		p2 = clampi(p2, lo, hi)
		if absi(p2 - p1) >= 2:
			out.append(p2)
			out.sort()
	return out


static func _maze_edge_openings_world(seed_val: int, orientation: int, e_cx: int, e_cz: int, grid_n: int, area: Rect2) -> Array:
	var pitch := CELL_SIZE / float(grid_n)
	var width := pitch - 0.25
	var indices := _maze_edge_portal_indices(seed_val, orientation, e_cx, e_cz, grid_n)
	var out: Array = []
	for idx in indices:
		var c := 0.0
		if orientation == 0:
			# Vertical chunk border: varies along Z from area.end.y toward -Z
			c = area.end.y - (float(idx) + 0.5) * pitch
		else:
			# Horizontal chunk border: varies along X from area.position.x toward +X
			c = area.position.x + (float(idx) + 0.5) * pitch
		out.append({"center": c, "width": width})
	return out


static func _build_maze_chunk(
	seed_val: int,
	cx: int,
	cz: int,
	area: Rect2,
	grid_n: int,
	w_sr: String,
	e_sr: String,
	n_sr: String,
	s_sr: String
) -> Array[Rect2]:
	var rng := hash_ints(seed_val, CH_V2_MAZE_GRID, cx, cz, grid_n)
	var total := grid_n * grid_n
	# h_open[gz*grid_n + gx]: passage between (gx,gz) and (gx+1,gz)
	# v_open[gz*grid_n + gx]: passage between (gx,gz) and (gx,gz+1) (toward -Z)
	var h_open := PackedByteArray()
	var v_open := PackedByteArray()
	h_open.resize(total); h_open.fill(0)
	v_open.resize(total); v_open.fill(0)

	var vis := PackedByteArray()
	vis.resize(total); vis.fill(0)
	var stack: Array[Vector2i] = [Vector2i(0, 0)]
	vis[0] = 1

	while not stack.is_empty():
		var cur: Vector2i = stack[stack.size() - 1]
		var neighbors: Array[Vector2i] = []
		if cur.x > 0 and vis[cur.y * grid_n + (cur.x - 1)] == 0:
			neighbors.append(Vector2i(-1, 0))
		if cur.x + 1 < grid_n and vis[cur.y * grid_n + (cur.x + 1)] == 0:
			neighbors.append(Vector2i(1, 0))
		if cur.y > 0 and vis[(cur.y - 1) * grid_n + cur.x] == 0:
			neighbors.append(Vector2i(0, -1))
		if cur.y + 1 < grid_n and vis[(cur.y + 1) * grid_n + cur.x] == 0:
			neighbors.append(Vector2i(0, 1))

		if neighbors.is_empty():
			stack.pop_back()
			continue
		var d: Vector2i = neighbors[clampi(int(floor(rng.next_float() * float(neighbors.size()))), 0, neighbors.size() - 1)]
		var nx := cur.x + d.x
		var nz := cur.y + d.y
		if d.x == 1:
			h_open[cur.y * grid_n + cur.x] = 1
		elif d.x == -1:
			h_open[cur.y * grid_n + nx] = 1
		elif d.y == 1:
			v_open[cur.y * grid_n + cur.x] = 1
		else:
			v_open[nz * grid_n + cur.x] = 1
		vis[nz * grid_n + nx] = 1
		stack.append(Vector2i(nx, nz))

	# Braid dead-ends (remove dead-end loop walls at rate `braid`)
	if braid > 0.001:
		for gz in range(grid_n):
			for gx in range(grid_n):
				var deg := 0
				if gx > 0 and h_open[gz * grid_n + (gx - 1)] == 1: deg += 1
				if gx + 1 < grid_n and h_open[gz * grid_n + gx] == 1: deg += 1
				if gz > 0 and v_open[(gz - 1) * grid_n + gx] == 1: deg += 1
				if gz + 1 < grid_n and v_open[gz * grid_n + gx] == 1: deg += 1
				if deg == 1 and rng.next_float() < braid:
					var opts: Array[int] = []
					if gx + 1 < grid_n and h_open[gz * grid_n + gx] == 0: opts.append(0)
					if gx > 0 and h_open[gz * grid_n + (gx - 1)] == 0: opts.append(1)
					if gz + 1 < grid_n and v_open[gz * grid_n + gx] == 0: opts.append(2)
					if gz > 0 and v_open[(gz - 1) * grid_n + gx] == 0: opts.append(3)
					if not opts.is_empty():
						var pick := opts[clampi(int(floor(rng.next_float() * float(opts.size()))), 0, opts.size() - 1)]
						if pick == 0: h_open[gz * grid_n + gx] = 1
						elif pick == 1: h_open[gz * grid_n + (gx - 1)] = 1
						elif pick == 2: v_open[gz * grid_n + gx] = 1
						else: v_open[(gz - 1) * grid_n + gx] = 1

	var pitch := CELL_SIZE / float(grid_n)
	var hw := 0.125 # 0.25 m interior walls
	var bw := 0.135 # half-wall along outer border (merges to ~0.27 m against neighbor maze, clean 0.135 m against rooms)
	var obs: Array[Rect2] = []

	var w_portals := _maze_edge_portal_indices(seed_val, 0, cx - 1, cz, grid_n)
	var e_portals := _maze_edge_portal_indices(seed_val, 0, cx, cz, grid_n)
	var n_portals := _maze_edge_portal_indices(seed_val, 1, cx, cz, grid_n)
	var s_portals := _maze_edge_portal_indices(seed_val, 1, cx, cz - 1, grid_n)

	# 1. Merge collinear horizontal internal wall bars along gz = 0 .. grid_n - 2 (v_open == 0)
	for gz in range(grid_n - 1):
		var wall_z := area.end.y - float(gz + 1) * pitch
		var gx := 0
		while gx < grid_n:
			if v_open[gz * grid_n + gx] == 0:
				var run_start := gx
				while gx + 1 < grid_n and v_open[gz * grid_n + (gx + 1)] == 0:
					gx += 1
				var x0 := area.position.x + float(run_start) * pitch - (hw if run_start > 0 else 0.0)
				var x1 := area.position.x + float(gx + 1) * pitch + (hw if gx + 1 < grid_n else 0.0)
				obs.append(make_bounds(x0, wall_z - hw, x1, wall_z + hw))
			gx += 1

	# 2. Merge collinear vertical internal wall bars along gx = 0 .. grid_n - 2 (h_open == 0)
	for gx in range(grid_n - 1):
		var wall_x := area.position.x + float(gx + 1) * pitch
		var gz := 0
		while gz < grid_n:
			if h_open[gz * grid_n + gx] == 0:
				var run_start := gz
				while gz + 1 < grid_n and h_open[(gz + 1) * grid_n + gx] == 0:
					gz += 1
				var z_south := area.end.y - float(run_start) * pitch + (hw if run_start > 0 else 0.0)
				var z_north := area.end.y - float(gz + 1) * pitch - (hw if gz + 1 < grid_n else 0.0)
				obs.append(make_bounds(wall_x - hw, z_north, wall_x + hw, z_south))
			gz += 1

	# 3. Outer border walls along W / E / N / S (leaving portal cells open; merge contiguous spans!)
	var _add_horiz_border := func(z0: float, z1: float, portals: Array[int], skip_all: bool) -> void:
		if skip_all:
			return
		var gx := 0
		while gx < grid_n:
			if not portals.has(gx):
				var rs := gx
				while gx + 1 < grid_n and not portals.has(gx + 1):
					gx += 1
				var bx0 := area.position.x + float(rs) * pitch + (hw if rs > 0 else 0.0)
				var bx1 := area.position.x + float(gx + 1) * pitch - (hw if gx + 1 < grid_n else 0.0)
				if bx1 - bx0 >= 0.25:
					obs.append(make_bounds(bx0, z0, bx1, z1))
			gx += 1

	var _add_vert_border := func(x0: float, x1: float, portals: Array[int]) -> void:
		var gz := 0
		while gz < grid_n:
			if not portals.has(gz):
				var rs := gz
				while gz + 1 < grid_n and not portals.has(gz + 1):
					gz += 1
				var bz_south := area.end.y - float(rs) * pitch - (hw if rs > 0 else 0.0)
				var bz_north := area.end.y - float(gz + 1) * pitch + (hw if gz + 1 < grid_n else 0.0)
				if bz_south - bz_north >= 0.25:
					obs.append(make_bounds(x0, bz_north, x1, bz_south))
			gz += 1

	_add_vert_border.call(area.position.x, area.position.x + bw, w_portals)
	_add_vert_border.call(area.end.x - bw, area.end.x, e_portals)
	_add_horiz_border.call(area.position.y, area.position.y + bw, n_portals, false)
	# cz == 0 south border already has FieldStreamer EdgeWall along EDGE_Z
	_add_horiz_border.call(area.end.y - bw, area.end.y, s_portals, cz == 0)

	return _merge_collinear_rects(obs)


static func _point_hits_obs(obs: Array[Rect2], x: float, z: float, radius: float) -> bool:
	for box in obs:
		if overlaps_circle(box, x, z, radius):
			return true
	return false


static func _merge_collinear_rects(rects: Array[Rect2]) -> Array[Rect2]:
	var cur: Array[Rect2] = rects.duplicate()
	var changed := true
	while changed:
		changed = false
		var out: Array[Rect2] = []
		var used := PackedByteArray()
		used.resize(cur.size())
		used.fill(0)
		for i in range(cur.size()):
			if used[i] != 0:
				continue
			var a: Rect2 = cur[i]
			used[i] = 1
			for j in range(i + 1, cur.size()):
				if used[j] != 0:
					continue
				var b: Rect2 = cur[j]
				var same_z := absf(a.position.y - b.position.y) < 0.01 and absf(a.end.y - b.end.y) < 0.01
				var touch_x := a.position.x <= b.end.x + 0.01 and b.position.x <= a.end.x + 0.01
				var same_x := absf(a.position.x - b.position.x) < 0.01 and absf(a.end.x - b.end.x) < 0.01
				var touch_z := a.position.y <= b.end.y + 0.01 and b.position.y <= a.end.y + 0.01
				if (same_z and touch_x) or (same_x and touch_z):
					a = a.merge(b)
					used[j] = 1
					changed = true
			out.append(a)
		cur = out
	return cur


static func _build_tight_chunk(
	seed_val: int,
	cx: int,
	cz: int,
	area: Rect2,
	run_walls: Array[Rect2],
	run_clear_lanes: Array[Rect2],
	portal_collars: Array[Rect2]
) -> Dictionary:
	var rng := hash_ints(seed_val, CH_V2_CELL_ARCH + 5, cx, cz)
	var horiz := rng.next_float() < 0.5
	var wall_t := lerpf(0.22, 0.28, rng.next_float())
	var hw := wall_t * 0.5
	var spacing := lerpf(1.72, 2.32, rng.next_float()) # clear halls 1.44..2.08 m (<2.1m tight!)
	var safe := area.grow(-MUTATE_BORDER_BAND)
	var center := area.position + area.size * 0.5

	var obs: Array[Rect2] = []
	var offsets := [-spacing * 1.5, -spacing * 0.5, spacing * 0.5, spacing * 1.5]
	var built_rows: Array[Dictionary] = []
	for idx in range(offsets.size()):
		var off: float = offsets[idx]
		var gap_side := -1 if ((idx & 1) == 0) else 1
		var gap_pos := lerpf(0.7, 2.5, rng.next_float()) * float(gap_side)
		var gap_w := lerpf(1.48, 1.92, rng.next_float())
		if horiz:
			var wz := center.y + off
			if wz - hw < safe.position.y or wz + hw > safe.end.y:
				continue
			var x_lo := safe.position.x
			var x_hi := safe.end.x
			var g0 := clampf(center.x + gap_pos - gap_w * 0.5, x_lo + 1.15, x_hi - gap_w - 1.15)
			var g1 := g0 + gap_w
			if g0 - x_lo >= 0.45:
				obs.append(make_bounds(x_lo, wz - hw, g0, wz + hw))
			if x_hi - g1 >= 0.45:
				obs.append(make_bounds(g1, wz - hw, x_hi, wz + hw))
			built_rows.append({"coord": wz, "lo": x_lo, "hi": x_hi, "g0": g0, "g1": g1})
		else:
			var wx := center.x + off
			if wx - hw < safe.position.x or wx + hw > safe.end.x:
				continue
			var z_lo := safe.position.y
			var z_hi := safe.end.y
			var g0 := clampf(center.y + gap_pos - gap_w * 0.5, z_lo + 1.15, z_hi - gap_w - 1.15)
			var g1 := g0 + gap_w
			if g0 - z_lo >= 0.45:
				obs.append(make_bounds(wx - hw, z_lo, wx + hw, g0))
			if z_hi - g1 >= 0.45:
				obs.append(make_bounds(wx - hw, g1, wx + hw, z_hi))
			built_rows.append({"coord": wx, "lo": z_lo, "hi": z_hi, "g0": g0, "g1": g1})

	# Enclose parallel TIGHT corridor ends & add cross-bays so tight halls read as real enclosed corridors (not floating slats)
	for ri in range(built_rows.size() - 1):
		var r0: Dictionary = built_rows[ri]
		var r1: Dictionary = built_rows[ri + 1]
		var c0 := float(r0["coord"])
		var c1 := float(r1["coord"])
		var close_lo := (ri & 1) == 0
		if rng.next_float() < 0.78:
			var cap_rect: Rect2
			if horiz:
				var x_cap := float(r0["lo"]) if close_lo else (float(r0["hi"]) - wall_t)
				cap_rect = make_bounds(x_cap, c0 - hw, x_cap + wall_t, c1 + hw)
			else:
				var z_cap := float(r0["lo"]) if close_lo else (float(r0["hi"]) - wall_t)
				cap_rect = make_bounds(c0 - hw, z_cap, c1 + hw, z_cap + wall_t)
			var test_cap: Array[Rect2] = obs.duplicate()
			test_cap.append(cap_rect)
			if _chunk_clearance_ok_tol(test_cap, area, 0.45, cz == 0):
				obs = test_cap

	# Filter interior tight partitions away from Stage 2 run walls/lanes and carve neighbor maze portal collars
	if not run_walls.is_empty() or not run_clear_lanes.is_empty():
		var filtered: Array[Rect2] = []
		for ob in obs:
			var keep := true
			for rw in run_walls:
				if ob.intersects(rw.grow(1.25)):
					keep = false; break
			if keep:
				for cl in run_clear_lanes:
					if ob.intersects(cl.grow(0.45)):
						keep = false; break
			if keep:
				filtered.append(ob)
		obs = filtered

	var combined: Array[Rect2] = run_walls.duplicate()
	combined.append_array(obs)
	for pc in portal_collars:
		combined = _subtract_rect_from_list(combined, pc)

	return {"obstacles": combined, "profile_id": "tight_h" if horiz else "tight_v", "horiz": horiz, "spacing": spacing}


static func _append_unique_opening(list: Array, center: float, width: float) -> void:
	for existing: Dictionary in list:
		if absf(float(existing["center"]) - center) < 0.05 and absf(float(existing["width"]) - width) < 0.05:
			return
	list.append({"center": center, "width": width})


static func _macro_edge_crossing(seed_val: int, orientation: int, e_mx: int, e_mz: int) -> Dictionary:
	# orientation: 0 = vertical border between (e_mx, e_mz) and (e_mx+1, e_mz)
	#              1 = horizontal border between (e_mx, e_mz) and (e_mx, e_mz+1)
	if orientation == 1 and e_mz < 0:
		return {"active": false, "local_pos": 24.0, "world_pos": 0.0, "width": 3.2, "thick": 0.28, "chunk_offset": 2}

	var rng := hash_ints(seed_val, CH_V2_EDGE_OPEN, orientation, e_mx, e_mz)
	var active := rng.next_float() < 0.80
	# Place crossing cleanly inside chunk index 1 or 2 of the 4-chunk edge (avoids macro/Threshold corners)
	var chunk_offset := 1 if rng.next_float() < 0.5 else 2
	# Widened run width distribution: 0.60 normal (3-4m), 0.25 narrow (1.25-1.6m), 0.15 wide (6-9.2m on border)
	var w_roll := rng.next_float()
	var width := 3.4
	if w_roll < 0.60:
		width = lerpf(3.0, 4.0, rng.next_float())
	elif w_roll < 0.85:
		width = lerpf(1.45, 1.75, rng.next_float())
	else:
		width = lerpf(6.0, 9.2, rng.next_float())
	var thick := lerpf(0.22, 0.34, rng.next_float())
	var margin := width * 0.5 + thick + 1.0
	var lo_c := minf(margin, CELL_SIZE * 0.5 - 0.1)
	var hi_c := maxf(CELL_SIZE - margin, CELL_SIZE * 0.5 + 0.1)
	var local_in_chunk := lerpf(lo_c, hi_c, rng.next_float())
	var local_pos := float(chunk_offset) * CELL_SIZE + local_in_chunk
	var world_pos := 0.0
	if orientation == 0:
		# Vertical edge -> crossing varies along Z; local_pos is v from EDGE_Z - mz*48 toward -Z
		var macro_max_z := EDGE_Z - float(e_mz * MACRO_CHUNKS) * CELL_SIZE
		world_pos = macro_max_z - local_pos
	else:
		# Horizontal edge -> crossing varies along X; local_pos is u from macro_min_x toward +X
		var macro_min_x := float(e_mx * MACRO_CHUNKS) * CELL_SIZE - HALF_CHUNK
		world_pos = macro_min_x + local_pos
	return {
		"active": active,
		"local_pos": local_pos,
		"world_pos": world_pos,
		"width": width,
		"thick": thick,
		"chunk_offset": chunk_offset,
	}


static func _get_macro_runs(seed_val: int, mx: int, mz: int) -> Dictionary:
	var west := _macro_edge_crossing(seed_val, 0, mx - 1, mz)
	var east := _macro_edge_crossing(seed_val, 0, mx, mz)
	var south := _macro_edge_crossing(seed_val, 1, mx, mz - 1)
	var north := _macro_edge_crossing(seed_val, 1, mx, mz)

	var rng := hash_ints(seed_val, CH_V2_RUN, mx, mz)
	var macro_min_x := float(mx * MACRO_CHUNKS) * CELL_SIZE - HALF_CHUNK
	var macro_max_z := EDGE_Z - float(mz * MACRO_CHUNKS) * CELL_SIZE
	var macro_len := float(MACRO_CHUNKS) * CELL_SIZE # 48.0 m

	var uv_to_world := func(u0: float, v0: float, u1: float, v1: float) -> Rect2:
		return make_bounds(macro_min_x + u0, macro_max_z - v1, macro_min_x + u1, macro_max_z - v0)

	# Parametric hub inside middle 2x2 chunks of macro cell [14.5 .. 33.5]
	var hub_u := lerpf(15.0, 33.0, rng.next_float())
	var hub_v := lerpf(15.0, 33.0, rng.next_float())
	var h_roll := rng.next_float()
	var hub_w := lerpf(3.0, 4.0, rng.next_float()) if h_roll < 0.60 else (lerpf(1.45, 1.75, rng.next_float()) if h_roll < 0.85 else lerpf(6.0, 12.0, rng.next_float()))
	var hub_thick := lerpf(0.22, 0.34, rng.next_float())
	var flare_open := rng.next_float() < 0.38 # some hubs flare open into a wide room instead of walled hall
	var flare_radius := lerpf(5.0, 8.5, rng.next_float()) if flare_open else 0.0

	var walls_uv: Array[Rect2] = []
	var clear_uv: Array[Rect2] = []
	var lanes: Array[Rect2] = []

	if flare_open:
		clear_uv.append(make_bounds(hub_u - flare_radius, hub_v - flare_radius, hub_u + flare_radius, hub_v + flare_radius))

	var legs: Array[Dictionary] = []
	if bool(west["active"]):
		legs.append({"horiz": true, "u_edge": 0.0, "u_hub": hub_u, "v_edge": float(west["local_pos"]), "w": float(west["width"]), "t": float(west["thick"]), "has_bend": true})
	if bool(east["active"]):
		legs.append({"horiz": true, "u_edge": macro_len, "u_hub": hub_u, "v_edge": float(east["local_pos"]), "w": float(east["width"]), "t": float(east["thick"]), "has_bend": true})
	if bool(south["active"]):
		legs.append({"horiz": false, "v_edge": 0.0, "v_hub": hub_v, "u_edge": float(south["local_pos"]), "w": float(south["width"]), "t": float(south["thick"]), "has_bend": true})
	if bool(north["active"]):
		legs.append({"horiz": false, "v_edge": macro_len, "v_hub": hub_v, "u_edge": float(north["local_pos"]), "w": float(north["width"]), "t": float(north["thick"]), "has_bend": true})

	# Fallback interior corridor bend if no edges active so macro cell still has runs
	if legs.is_empty():
		var w_arm := lerpf(2.8, 4.6, rng.next_float())
		legs.append({"horiz": true, "u_edge": 13.5, "u_hub": 34.5, "v_edge": hub_v, "w": w_arm, "t": hub_thick, "has_bend": false})
		legs.append({"horiz": false, "v_edge": 13.5, "v_hub": 34.5, "u_edge": hub_u, "w": w_arm, "t": hub_thick, "has_bend": false})

	# Build corridor clear zones and flanking walls (outer end anchored strictly on border crossing, inner jog to hub)
	for leg: Dictionary in legs:
		var w := float(leg["w"])
		var hw := w * 0.5
		var thick := float(leg["t"])
		if bool(leg["horiz"]):
			var u_edge := float(leg["u_edge"])
			var u_hub := float(leg["u_hub"])
			var vc := float(leg["vc"] if leg.has("vc") else leg["v_edge"])
			var u_inner := u_hub + (hw if u_edge < u_hub else -hw)
			var do_jog := bool(leg.get("has_bend", false)) and absf(vc - hub_v) > 0.45
			var jog_u := lerpf(minf(u_edge, u_hub), maxf(u_edge, u_hub), 0.52)
			if do_jog:
				jog_u = clampf(jog_u, minf(u_edge, u_hub) + 3.5, maxf(u_edge, u_hub) - 3.5)
			var u_end1 := (jog_u + (hw if u_edge < jog_u else -hw)) if do_jog else u_inner
			var seg1 := make_bounds(minf(u_edge, u_end1), vc - hw, maxf(u_edge, u_end1), vc + hw)
			clear_uv.append(seg1)
			lanes.append(uv_to_world.call(seg1.position.x, seg1.position.y, seg1.end.x, seg1.end.y))
			walls_uv.append(make_bounds(seg1.position.x, vc - hw - thick, seg1.end.x, vc - hw))
			walls_uv.append(make_bounds(seg1.position.x, vc + hw, seg1.end.x, vc + hw + thick))
			if do_jog:
				var conn_v := make_bounds(jog_u - hw, minf(vc, hub_v) - hw, jog_u + hw, maxf(vc, hub_v) + hw)
				clear_uv.append(conn_v)
				lanes.append(uv_to_world.call(conn_v.position.x, conn_v.position.y, conn_v.end.x, conn_v.end.y))
				walls_uv.append(make_bounds(jog_u - hw - thick, conn_v.position.y, jog_u - hw, conn_v.end.y))
				walls_uv.append(make_bounds(jog_u + hw, conn_v.position.y, jog_u + hw + thick, conn_v.end.y))
				var seg2 := make_bounds(minf(jog_u, u_hub) - hw, hub_v - hw, maxf(jog_u, u_hub) + hw, hub_v + hw)
				clear_uv.append(seg2)
				lanes.append(uv_to_world.call(seg2.position.x, seg2.position.y, seg2.end.x, seg2.end.y))
				walls_uv.append(make_bounds(seg2.position.x, hub_v - hw - thick, seg2.end.x, hub_v - hw))
				walls_uv.append(make_bounds(seg2.position.x, hub_v + hw, seg2.end.x, hub_v + hw + thick))
		else:
			var v_edge := float(leg["v_edge"])
			var v_hub := float(leg["v_hub"])
			var uc := float(leg["u_edge"])
			var v_inner := v_hub + (hw if v_edge < v_hub else -hw)
			var do_jog := bool(leg.get("has_bend", false)) and absf(uc - hub_u) > 0.45
			var jog_v := lerpf(minf(v_edge, v_hub), maxf(v_edge, v_hub), 0.52)
			if do_jog:
				jog_v = clampf(jog_v, minf(v_edge, v_hub) + 3.5, maxf(v_edge, v_hub) - 3.5)
			var v_end1 := (jog_v + (hw if v_edge < jog_v else -hw)) if do_jog else v_inner
			var seg1 := make_bounds(uc - hw, minf(v_edge, v_end1), uc + hw, maxf(v_edge, v_end1))
			clear_uv.append(seg1)
			lanes.append(uv_to_world.call(seg1.position.x, seg1.position.y, seg1.end.x, seg1.end.y))
			walls_uv.append(make_bounds(uc - hw - thick, seg1.position.y, uc - hw, seg1.end.y))
			walls_uv.append(make_bounds(uc + hw, seg1.position.y, uc + hw + thick, seg1.end.y))
			if do_jog:
				var conn_u := make_bounds(minf(uc, hub_u) - hw, jog_v - hw, maxf(uc, hub_u) + hw, jog_v + hw)
				clear_uv.append(conn_u)
				lanes.append(uv_to_world.call(conn_u.position.x, conn_u.position.y, conn_u.end.x, conn_u.end.y))
				walls_uv.append(make_bounds(conn_u.position.x, jog_v - hw - thick, conn_u.end.x, jog_v - hw))
				walls_uv.append(make_bounds(conn_u.position.x, jog_v + hw, conn_u.end.x, jog_v + hw + thick))
				var seg2 := make_bounds(hub_u - hw, minf(jog_v, v_hub) - hw, hub_u + hw, maxf(jog_v, v_hub) + hw)
				clear_uv.append(seg2)
				lanes.append(uv_to_world.call(seg2.position.x, seg2.position.y, seg2.end.x, seg2.end.y))
				walls_uv.append(make_bounds(hub_u - hw - thick, seg2.position.y, hub_u - hw, seg2.end.y))
				walls_uv.append(make_bounds(hub_u + hw, seg2.position.y, hub_u + hw + thick, seg2.end.y))

	# Add hub junction clearance + Threshold safety collar around chunk (0,0)
	clear_uv.append(make_bounds(hub_u - hub_w * 0.5, hub_v - hub_w * 0.5, hub_u + hub_w * 0.5, hub_v + hub_w * 0.5))
	if mx == 0 and mz == 0:
		clear_uv.append(make_bounds(-1.0, -1.0, 13.6, 13.6))

	# First carve clear corridors & Threshold collar so we punch doorways in actual surviving wall segments
	var pre_carved := walls_uv
	for cut in clear_uv:
		pre_carved = _subtract_rect_from_list(pre_carved, cut)

	# Punch parametric doorway openings every ~9.5 m along surviving walls >= 7.8 m so halls run continuously before thresholds
	var punched_clear: Array[Rect2] = []
	for wr in pre_carved:
		var span := maxf(wr.size.x, wr.size.y)
		if span >= 7.8:
			var num_doors := maxi(1, int(ceil(span / 9.5)))
			for di in range(num_doors):
				var frac := (float(di) + 0.5) / float(num_doors) + (rng.next_float() - 0.5) * 0.14
				frac = clampf(frac, 0.25, 0.75)
				var gap := lerpf(1.65, 2.45, rng.next_float())
				if wr.size.x >= wr.size.y:
					var dx := wr.position.x + span * frac
					if dx - wr.position.x >= 1.5 + gap * 0.5 and wr.end.x - dx >= 1.5 + gap * 0.5 and dx > 2.0 and dx < macro_len - 2.0:
						punched_clear.append(make_bounds(dx - gap * 0.5, wr.position.y - 0.5, dx + gap * 0.5, wr.end.y + 0.5))
				else:
					var dz := wr.position.y + span * frac
					if dz - wr.position.y >= 1.5 + gap * 0.5 and wr.end.y - dz >= 1.5 + gap * 0.5 and dz > 2.0 and dz < macro_len - 2.0:
						punched_clear.append(make_bounds(wr.position.x - 0.5, dz - gap * 0.5, wr.end.x + 0.5, dz + gap * 0.5))

	var carved_uv := pre_carved
	for cut in punched_clear:
		carved_uv = _subtract_rect_from_list(carved_uv, cut)

	var world_walls: Array[Rect2] = []
	for r in carved_uv:
		if r.size.x >= 0.16 and r.size.y >= 0.16 and maxf(r.size.x, r.size.y) >= 0.45:
			world_walls.append(uv_to_world.call(r.position.x, r.position.y, r.end.x, r.end.y))

	return {
		"crossings": {"west": west, "east": east, "south": south, "north": north},
		"walls": world_walls,
		"lanes": lanes,
	}


# Short runs can form three sides of a bay, with the last side sealed
# by the next chunk. Cut the back wall only when both arms reach the
# same edge (or leave too little space there for a turning passage).
static func _clear_run_ends(walls: Array[Rect2], area: Rect2, west: bool, east: bool, north: bool, south: bool) -> Array[Rect2]:
	const TURN := 1.5
	var inner := area.grow_individual(-TURN if west else 0.0, -TURN if north else 0.0,
		-TURN if east else 0.0, -TURN if south else 0.0)
	var result: Array[Rect2] = []
	for wall in walls:
		var axis := 0 if wall.size.x >= wall.size.y else 1
		if wall.position[axis] < inner.position[axis] or wall.end[axis] > inner.end[axis]:
			var start := maxf(wall.position[axis], inner.position[axis])
			var length := minf(wall.end[axis], inner.end[axis]) - start
			if length < 0.14:
				continue
			wall.position[axis] = start
			wall.size[axis] = length
		result.append(wall)

	var cuts: Array[Rect2] = []
	for back in result:
		var axis := 0 if back.size.x >= back.size.y else 1
		if back.size[axis] < 3.0:
			continue
		var depth := 1 - axis
		# Bit 1 marks the start of the back wall and bit 2 marks the end.
		var low := 0
		var high := 0
		for arm in result:
			if arm.size[depth] < 1.0 or not arm.intersects(back.grow(0.04)):
				continue
			var end_mask := 0
			if arm.position[axis] <= back.position[axis] + 0.4:
				end_mask |= 1
			if arm.end[axis] >= back.end[axis] - 0.4:
				end_mask |= 2
			if arm.position[depth] < area.position[depth] + TURN and arm.position[depth] < back.position[depth] - 0.8:
				low |= end_mask
			if arm.end[depth] > area.end[depth] - TURN and arm.end[depth] > back.end[depth] + 0.8:
				high |= end_mask
		if low == 3 or high == 3:
			var cut := back.grow(0.01)
			cut.position[axis] = back.get_center()[axis] - 0.9
			cut.size[axis] = 1.8
			cuts.append(cut)
	for cut in cuts:
		result = _subtract_rect_from_list(result, cut)
	return result


static func _subtract_rect_from_list(list: Array[Rect2], cut: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r in list:
		if not r.intersects(cut):
			out.append(r)
			continue
		var horiz := r.size.x >= r.size.y
		if horiz:
			if cut.position.x > r.position.x + 0.20:
				out.append(make_bounds(r.position.x, r.position.y, minf(r.end.x, cut.position.x), r.end.y))
			if cut.end.x < r.end.x - 0.20:
				out.append(make_bounds(maxf(r.position.x, cut.end.x), r.position.y, r.end.x, r.end.y))
		else:
			if cut.position.y > r.position.y + 0.20:
				out.append(make_bounds(r.position.x, r.position.y, r.end.x, minf(r.end.y, cut.position.y)))
			if cut.end.y < r.end.y - 0.20:
				out.append(make_bounds(r.position.x, maxf(r.position.y, cut.end.y), r.end.x, r.end.y))
	return out


static func _build_base_profile(seed_val: int, cx: int, cz: int, wall_density: float) -> Dictionary:
	var center_x := float(cx) * CELL_SIZE
	var center_z := EDGE_Z - (float(cz) + 0.5) * CELL_SIZE
	var area := make_bounds(
		center_x - HALF_CHUNK,
		center_z - HALF_CHUNK,
		center_x + HALF_CHUNK,
		center_z + HALF_CHUNK
	)

	var shape := hash_ints(seed_val, CH_V2_CELL_ARCH, cx, cz)
	var open_chance := clampf(lerpf(0.42, 0.06, wall_density), 0.05, 0.48)
	var pillar_chance := clampf(lerpf(0.24, 0.12, wall_density), 0.10, 0.28)
	var shape_roll := shape.next_float()
	var profile: Dictionary
	if shape_roll < open_chance:
		profile = PROFILES[6]
	elif shape_roll < open_chance + pillar_chance:
		profile = PROFILES[5]
	else:
		var wall_idx := int(floor(shape.next_float() * 5.0))
		profile = PROFILES[clampi(wall_idx, 0, 4)]

	var rotation := int(floor(shape.next_float() * 4.0))
	var half := 0.105 + shape.next_float() * 0.055
	var offset_x := float(int(floor(shape.next_float() * 3.0)) - 1) * 0.6
	var offset_z := float(int(floor(shape.next_float() * 3.0)) - 1) * 0.6

	var angles := [
		Vector2(1.0, 0.0),
		Vector2(0.0, 1.0),
		Vector2(-1.0, 0.0),
		Vector2(0.0, -1.0),
	]
	var rot_vec: Vector2 = angles[rotation]
	var cos_a := rot_vec.x
	var sin_a := rot_vec.y

	var place := func(lx: float, lz: float) -> Vector2:
		return Vector2(
			center_x + offset_x + (lx * cos_a - lz * sin_a) * 16.2,
			center_z + offset_z + (lx * sin_a + lz * cos_a) * 16.2
		)

	var obstacles: Array[Rect2] = []
	for seg in profile["segs"]:
		var a: Vector2 = place.call(float(seg[0]), float(seg[1]))
		var b: Vector2 = place.call(float(seg[2]), float(seg[3]))
		obstacles.append(make_bounds(
			minf(a.x, b.x) - half,
			minf(a.y, b.y) - half,
			maxf(a.x, b.x) + half,
			maxf(a.y, b.y) + half
		))

	if bool(profile["pillars"]):
		var pillar_coords := [
			Vector2(-0.155, -0.135),
			Vector2(0.155, -0.135),
			Vector2(-0.155, 0.135),
			Vector2(0.155, 0.135),
		]
		for pc: Vector2 in pillar_coords:
			var p: Vector2 = place.call(pc.x, pc.y)
			obstacles.append(make_bounds(p.x - 0.27, p.y - 0.27, p.x + 0.27, p.y + 0.27))

	return {
		"profile_id": str(profile["id"]),
		"area": area,
		"obstacles": obstacles,
	}


static func mutate_obstacles(base: Array[Rect2], area: Rect2, seed_val: int, cx: int, cz: int) -> Array[Rect2]:
	return _mutate_obstacles_with_log(base, area, seed_val, cx, cz)["obstacles"]


static func _mutate_obstacles_with_log(base: Array[Rect2], area: Rect2, seed_val: int, cx: int, cz: int) -> Dictionary:
	if (cx == 0 and cz == 0) or base.is_empty():
		return {"obstacles": base.duplicate(), "ops": []}

	var mut := hash_ints(seed_val, CH_V2_MUTATE, cx, cz)
	if mut.next_float() >= mutation_rate:
		return {"obstacles": base.duplicate(), "ops": []}

	var safe_box := area.grow(-MUTATE_BORDER_BAND)
	var center := area.position + area.size * 0.5

	# Partition base obstacles into untouched border rects and mutable interior rects.
	var border_fixed: Array[Rect2] = []
	var interior: Array[Rect2] = []
	for b in base:
		if safe_box.encloses(b):
			interior.append(b)
		else:
			border_fixed.append(b)

	if interior.is_empty():
		return {"obstacles": base.duplicate(), "ops": []}

	var op_count := int(floor(mut.next_float() * 3.0)) + 1
	var applied_ops: Array[String] = []
	var op_names := [
		"mirror_x",
		"mirror_z",
		"remove_one",
		"slide_wall",
		"split_with_gap",
		"merge_close",
		"stretch_shrink",
		"thickness_jitter",
	]

	for _step in range(op_count):
		if interior.is_empty():
			break
		var op_roll := mut.next_float()
		var op_name: String
		if op_roll < remove_bias and interior.size() > 1:
			op_name = "remove_one"
		else:
			var idx := int(floor(mut.next_float() * float(op_names.size())))
			op_name = op_names[clampi(idx, 0, op_names.size() - 1)]

		var cand: Array[Rect2] = interior.duplicate()
		var ok_gen := true

		match op_name:
			"mirror_x":
				for i in range(cand.size()):
					var r := cand[i]
					cand[i] = make_bounds(2.0 * center.x - r.end.x, r.position.y, 2.0 * center.x - r.position.x, r.end.y)
			"mirror_z":
				for i in range(cand.size()):
					var r := cand[i]
					cand[i] = make_bounds(r.position.x, 2.0 * center.y - r.end.y, r.end.x, 2.0 * center.y - r.position.y)
			"remove_one":
				var rm_idx := int(floor(mut.next_float() * float(cand.size())))
				cand.remove_at(clampi(rm_idx, 0, cand.size() - 1))
			"slide_wall":
				var si := int(floor(mut.next_float() * float(cand.size())))
				si = clampi(si, 0, cand.size() - 1)
				var r := cand[si]
				var horiz := r.size.x >= r.size.y
				if mut.next_float() < 0.40:
					# Flip across chunk center along perpendicular axis
					if horiz:
						r = make_bounds(r.position.x, 2.0 * center.y - r.end.y, r.end.x, 2.0 * center.y - r.position.y)
					else:
						r = make_bounds(2.0 * center.x - r.end.x, r.position.y, 2.0 * center.x - r.position.x, r.end.y)
				else:
					var shift := (mut.next_float() * 2.0 - 1.0) * 1.4
					r.position += Vector2(shift, 0.0) if horiz else Vector2(0.0, shift)
				cand[si] = r
			"split_with_gap":
				var split_idx := -1
				for i in range(cand.size()):
					if maxf(cand[i].size.x, cand[i].size.y) >= 2.8:
						split_idx = i
						break
				if split_idx == -1:
					ok_gen = false
				else:
					var r := cand[split_idx]
					var horiz := r.size.x >= r.size.y
					var gap := 1.25 + mut.next_float() * 0.35
					cand.remove_at(split_idx)
					if horiz:
						var mid := r.position.x + r.size.x * 0.5
						var left_r := make_bounds(r.position.x, r.position.y, mid - gap * 0.5, r.end.y)
						var right_r := make_bounds(mid + gap * 0.5, r.position.y, r.end.x, r.end.y)
						if left_r.size.x >= 0.45:
							cand.append(left_r)
						if right_r.size.x >= 0.45:
							cand.append(right_r)
					else:
						var mid := r.position.y + r.size.y * 0.5
						var top_r := make_bounds(r.position.x, r.position.y, r.end.x, mid - gap * 0.5)
						var bot_r := make_bounds(r.position.x, mid + gap * 0.5, r.end.x, r.end.y)
						if top_r.size.y >= 0.45:
							cand.append(top_r)
						if bot_r.size.y >= 0.45:
							cand.append(bot_r)
			"merge_close":
				if cand.size() < 2:
					ok_gen = false
				else:
					var best_i := -1
					var best_j := -1
					var best_gap := 1.15
					for i in range(cand.size()):
						for j in range(i + 1, cand.size()):
							var g := _rect_gap(cand[i], cand[j])
							if g < best_gap:
								best_gap = g
								best_i = i
								best_j = j
					if best_i == -1:
						ok_gen = false
					else:
						var merged := cand[best_i].merge(cand[best_j])
						if merged.size.x > 6.5 and merged.size.y > 6.5:
							ok_gen = false
						else:
							cand.remove_at(best_j)
							cand.remove_at(best_i)
							cand.append(merged)
			"stretch_shrink":
				var ti := clampi(int(floor(mut.next_float() * float(cand.size()))), 0, cand.size() - 1)
				var r := cand[ti]
				var factor := 0.75 + mut.next_float() * 0.50
				var c_r := r.position + r.size * 0.5
				var new_w := r.size.x * (factor if r.size.x >= r.size.y else 1.0)
				var new_h := r.size.y * (factor if r.size.y > r.size.x else 1.0)
				cand[ti] = make_bounds(c_r.x - new_w * 0.5, c_r.y - new_h * 0.5, c_r.x + new_w * 0.5, c_r.y + new_h * 0.5)
			"thickness_jitter":
				var ji := clampi(int(floor(mut.next_float() * float(cand.size()))), 0, cand.size() - 1)
				var r := cand[ji]
				var t_factor := 0.78 + mut.next_float() * 0.48
				var c_r := r.position + r.size * 0.5
				var new_w := r.size.x * (t_factor if r.size.x < r.size.y else 1.0)
				var new_h := r.size.y * (t_factor if r.size.y <= r.size.x else 1.0)
				new_w = maxf(0.16, new_w)
				new_h = maxf(0.16, new_h)
				cand[ji] = make_bounds(c_r.x - new_w * 0.5, c_r.y - new_h * 0.5, c_r.x + new_w * 0.5, c_r.y + new_h * 0.5)

		if not ok_gen:
			continue

		var all_inside := true
		for r in cand:
			if not safe_box.encloses(r):
				all_inside = false
				break
		if not all_inside:
			continue

		var combined: Array[Rect2] = border_fixed.duplicate()
		combined.append_array(cand)
		if _chunk_clearance_ok(combined, area):
			interior = cand
			applied_ops.append(op_name)

	var final_obs: Array[Rect2] = border_fixed.duplicate()
	final_obs.append_array(interior)
	return {"obstacles": final_obs, "ops": applied_ops}


static func _rect_gap(a: Rect2, b: Rect2) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dz := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	return sqrt(dx * dx + dz * dz)


static func _chunk_clearance_ok(obs: Array[Rect2], area: Rect2) -> bool:
	# Enforce >= 1.2 m clear paths between separated walls and full perimeter walkability inside the chunk.
	for i in range(obs.size()):
		for j in range(i + 1, obs.size()):
			var gap := _rect_gap(obs[i], obs[j])
			if gap > 0.02 and gap < 1.22:
				return false

	# 24x24 (0.5 m step) flood-fill inflated by 0.60 m (1.2 m corridor clearance) across chunk area
	var step := 0.5
	var n := 24
	var margin := 0.60
	var blocked := PackedByteArray()
	blocked.resize(n * n)
	blocked.fill(0)

	for b in obs:
		var ix0 := clampi(int(floor((b.position.x - margin - area.position.x) / step)), 0, n - 1)
		var ix1 := clampi(int(floor((b.end.x + margin - area.position.x) / step)), 0, n - 1)
		var iz0 := clampi(int(floor((b.position.y - margin - area.position.y) / step)), 0, n - 1)
		var iz1 := clampi(int(floor((b.end.y + margin - area.position.y) / step)), 0, n - 1)
		for gz in range(iz0, iz1 + 1):
			for gx in range(ix0, ix1 + 1):
				blocked[gz * n + gx] = 1

	var start_idx := -1
	var open_count := 0
	for k in range(n * n):
		if blocked[k] == 0:
			open_count += 1
			if start_idx == -1:
				start_idx = k

	if start_idx == -1:
		return false

	var visited := PackedByteArray()
	visited.resize(n * n)
	visited.fill(0)
	var queue := PackedInt32Array()
	queue.resize(n * n)
	var head := 0
	var tail := 0
	visited[start_idx] = 1
	queue[tail] = start_idx
	tail += 1

	while head < tail:
		var cur := queue[head]
		head += 1
		var gx := cur % n
		var gz := cur / n
		for nb: int in [
			cur - 1 if gx > 0 else -1,
			cur + 1 if gx + 1 < n else -1,
			cur - n if gz > 0 else -1,
			cur + n if gz + 1 < n else -1,
		]:
			if nb >= 0 and blocked[nb] == 0 and visited[nb] == 0:
				visited[nb] = 1
				queue[tail] = nb
				tail += 1

	return tail == open_count


static func _chunk_clearance_ok_tol(obs: Array[Rect2], area: Rect2, margin: float, include_edge_wall: bool = false) -> bool:
	var all_obs: Array[Rect2] = obs.duplicate()
	if include_edge_wall:
		all_obs.append(make_bounds(area.position.x, EDGE_Z - 0.145, area.end.x, EDGE_Z))
	for i in range(all_obs.size()):
		for j in range(i + 1, all_obs.size()):
			var gap := _rect_gap(all_obs[i], all_obs[j])
			if gap > 0.02 and gap < margin * 2.0 + 0.04:
				return false

	var step := 0.5
	var n := 24
	var blocked := PackedByteArray()
	blocked.resize(n * n)
	blocked.fill(0)

	for b in all_obs:
		var ix0 := clampi(int(ceil((b.position.x - margin - area.position.x) / step - 0.5)), 0, n - 1)
		var ix1 := clampi(int(floor((b.end.x + margin - area.position.x) / step - 0.5)), 0, n - 1)
		var iz0 := clampi(int(ceil((b.position.y - margin - area.position.y) / step - 0.5)), 0, n - 1)
		var iz1 := clampi(int(floor((b.end.y + margin - area.position.y) / step - 0.5)), 0, n - 1)
		for gz in range(iz0, iz1 + 1):
			var wz := area.position.y + (float(gz) + 0.5) * step
			for gx in range(ix0, ix1 + 1):
				var wx := area.position.x + (float(gx) + 0.5) * step
				if overlaps_circle(b, wx, wz, margin):
					blocked[gz * n + gx] = 1

	var start_idx := -1
	var open_count := 0
	for k in range(n * n):
		if blocked[k] == 0:
			open_count += 1
			if start_idx == -1:
				start_idx = k
	if start_idx == -1:
		return false

	var visited := PackedByteArray()
	visited.resize(n * n)
	visited.fill(0)
	var queue := PackedInt32Array()
	queue.resize(n * n)
	var head := 0
	var tail := 0
	visited[start_idx] = 1
	queue[tail] = start_idx
	tail += 1

	while head < tail:
		var cur := queue[head]
		head += 1
		var gx := cur % n
		var gz := cur / n
		for nb: int in [
			cur - 1 if gx > 0 else -1,
			cur + 1 if gx + 1 < n else -1,
			cur - n if gz > 0 else -1,
			cur + n if gz + 1 < n else -1,
		]:
			if nb >= 0 and blocked[nb] == 0 and visited[nb] == 0:
				visited[nb] = 1
				queue[tail] = nb
				tail += 1

	return tail == open_count


static func _connect_floating_walls(
	obs: Array[Rect2],
	area: Rect2,
	seed_val: int,
	cx: int,
	cz: int,
	run_clear_lanes: Array[Rect2],
	portal_collars: Array[Rect2],
	spatial_regime: String
) -> Array[Rect2]:
	if obs.is_empty():
		return obs

	var rng := hash_ints(seed_val, CH_V2_CONNECT, cx, cz)
	var cur: Array[Rect2] = obs.duplicate()
	var safe_interior := area.grow(-MUTATE_BORDER_BAND)

	var _is_pillar := func(r: Rect2) -> bool:
		return maxf(r.size.x, r.size.y) <= 0.85 and minf(r.size.x, r.size.y) >= 0.40

	var _hits_lanes := func(r: Rect2) -> bool:
		for l in run_clear_lanes:
			if r.intersects(l.grow(0.25)):
				return true
		for c in portal_collars:
			if r.intersects(c.grow(0.20)):
				return true
		return false

	var _touches_wall := func(pt_box: Rect2, skip_idx: int, list: Array[Rect2]) -> bool:
		var probe := pt_box.grow(0.04)
		for k in range(list.size()):
			if k == skip_idx:
				continue
			if list[k].intersects(probe):
				return true
		return false

	# Pass 1: Snap elongated wall endpoints within 4.6 m along axis to meet perpendicular/collinear walls
	var max_reach := 4.6
	var p1_count := cur.size()
	for idx in range(p1_count):
		var r: Rect2 = cur[idx]
		if _is_pillar.call(r) or maxf(r.size.x, r.size.y) < 0.9:
			continue
		var horiz := r.size.x >= r.size.y

		for dir_sign in [-1.0, 1.0]:
			var end_probe := make_bounds(r.position.x, r.position.y, r.position.x + 0.08, r.end.y) if (horiz and dir_sign < 0.0) else (
				make_bounds(r.end.x - 0.08, r.position.y, r.end.x, r.end.y) if horiz else (
					make_bounds(r.position.x, r.position.y, r.end.x, r.position.y + 0.08) if dir_sign < 0.0 else make_bounds(r.position.x, r.end.y - 0.08, r.end.x, r.end.y)
				)
			)
			if _touches_wall.call(end_probe, idx, cur):
				continue

			var best_dist := max_reach + 0.01
			for j in range(cur.size()):
				if j == idx:
					continue
				var o: Rect2 = cur[j]
				var o_horiz := o.size.x >= o.size.y
				# Never weld shut an intentional collinear doorway gap; snap only to perpendicular wall faces
				if o_horiz == horiz:
					continue
				if horiz:
					if o.end.y <= r.position.y + 0.04 or o.position.y >= r.end.y - 0.04:
						continue
					var d := (r.position.x - o.end.x) if dir_sign < 0.0 else (o.position.x - r.end.x)
					if d > 0.02 and d < best_dist:
						best_dist = d
				else:
					if o.end.x <= r.position.x + 0.04 or o.position.x >= r.end.x - 0.04:
						continue
					var d := (r.position.y - o.end.y) if dir_sign < 0.0 else (o.position.y - r.end.y)
					if d > 0.02 and d < best_dist:
						best_dist = d

			if best_dist > max_reach:
				continue

			var ext_r: Rect2
			if horiz:
				ext_r = make_bounds(r.position.x - best_dist, r.position.y, r.position.x + 0.02, r.end.y) if dir_sign < 0.0 else make_bounds(r.end.x - 0.02, r.position.y, r.end.x + best_dist, r.end.y)
			else:
				ext_r = make_bounds(r.position.x, r.position.y - best_dist, r.end.x, r.position.y + 0.02) if dir_sign < 0.0 else make_bounds(r.position.x, r.end.y - 0.02, r.end.x, r.end.y + best_dist)

			if not area.encloses(ext_r) or _hits_lanes.call(ext_r):
				continue

			var joined := r.merge(ext_r)
			var test_obs: Array[Rect2] = cur.duplicate()
			test_obs[idx] = joined
			var gap_pass := _chunk_clearance_ok_tol(test_obs, area, 0.52, cz == 0)
			var long_needs_door := (maxf(joined.size.x, joined.size.y) > 8.2 and spatial_regime != "TIGHT" and rng.next_float() < 0.55)
			if gap_pass and not long_needs_door:
				cur[idx] = joined
				r = joined
			elif best_dist >= 2.75:
				# Carve a clean 1.65 m doorway in the extended reach so walls stay anchored at both sides without sealing a pocket
				var door_w := lerpf(1.55, 2.05, rng.next_float())
				if best_dist >= door_w + 1.1:
					var stub_a := make_bounds(ext_r.position.x, ext_r.position.y, ext_r.position.x + 0.55, ext_r.end.y) if horiz else make_bounds(ext_r.position.x, ext_r.position.y, ext_r.end.x, ext_r.position.y + 0.55)
					var stub_b := make_bounds(ext_r.end.x - 0.55, ext_r.position.y, ext_r.end.x, ext_r.end.y) if horiz else make_bounds(ext_r.position.x, ext_r.end.y - 0.55, ext_r.end.x, ext_r.end.y)
					var door_obs: Array[Rect2] = cur.duplicate()
					var s_a := r.merge(stub_a) if dir_sign > 0.0 else r.merge(stub_b)
					var s_b := stub_b if dir_sign > 0.0 else stub_a
					door_obs[idx] = s_a
					door_obs.append(s_b)
					if _chunk_clearance_ok_tol(door_obs, area, 0.52, cz == 0):
						cur = door_obs
						r = s_a

	# Pass 2: Any interior elongated wall still floating with 0 connected ends gets a perpendicular return wing
	if spatial_regime != "TIGHT":
		var base_len := cur.size()
		for idx in range(base_len):
			var r: Rect2 = cur[idx]
			if _is_pillar.call(r) or maxf(r.size.x, r.size.y) < 1.3 or not safe_interior.encloses(r):
				continue
			var horiz := r.size.x >= r.size.y
			var thick := r.size.y if horiz else r.size.x
			var probe_a := make_bounds(r.position.x, r.position.y, r.position.x + 0.08, r.end.y) if horiz else make_bounds(r.position.x, r.position.y, r.end.x, r.position.y + 0.08)
			var probe_b := make_bounds(r.end.x - 0.08, r.position.y, r.end.x, r.end.y) if horiz else make_bounds(r.position.x, r.end.y - 0.08, r.end.x, r.end.y)
			if _touches_wall.call(probe_a, idx, cur) or _touches_wall.call(probe_b, idx, cur):
				continue

			var wing_len := lerpf(2.2, 3.8, rng.next_float())
			var use_end_b := rng.next_float() < 0.5
			var perp_sign := -1.0 if rng.next_float() < 0.5 else 1.0
			var wing: Rect2
			if horiz:
				var wx0 := (r.end.x - thick) if use_end_b else r.position.x
				var wz0 := (r.position.y - wing_len) if perp_sign < 0.0 else r.end.y
				var wz1 := r.position.y if perp_sign < 0.0 else (r.end.y + wing_len)
				wing = make_bounds(wx0, wz0, wx0 + thick, wz1)
			else:
				var wz0 := (r.end.y - thick) if use_end_b else r.position.y
				var wx0 := (r.position.x - wing_len) if perp_sign < 0.0 else r.end.x
				var wx1 := r.position.x if perp_sign < 0.0 else (r.end.x + wing_len)
				wing = make_bounds(wx0, wz0, wx1, wz0 + thick)

			if safe_interior.encloses(wing) and not _hits_lanes.call(wing):
				var test_w: Array[Rect2] = cur.duplicate()
				test_w.append(wing)
				if _chunk_clearance_ok_tol(test_w, area, 0.52, cz == 0):
					cur = test_w

	return _merge_collinear_rects(cur)


static func macro_ceiling_y(seed_val: int, mx: int, mz: int) -> float:
	# Every 4x4 macro cell touching the Threshold chunk keeps standard 3.30 m ceiling.
	if is_macro_adjacent_to_threshold(mx, mz):
		return WALL_HEIGHT

	# Check dominant compression balance across the 2x2 sub-regions inside this 4x4 macro cell.
	var tight_count := 0
	var open_count := 0
	for dz in range(2):
		var rz := mz * 2 + dz
		if rz < 0:
			continue
		for dx in range(2):
			var rx := mx * 2 + dx
			var r_name := str(_capped_region_info(seed_val, rx, rz)["regime"])
			if r_name == "TIGHT" or r_name == "MAZE":
				tight_count += 1
			elif r_name == "VISTA" or r_name == "OPEN":
				open_count += 1

	var rng := hash_ints(seed_val, CH_V2_CELL_CEIL, mx, mz)
	var u := rng.next_float()
	if tight_count >= 2:
		return snappedf(lerpf(2.65, 2.95, u), 0.05)
	if open_count >= 2:
		return snappedf(lerpf(3.45, 4.05, u), 0.05)
	return snappedf(lerpf(2.90, 3.65, u), 0.05)


static func _build_stage3b_interruptions(
	seed_val: int,
	cx: int,
	cz: int,
	macro: Vector2i,
	area: Rect2,
	ceiling_y: float,
	spatial_regime: String,
	in_obstacles: Array[Rect2],
	run_walls: Array[Rect2],
	run_clear_lanes: Array[Rect2],
	portal_collars: Array[Rect2]
) -> Dictionary:
	var rng := hash_ints(seed_val, CH_V2_STAGE3B, cx, cz)
	var obs: Array[Rect2] = in_obstacles.duplicate()
	var soffits: Array[Dictionary] = []
	var columns: Array[Rect2] = []
	var slots: Array[Dictionary] = []

	# 1. Border fascia soffits hiding every ceiling step across macro-cell borders.
	# Owned strictly by the higher-ceiling chunk side along the full 12 m shared edge.
	var lx := cx - macro.x * MACRO_CHUNKS
	var lz := cz - macro.y * MACRO_CHUNKS
	var fascia_thick := 0.22
	if lx == 0:
		var w_ceil := macro_ceiling_y(seed_val, macro.x - 1, macro.y)
		if ceiling_y > w_ceil + 0.005:
			soffits.append({
				"rect": make_bounds(area.position.x, area.position.y, area.position.x + fascia_thick, area.end.y),
				"y_low": w_ceil - 0.02,
				"y_high": ceiling_y + 0.05,
				"collider": (w_ceil - 0.02) < 2.10,
			})
	if lx == MACRO_CHUNKS - 1:
		var e_ceil := macro_ceiling_y(seed_val, macro.x + 1, macro.y)
		if ceiling_y > e_ceil + 0.005:
			soffits.append({
				"rect": make_bounds(area.end.x - fascia_thick, area.position.y, area.end.x, area.end.y),
				"y_low": e_ceil - 0.02,
				"y_high": ceiling_y + 0.05,
				"collider": (e_ceil - 0.02) < 2.10,
			})
	if lz == 0 and cz > 0:
		var s_ceil := macro_ceiling_y(seed_val, macro.x, macro.y - 1)
		if ceiling_y > s_ceil + 0.005:
			soffits.append({
				"rect": make_bounds(area.position.x, area.end.y - fascia_thick, area.end.x, area.end.y),
				"y_low": s_ceil - 0.02,
				"y_high": ceiling_y + 0.05,
				"collider": (s_ceil - 0.02) < 2.10,
			})
	if lz == MACRO_CHUNKS - 1:
		var n_ceil := macro_ceiling_y(seed_val, macro.x, macro.y + 1)
		if ceiling_y > n_ceil + 0.005:
			soffits.append({
				"rect": make_bounds(area.position.x, area.position.y, area.end.x, area.position.y + fascia_thick),
				"y_low": n_ceil - 0.02,
				"y_high": ceiling_y + 0.05,
				"collider": (n_ceil - 0.02) < 2.10,
			})

	# 2. Extract any existing 0.54 m square pillar blocks into architectural columns (rendered with PILLAR scenes).
	var remaining_obs: Array[Rect2] = []
	for box: Rect2 in obs:
		if spatial_regime != "MAZE" and absf(box.size.x - 0.54) < 0.06 and absf(box.size.y - 0.54) < 0.06:
			columns.append(box)
		else:
			remaining_obs.append(box)
	obs = remaining_obs

	var _all_walk_blockers := func(extra: Array[Rect2]) -> Array[Rect2]:
		var list := obs.duplicate()
		list.append_array(columns)
		list.append_array(extra)
		return list

	var _col_pos_ok := func(col_r: Rect2, cur_cols: Array[Rect2]) -> bool:
		if not area.grow(-1.05).encloses(col_r):
			return false
		var grow_r := col_r.grow(0.95)
		for b in obs:
			if b.intersects(grow_r):
				return false
		for c in cur_cols:
			if c.intersects(col_r.grow(1.15)):
				return false
		for pc in portal_collars:
			if pc.intersects(col_r.grow(0.35)):
				return false
		for cl in run_clear_lanes:
			if cl.intersects(col_r.grow(0.25)):
				return false
		return true

	# 3. Wall-to-column continuation rows & hall-entry column lines + open-region colonnades.
	var colonnade_rows: Array[Array] = []
	if spatial_regime == "NORMAL" or spatial_regime == "OPEN" or spatial_regime == "VISTA":
		var safe_col_zone := area.grow(-1.15)
		# Check Stage 2 run walls ending inside an open/normal chunk to extend along a column line.
		var try_run_cols := (not run_walls.is_empty()) and (rng.next_float() < (0.68 if spatial_regime != "NORMAL" else 0.45))
		if try_run_cols:
			for rw: Rect2 in run_walls:
				if columns.size() >= 6:
					break
				var r_horiz := rw.size.x >= rw.size.y
				if maxf(rw.size.x, rw.size.y) < 1.2:
					continue
				# Try extending from either end of the run wall if inside the chunk
				for end_sign: float in [1.0, -1.0]:
					var start_pt: Vector2
					var step_dir: Vector2
					if r_horiz:
						var ex := rw.end.x if end_sign > 0.0 else rw.position.x
						if absf(ex - area.position.x) < 1.8 or absf(area.end.x - ex) < 1.8:
							continue
						start_pt = Vector2(ex, rw.position.y + rw.size.y * 0.5)
						step_dir = Vector2(end_sign, 0.0)
					else:
						var ez := rw.end.y if end_sign > 0.0 else rw.position.y
						if absf(ez - area.position.y) < 1.8 or absf(area.end.y - ez) < 1.8:
							continue
						start_pt = Vector2(rw.position.x + rw.size.x * 0.5, ez)
						step_dir = Vector2(0.0, end_sign)

					var pitch := lerpf(2.35, 2.95, rng.next_float())
					var row_pts: Array[Rect2] = []
					for ki in range(1, 4):
						var cp := start_pt + step_dir * (pitch * float(ki))
						var cr := make_bounds(cp.x - 0.27, cp.y - 0.27, cp.x + 0.27, cp.y + 0.27)
						if not safe_col_zone.encloses(cr):
							break
						if _col_pos_ok.call(cr, row_pts):
							row_pts.append(cr)
					if row_pts.size() >= 2:
						var cand_all: Array[Rect2] = _all_walk_blockers.call(row_pts)
						if _chunk_clearance_ok_tol(cand_all, area, 0.52, cz == 0):
							columns.append_array(row_pts)
							colonnade_rows.append(row_pts)
							break

		# Add structured colonnade rows in OPEN / VISTA / sparse NORMAL rooms (targets large open regions).
		var is_sparse := obs.size() <= 3
		var want_colonnade := (
			(spatial_regime == "VISTA" and rng.next_float() < 0.62)
			or (spatial_regime == "OPEN" and rng.next_float() < 0.52)
			or (spatial_regime == "NORMAL" and is_sparse and rng.next_float() < 0.34)
		)
		if want_colonnade and columns.size() < 4:
			var center := area.position + area.size * 0.5
			var along_x := rng.next_float() < 0.5
			var n_cols := 3 if rng.next_float() < 0.65 else 2
			var col_pitch := lerpf(2.5, 3.3, rng.next_float())
			var cross_off := (rng.next_float() * 2.0 - 1.0) * 2.4
			var row_rects: Array[Rect2] = []
			for ci in range(n_cols):
				var t := (float(ci) - float(n_cols - 1) * 0.5) * col_pitch
				var p := Vector2(center.x + t, center.y + cross_off) if along_x else Vector2(center.x + cross_off, center.y + t)
				var cr := make_bounds(p.x - 0.27, p.y - 0.27, p.x + 0.27, p.y + 0.27)
				if _col_pos_ok.call(cr, row_rects):
					row_rects.append(cr)
			if row_rects.size() >= 2:
				var cand_all: Array[Rect2] = _all_walk_blockers.call(row_rects)
				if _chunk_clearance_ok_tol(cand_all, area, 0.52, cz == 0):
					columns.append_array(row_rects)
					colonnade_rows.append(row_rects)

	# 4. Low sightline slots in NORMAL and OPEN chunks (replace interior full-height wall with dado + header).
	if (spatial_regime == "NORMAL" or spatial_regime == "OPEN") and ceiling_y >= 2.85:
		var slot_budget := 2 if spatial_regime == "NORMAL" else 1
		var new_obs: Array[Rect2] = []
		var safe_slot_area := area.grow(-1.05)
		var hdr_low := clampf(ceiling_y - 0.90, 2.15, ceiling_y - 0.25)
		for wr: Rect2 in obs:
			var span := maxf(wr.size.x, wr.size.y)
			var thick := minf(wr.size.x, wr.size.y)
			var eligible := (
				slots.size() < slot_budget * 2
				and span >= 2.2
				and thick <= 0.48
				and safe_slot_area.encloses(wr)
			)
			if eligible:
				for pc in portal_collars:
					if pc.intersects(wr.grow(0.15)):
						eligible = false
						break
			if eligible and rng.next_float() < 0.36:
				slots.append({"rect": wr, "y_low": 0.0, "y_high": 1.15})
				slots.append({"rect": wr, "y_low": hdr_low, "y_high": ceiling_y})
			else:
				new_obs.append(wr)
		obs = new_obs

	# 5. Dropped-ceiling interior soffits (y_low >= 2.15 m so floor circulation remains completely unobstructed).
	var center_pt := area.position + area.size * 0.5
	var _add_interior_soffit := func(r: Rect2, y_lo: float, y_hi: float) -> void:
		if y_hi - y_lo < 0.14:
			return
		var clipped := r.intersection(area.grow(-0.24))
		if clipped.size.x < 0.35 or clipped.size.y < 0.35:
			return
		soffits.append({
			"rect": clipped,
			"y_low": y_lo,
			"y_high": y_hi,
			"collider": y_lo < 2.10,
		})

	# Beam header crowning any generated colonnade row.
	for row: Array in colonnade_rows:
		if row.size() >= 2 and rng.next_float() < 0.68 and ceiling_y >= 2.85:
			var merged_row: Rect2 = row[0] as Rect2
			for k in range(1, row.size()):
				merged_row = merged_row.merge(row[k] as Rect2)
			var beam_r := merged_row.grow(0.06)
			var b_lo := clampf(ceiling_y - lerpf(0.45, 0.72, rng.next_float()), 2.22, ceiling_y - 0.22)
			_add_interior_soffit.call(beam_r, b_lo, ceiling_y)

	# Large-open-region dropped ceiling bays & bulkheads (VISTA / OPEN / sparse NORMAL).
	if ceiling_y >= 2.85 and (spatial_regime == "VISTA" or spatial_regime == "OPEN" or (spatial_regime == "NORMAL" and obs.size() <= 3)):
		var bay_chance := 0.68 if spatial_regime == "VISTA" else (0.58 if spatial_regime == "OPEN" else 0.38)
		if rng.next_float() < bay_chance:
			var horiz := rng.next_float() < 0.5
			var span_len := lerpf(6.2, 9.8, rng.next_float())
			var depth := lerpf(1.5, 2.5, rng.next_float())
			var off_perp := (rng.next_float() * 2.0 - 1.0) * 2.6
			var s_rect := make_bounds(
				center_pt.x - span_len * 0.5, center_pt.y + off_perp - depth * 0.5,
				center_pt.x + span_len * 0.5, center_pt.y + off_perp + depth * 0.5
			) if horiz else make_bounds(
				center_pt.x + off_perp - depth * 0.5, center_pt.y - span_len * 0.5,
				center_pt.x + off_perp + depth * 0.5, center_pt.y + span_len * 0.5
			)
			var s_lo := clampf(ceiling_y - lerpf(0.48, 0.85, rng.next_float()), 2.25, ceiling_y - 0.22)
			_add_interior_soffit.call(s_rect, s_lo, ceiling_y)

			# Occasional parallel second soffit bay in tall ceilings (gives stepped ceiling coffer feel).
			if ceiling_y >= 3.40 and rng.next_float() < 0.45:
				var off2 := -off_perp if absf(off_perp) > 1.3 else (2.8 if off_perp < 0.0 else -2.8)
				var s2_rect := make_bounds(
					center_pt.x - span_len * 0.45, center_pt.y + off2 - depth * 0.45,
					center_pt.x + span_len * 0.45, center_pt.y + off2 + depth * 0.45
				) if horiz else make_bounds(
					center_pt.x + off2 - depth * 0.45, center_pt.y - span_len * 0.45,
					center_pt.x + off2 + depth * 0.45, center_pt.y + span_len * 0.45
				)
				_add_interior_soffit.call(s2_rect, clampf(s_lo + 0.12, 2.30, ceiling_y - 0.20), ceiling_y)
	elif ceiling_y >= 2.75 and (spatial_regime == "TIGHT" or spatial_regime == "MAZE"):
		# Compression soffit baffles/lintels in taller tight/maze bays.
		if rng.next_float() < 0.42:
			var horiz := rng.next_float() < 0.5
			var baffle_w := lerpf(0.85, 1.55, rng.next_float())
			var baffle_len := lerpf(4.2, 8.6, rng.next_float())
			var off := (rng.next_float() * 2.0 - 1.0) * 2.4
			var br := make_bounds(
				center_pt.x - baffle_len * 0.5, center_pt.y + off - baffle_w * 0.5,
				center_pt.x + baffle_len * 0.5, center_pt.y + off + baffle_w * 0.5
			) if horiz else make_bounds(
				center_pt.x + off - baffle_w * 0.5, center_pt.y - baffle_len * 0.5,
				center_pt.x + off + baffle_w * 0.5, center_pt.y + baffle_len * 0.5
			)
			var b_lo := clampf(ceiling_y - lerpf(0.35, 0.55, rng.next_float()), 2.25, ceiling_y - 0.20)
			_add_interior_soffit.call(br, b_lo, ceiling_y)

	return {
		"obstacles": obs,
		"soffits": soffits,
		"columns": columns,
		"slots": slots,
	}
