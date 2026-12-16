class_name DenBuilder
extends Node3D

## Builds the authored Return Desk room at origin with PBR materials and hero GLB props.

const DESK_SCENE := preload("res://assets/models/return_desk.glb")
const CHAIR_SCENE := preload("res://assets/models/return_chair.glb")
const NOTEBOOK_SCENE := preload("res://assets/models/open_notebook.glb")
const DOORFRAME_SCENE := preload("res://assets/models/threshold_doorframe_baseboard.glb")
const DOORFRAME_PLAIN_SCENE := preload("res://assets/models/threshold_doorframe_plain.glb")
const WALL_BASEBOARD_SCENE := preload("res://assets/models/wall_segment_baseboard.glb")
const WALL_PLAIN_SCENE := preload("res://assets/models/wall_segment_plain.glb")
const PILLAR_BASEBOARD_SCENE := preload("res://assets/models/pillar_baseboard.glb")
const PILLAR_PLAIN_SCENE := preload("res://assets/models/pillar_plain.glb")
const FIXTURE_SCENE := preload("res://assets/models/fluorescent_fixture.glb")


var window_dimensions := Vector4.ZERO


func build(mats: MaterialLibrary, settings: Dictionary = preload("res://scripts/den_settings.gd").defaults()) -> void:
	var half_x := FieldRNG.DEN_HALF_X
	var edge_z := FieldRNG.EDGE_Z
	var south_z := FieldRNG.DEN_SOUTH
	var h := FieldRNG.WALL_HEIGHT
	var door_half := FieldRNG.DOOR_HALF

	var floor_rect := FieldRNG.make_bounds(-half_x, edge_z, half_x, south_z)
	add_slab(self, "DenFloor", floor_rect, -0.05, 0.0, mats.den_carpet, true)
	add_slab(self, "DenCeiling", floor_rect, h, h + 0.05, mats.ceiling_grid_den, true)

	# West, East, and South walls of the Den
	add_wall(self, "WallWest", FieldRNG.make_bounds(-half_x - 0.14, edge_z, -half_x + 0.08, south_z), 0.0, h, mats.den_plaster, mats.trim_den, true)
	add_wall(self, "WallEast", FieldRNG.make_bounds(half_x - 0.08, edge_z, half_x + 0.14, south_z), 0.0, h, mats.den_plaster, mats.trim_den, true)
	add_wall(self, "WallSouth", FieldRNG.make_bounds(-half_x - 0.14, south_z - 0.11, half_x + 0.14, south_z + 0.09), 0.0, h, mats.den_plaster, mats.trim_den, true)

	# Threshold doorway split: Field yellow wall on North face, Den plaster on South face
	add_wall(self, "ThreshFieldWall_-6.0", FieldRNG.make_bounds(-6.0, edge_z - 0.145, -door_half, edge_z), 0, h, mats.field_yellow_wall, mats.trim_field, true)
	add_wall(self, "ThreshDenWall_-6.0", FieldRNG.make_bounds(-half_x, edge_z, -door_half, edge_z + 0.13), 0, h, mats.den_plaster, mats.trim_den, true)
	set_window(mats, settings)

	# Lintel above doorway (y = 2.16..WALL_HEIGHT)
	add_wall(self, "ThreshLintelField", FieldRNG.make_bounds(-door_half, edge_z - 0.145, door_half, edge_z), 2.16, h, mats.field_yellow_wall, mats.trim_field, false)
	add_wall(self, "ThreshLintelDen", FieldRNG.make_bounds(-door_half, edge_z, door_half, edge_z + 0.13), 2.16, h, mats.den_plaster, mats.trim_den, false)

	# Doorframe hero prop
	var doorframe := DOORFRAME_SCENE.instantiate() as Node3D
	doorframe.name = "ThresholdDoorframe"
	doorframe.position = Vector3(0.0, 0.0, edge_z - 0.0075)
	add_child(doorframe)

	# Return Desk hero prop + collision matching HTML bounds [0.94..2.61, -3.015..-2.245]
	var desk := DESK_SCENE.instantiate() as Node3D
	desk.name = "ReturnDesk"
	desk.position = Vector3(1.775, 0.0, -2.63)
	add_child(desk)
	add_collider(self, "DeskCollider", FieldRNG.make_bounds(0.94, -3.015, 2.61, -2.245), 0.0, 0.77)

	# Return Chair hero prop + collision matching HTML bounds [1.56..2.02, -2.41..-1.98]
	var chair := CHAIR_SCENE.instantiate() as Node3D
	chair.name = "ReturnChair"
	chair.position = Vector3(1.79, 0.0, -2.195)
	add_child(chair)
	add_collider(self, "ChairCollider", FieldRNG.make_bounds(1.56, -2.41, 2.02, -1.98), 0.0, 0.90)

	# Open Notebook resting on desk top at NOTE_POSITION = (1.77, -2.62)
	var notebook := NOTEBOOK_SCENE.instantiate() as Node3D
	notebook.name = "OpenNotebook"
	notebook.position = Vector3(FieldRNG.NOTE_POSITION.x, 0.770, FieldRNG.NOTE_POSITION.y)
	add_child(notebook)

	# Single warm overhead Den fixture casting a quiet, focused pool over desk/center
	add_lamp(self, "DenLampFront", 0.90, -1.55, false, 1.28, Color(1.0, 0.94, 0.79), mats.fixture_diffuser_den, true, true)


func set_window(mats: MaterialLibrary, v: Dictionary) -> void:
	var dimensions := Vector4(v.center, v.width, v.height, v.sill)
	if dimensions == window_dimensions:
		return
	window_dimensions = dimensions
	var previous := get_node_or_null("WindowBay")
	if previous:
		remove_child(previous)
		previous.queue_free()
	var bay := Node3D.new()
	bay.name = "WindowBay"
	add_child(bay)
	# Both faces look into the same streamed scene. Keep the doorway untouched.
	var z := FieldRNG.EDGE_Z
	var left: float = v.center - v.width * 0.5
	var right: float = v.center + v.width * 0.5
	var bottom: float = v.sill
	var top: float = bottom + v.height
	const BORDER := 0.045
	for field_side in [false, true]:
		var start := z - 0.145 if field_side else z
		var end := z if field_side else z + 0.13
		var outer := 6.0 if field_side else FieldRNG.DEN_HALF_X
		var wall := mats.field_yellow_wall if field_side else mats.den_plaster
		var trim := mats.trim_field if field_side else mats.trim_den
		var prefix := "ThreshFieldWall" if field_side else "ThreshDenWall"
		var l := left - BORDER
		var r := right + BORDER
		var h := FieldRNG.WALL_HEIGHT
		add_wall(bay, prefix + "Left", FieldRNG.make_bounds(FieldRNG.DOOR_HALF, start, l, end), 0, h, wall, trim, true)
		add_wall(bay, prefix + "Right", FieldRNG.make_bounds(r, start, outer, end), 0, h, wall, trim, true)
		var middle := FieldRNG.make_bounds(l, start, r, end)
		add_wall(bay, prefix + "Lower", middle, 0, bottom - BORDER, wall, trim, true)
		add_slab(bay, prefix + "Upper", middle, top + BORDER, h, wall, true)
	var surround := FieldRNG.make_bounds(left - BORDER, z - 0.16, right + BORDER, z + 0.15)
	add_slab(bay, "DenWindowSill", surround, bottom - BORDER, bottom, mats.trim_den, true)
	add_slab(bay, "DenWindowHead", surround, top, top + BORDER, mats.trim_den, true)
	add_slab(bay, "DenWindowLeft", FieldRNG.make_bounds(left - BORDER, z - 0.16, left, z + 0.15), bottom, top, mats.trim_den, true)
	add_slab(bay, "DenWindowRight", FieldRNG.make_bounds(right, z - 0.16, right + BORDER, z + 0.15), bottom, top, mats.trim_den, true)
	mats.apply_surfaces(bay)


static func add_slab(
	parent: Node3D,
	node_name: String,
	rect: Rect2,
	y_low: float,
	y_high: float,
	mat: Material,
	with_collider: bool
) -> MeshInstance3D:
	var size := Vector3(rect.size.x, y_high - y_low, rect.size.y)
	var center := Vector3(rect.position.x + size.x * 0.5, (y_low + y_high) * 0.5, rect.position.y + size.z * 0.5)

	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = center
	parent.add_child(mi)

	if with_collider:
		add_collider(parent, node_name + "_Col", rect, y_low, y_high)
	return mi


static func add_wall(
	parent: Node3D,
	node_name: String,
	rect: Rect2,
	y_low: float,
	y_high: float,
	wall_mat: Material,
	trim_mat: Material,
	add_trim_and_col: bool,
	has_baseboard: bool = true
) -> void:
	add_slab(parent, node_name, rect, y_low, y_high, wall_mat, add_trim_and_col)
	if add_trim_and_col and has_baseboard and y_low <= 0.001:
		var trim_rect := Rect2(rect.position - Vector2(0.014, 0.014), rect.size + Vector2(0.028, 0.028))
		add_slab(parent, node_name + "_Trim", trim_rect, 0.0, 0.115, trim_mat, false)


static func add_collider(parent: Node3D, node_name: String, rect: Rect2, y_low: float, y_high: float) -> void:
	var size := Vector3(rect.size.x, y_high - y_low, rect.size.y)
	var center := Vector3(rect.position.x + size.x * 0.5, (y_low + y_high) * 0.5, rect.position.y + size.z * 0.5)
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = center
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)


static func add_oddity(
	parent: Node3D,
	node_name: String,
	oddity: Dictionary,
	mats: MaterialLibrary,
	has_baseboard: bool,
	ceiling_y: float = FieldRNG.WALL_HEIGHT
) -> void:
	var kind := str(oddity.get("kind", ""))
	if kind == "lone_chair":
		var chair := CHAIR_SCENE.instantiate() as Node3D
		chair.name = node_name + "_Chair"
		chair.position = Vector3(float(oddity.get("x", 0.0)), 0.0, float(oddity.get("z", 0.0)))
		chair.rotation.y = float(oddity.get("yaw", 0.0))
		parent.add_child(chair)
		if bool(oddity.get("has_collider", true)) and oddity.has("rect"):
			add_collider(parent, node_name + "_ChairCol", oddity["rect"] as Rect2, 0.0, 0.895)
	elif kind == "wrong_scale_doorway":
		var width_scale := float(oddity.get("width_scale", 1.0))
		var height_scale := float(oddity.get("height_scale", 1.0))
		var depth_scale := float(oddity.get("depth_scale", 1.0))
		var frame_scene := DOORFRAME_SCENE if has_baseboard else DOORFRAME_PLAIN_SCENE
		var frame := frame_scene.instantiate() as Node3D
		frame.name = node_name + "_Doorframe"
		frame.position = Vector3(float(oddity.get("x", 0.0)), 0.0, float(oddity.get("z", 0.0)))
		frame.rotation.y = float(oddity.get("yaw", 0.0))
		frame.scale = Vector3(width_scale, height_scale, depth_scale)
		parent.add_child(frame)

		var frame_top := 2.22 * height_scale
		var opening_top := float(oddity.get("lintel_y_low", 2.16 * height_scale))
		var wall_top := float(oddity.get("lintel_y_high", ceiling_y))
		var collides := bool(oddity.get("has_collider", true))
		var jambs: Array = oddity.get("jambs", [])
		for i in range(jambs.size()):
			var jamb: Rect2 = jambs[i]
			if collides:
				add_collider(parent, "%s_JambCol_%d" % [node_name, i], jamb, 0.0, frame_top)
			if wall_top > frame_top:
				add_wall(parent, "%s_UpperJamb_%d" % [node_name, i], jamb, frame_top, wall_top, mats.field_yellow_wall, mats.trim_field, collides, has_baseboard)
		if oddity.has("lintel_rect"):
			var lintel: Rect2 = oddity["lintel_rect"]
			# The frame supplies the visible trim below its top. Its solid lintel
			# and the yellow wall above share one continuous physical header.
			if collides and wall_top > opening_top:
				add_collider(parent, node_name + "_LintelCol", lintel, opening_top, wall_top)
			if wall_top > frame_top:
				add_wall(parent, node_name + "_Header", lintel, frame_top, wall_top, mats.field_yellow_wall, mats.trim_field, false, has_baseboard)
	elif kind == "carpet_wear_dead_end" or kind == "carpet_wear_to_wall":
		if oddity.has("rect"):
			add_slab(parent, node_name + "_CarpetWear", oddity["rect"] as Rect2, 0.001, 0.003, mats.field_carpet_wear, false)
	elif kind == "wrong_scale_doorframe":
		# Preserve support for the earlier optional standalone-frame plan shape.
		var scale_value := float(oddity.get("scale", 0.72))
		var frame_scene := DOORFRAME_SCENE if has_baseboard else DOORFRAME_PLAIN_SCENE
		var frame := frame_scene.instantiate() as Node3D
		frame.name = node_name + "_Doorframe"
		frame.position = Vector3(float(oddity.get("x", 0.0)), 0.0, float(oddity.get("z", 0.0)))
		frame.rotation.y = float(oddity.get("yaw", 0.0))
		frame.scale = Vector3.ONE * scale_value
		parent.add_child(frame)
		if bool(oddity.get("has_collider", true)) and oddity.has("rect"):
			add_collider(parent, node_name + "_DoorCol", oddity["rect"] as Rect2, 0.0, 2.22 * scale_value)


static func add_lamp(
	parent: Node3D,
	node_name: String,
	x: float,
	z: float,
	long_z: bool,
	power: float,
	color: Color,
	diffuser_mat: Material,
	enable_shadows: bool,
	is_lit: bool = true,
	ceiling_y: float = FieldRNG.WALL_HEIGHT
) -> void:
	var fixture := FIXTURE_SCENE.instantiate() as Node3D
	fixture.name = node_name
	fixture.position = Vector3(x, ceiling_y, z)
	if long_z:
		fixture.rotation.y = PI * 0.5
	_configure_fixture_meshes(fixture, diffuser_mat)
	parent.add_child(fixture)
	var safe_diffuser := diffuser_mat if diffuser_mat != null else StandardMaterial3D.new()
	_configure_fixture_meshes(fixture, safe_diffuser)
	if not is_lit or power <= 0.01:
		return

	var light := OmniLight3D.new()
	light.name = node_name + "_Light"
	light.position = Vector3(x, ceiling_y - 0.24, z)
	light.light_color = color
	light.light_energy = power * 1.45
	light.light_size = 0.42
	light.omni_range = 12.0
	light.omni_attenuation = 1.45
	light.shadow_enabled = enable_shadows
	light.shadow_bias = 0.08
	light.shadow_normal_bias = 1.55
	light.distance_fade_enabled = true
	light.distance_fade_begin = 30.0
	light.distance_fade_shadow = 18.0
	light.distance_fade_length = 10.0
	parent.add_child(light)

	var hum := AudioStreamPlayer3D.new()
	hum.name = node_name + "_Hum"
	hum.position = Vector3(x, ceiling_y - 0.12, z)
	hum.stream = RoomAudio.get_fluorescent_loop_stream()
	hum.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	hum.unit_size = 2.0
	hum.max_distance = 11.0
	var base_db := -27.2 + clampf((power - 0.6) * 3.0, -3.0, 2.5)
	hum.volume_db = base_db
	hum.set_meta(&"base_volume_db", base_db)
	hum.set_meta(&"occ_blend", 0.0)
	hum.bus = &"FixturesDirect"
	hum.add_to_group(&"fluorescent_hum")
	hum.pitch_scale = clampf(0.998 + fmod(absf(x * 0.13 + z * 0.07), 0.004), 0.998, 1.002)
	var phase_offset := fmod(absf(x * 0.37 + z * 0.53), 1.9)
	hum.tree_entered.connect(func() -> void: hum.play(phase_offset), CONNECT_ONE_SHOT)
	parent.add_child(hum)


static func _configure_fixture_meshes(root: Node, diffuser_mat: Material) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null and mi.mesh.get_surface_count() >= 2:
			mi.set_surface_override_material(1, diffuser_mat)
	for child in root.get_children():
		_configure_fixture_meshes(child, diffuser_mat)
		
static func add_column(
	parent: Node3D,
	node_name: String,
	col_box: Rect2,
	y_low: float,
	y_high: float,
	wall_mat: Material,
	trim_mat: Material,
	has_baseboard: bool = true,
	with_collider: bool = true
) -> void:
	var safe_wall_mat := wall_mat if wall_mat != null else StandardMaterial3D.new()
	add_slab(parent, node_name, col_box, y_low, y_high, safe_wall_mat, with_collider)
	if has_baseboard and y_low <= 0.001:
		var safe_trim_mat := trim_mat if trim_mat != null else safe_wall_mat
		var trim_rect := Rect2(
			col_box.position - Vector2(0.014, 0.014),
			col_box.size + Vector2(0.028, 0.028)
		)
		add_slab(parent, node_name + "_Trim", trim_rect, 0.0, 0.115, safe_trim_mat, false)
