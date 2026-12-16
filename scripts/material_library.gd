class_name MaterialLibrary
extends RefCounted

## The empty palette selects the original textured materials.
const CLAY_SHADER := preload("res://assets/shaders/matcap_clay.gdshader")
const ROLES := [&"den_carpet", &"field_carpet", &"field_carpet_wear", &"den_plaster",
	&"field_yellow_wall", &"ceiling_grid_den", &"ceiling_grid_field", &"trim_den", &"trim_field"]
const SURFACE_ROLES := {
	"desk_metal": "metal", "chair_metal": "metal", "doorframe_wood": "trim_den",
	"baseboard_wood": "trim_field"
}
var _clay: Dictionary = {}

const CARPET_SHADER := preload("res://assets/shaders/carpet_pile.gdshader")
const CEILING_SHADER := preload("res://assets/shaders/acoustic_ceiling.gdshader")
const DIFFUSER_SHADER := preload("res://assets/shaders/fluorescent_diffuser.gdshader")
const PLASTER_SHADER := preload("res://assets/shaders/wall_pillar_plaster.gdshader")

var den_carpet: ShaderMaterial
var field_carpet: ShaderMaterial
var field_carpet_wear: ShaderMaterial
var den_plaster: Material
var field_yellow_wall: ShaderMaterial
var ceiling_grid_den: ShaderMaterial
var ceiling_grid_field: ShaderMaterial
var trim_den: Material
var trim_field: Material
var fixture_diffuser_den: ShaderMaterial

var _diff_base: Texture2D
var _diff_norm: Texture2D
var _diff_rough: Texture2D


func _init(palette: Dictionary = preload("res://scripts/material_packs.gd").PALETTE) -> void:
	if palette.is_empty():
		_build_original()
	else:
		_build_clay(palette)
	for role in ROLES:
		get(role).set_meta(&"surface_role", role)


func _build_clay(palette: Dictionary) -> void:
	# Bake one small, soft-lit sphere and one repeatable grain tile per pack.
	var sphere := Image.create(128, 128, false, Image.FORMAT_R8)
	var grain := Image.create(128, 128, false, Image.FORMAT_R8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23117
	var key := Vector3(-0.46, 0.72, 0.52).normalized()
	for y in 128:
		for x in 128:
			var p := (Vector2(x, y) - Vector2(63.5, 63.5)) / 63.5
			var n := Vector3(p.x, -p.y, sqrt(maxf(0.0, 1.0 - p.length_squared()))).normalized()
			var light := 0.36 + 0.46 * n.dot(key) + 0.16 * pow(1.0 - n.z, 3.0)
			sphere.set_pixel(x, y, Color(clampf(light, 0.12, 1.0), 0, 0))
			grain.set_pixel(x, y, Color(rng.randf(), 0, 0))
	grain.generate_mipmaps()
	var capture := ImageTexture.create_from_image(sphere)
	var tile := ImageTexture.create_from_image(grain)
	for role in palette:
		var mat := ShaderMaterial.new()
		mat.shader = CLAY_SHADER
		mat.set_shader_parameter("matcap", capture)
		mat.set_shader_parameter("grain", tile)
		mat.set_shader_parameter("tint", Color.html(palette[role]))
		_clay[role] = mat
	for role in ROLES:
		set(role, _clay[role])
	fixture_diffuser_den = make_diffuser_material(false, 0.005, 0.0)


func update_tint(role: String, tint: Color) -> void:
	if _clay.has(role):
		_clay[role].set_shader_parameter("tint", tint)


# Repeated instances share the asset filename. Instance identity remains the node path.
static func asset_tag(mi: MeshInstance3D) -> String:
	var part := str(mi.name)
	if part.begins_with("DenWindow"):
		return "den_window"
	if mi.material_override != null and mi.material_override.has_meta(&"surface_role"):
		if part.ends_with("_Trim"):
			return str(mi.material_override.get_meta(&"surface_role"))
		for prefix in ["Column", "Soffit", "Slot"]:
			if part.begins_with(prefix):
				return "field_" + prefix.to_lower()
		if part.begins_with("ThreshLintel") or part.ends_with("_Header"):
			return "door_lintel"
		return str(mi.material_override.get_meta(&"surface_role"))
	# Imported model names stay stable even after a pack overrides the surface.
	match part:
		"ThresholdDoorframe":
			return "threshold_doorframe_baseboard" if mi.mesh.get_surface_count() > 1 else "threshold_doorframe_plain"
		"FluorescentFixture":
			return "fluorescent_fixture"
		_:
			return part.to_snake_case()


# Apply GLB overrides per instance. Keep imported meshes and their embedded
# materials intact so the original pack can be restored without re-streaming.
func apply_surfaces(root: Node, switching: bool = false) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.has_meta(&"asset_tag"):
			mi.set_meta(&"asset_tag", asset_tag(mi))
			mi.add_to_group(&"pack_placeholders")
		if _clay.is_empty() and not switching:
			continue
		if mi.material_override != null:
			if switching and mi.material_override.has_meta(&"surface_role"):
				mi.material_override = get(mi.material_override.get_meta(&"surface_role"))
			continue
		for i in mi.mesh.get_surface_count():
			var source := mi.mesh.surface_get_material(i)
			if source == null:
				continue
			var role := source.resource_name
			if role == "fixture_diffuser":
				if switching:
					var old := mi.get_surface_override_material(i) as ShaderMaterial
					if old == null or not old.has_meta(&"field"):
						continue
					mi.set_surface_override_material(i, make_diffuser_material(old.get_meta(&"field"),
						old.get_shader_parameter("flicker_amount"), old.get_shader_parameter("flicker_seed"),
						old.get_shader_parameter("is_lit")))
			else:
				mi.set_surface_override_material(i, _clay.get(SURFACE_ROLES.get(role, role)))


func _build_original() -> void:
	var macro_noise := _make_macro_noise()
	den_carpet = _make_carpet(Color(1.0, 1.0, 1.0), macro_noise)
	field_carpet = _make_carpet(Color(0.98, 0.84, 0.52), macro_noise)
	field_carpet_wear = _make_carpet(Color(0.68, 0.56, 0.34), macro_noise)

	den_plaster = _make_pbr(
		"res://assets/materials/den_plaster",
		Color(1.0, 1.0, 1.0),
		Vector3(0.50, 0.50, 0.50),
		0.65,
		0.30
	)
	field_yellow_wall = _make_plaster_shader(
		"res://assets/materials/field_yellow_wall",
		Color(1.0, 1.0, 1.0),
		Color(0.86, 0.76, 0.54),
		0.55,
		0.38,
		0.15
	)
	ceiling_grid_den = _make_ceiling(Color(1.0, 0.99, 0.96))
	ceiling_grid_field = _make_ceiling(Color(1.0, 0.94, 0.74))

	trim_den = _make_pbr(
		"res://assets/materials/trim_wood_metal",
		Color(1.0, 1.0, 1.0),
		Vector3(1.2, 1.2, 1.2),
		0.70,
		0.35
	)
	trim_field = _make_pbr(
		"res://assets/materials/trim_wood_metal",
		Color(0.95, 0.90, 0.80),
		Vector3(1.2, 1.2, 1.2),
		0.70,
		0.35
	)

	_diff_base = load("res://assets/materials/fluorescent_diffuser_basecolor.png") as Texture2D
	_diff_norm = load("res://assets/materials/fluorescent_diffuser_normal.png") as Texture2D
	_diff_rough = load("res://assets/materials/fluorescent_diffuser_roughness.png") as Texture2D
	fixture_diffuser_den = make_diffuser_material(false, 0.005, 0.0)


func _make_macro_noise() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.014
	noise.fractal_octaves = 3
	noise.fractal_lacunarity = 2.1
	noise.seed = 23117

	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = noise
	return tex


func _make_carpet(tint: Color, macro_noise: NoiseTexture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CARPET_SHADER
	mat.set_shader_parameter("albedo_tint", tint)
	mat.set_shader_parameter("tex_albedo", load("res://assets/materials/den_carpet_basecolor.png"))
	mat.set_shader_parameter("tex_normal", load("res://assets/materials/den_carpet_normal.png"))
	mat.set_shader_parameter("tex_roughness", load("res://assets/materials/den_carpet_roughness.png"))
	mat.set_shader_parameter("tex_ao", load("res://assets/materials/den_carpet_ambientocclusion.png"))
	mat.set_shader_parameter("tex_macro_noise", macro_noise)
	return mat


func _make_ceiling(tint: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEILING_SHADER
	mat.set_shader_parameter("albedo_tint", tint)
	mat.set_shader_parameter("tex_albedo", load("res://assets/materials/ceiling_grid_basecolor.png"))
	mat.set_shader_parameter("tex_normal", load("res://assets/materials/ceiling_grid_normal.png"))
	mat.set_shader_parameter("tex_roughness", load("res://assets/materials/ceiling_grid_roughness.png"))
	mat.set_shader_parameter("tex_ao", load("res://assets/materials/ceiling_grid_ambientocclusion.png"))
	return mat


func make_diffuser_material(in_field: bool, flicker_amount: float, flicker_seed: float, is_lit: bool = true) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = DIFFUSER_SHADER
	mat.set_meta(&"field", in_field)
	mat.set_shader_parameter("clay", not _clay.is_empty())
	mat.set_shader_parameter("tex_albedo", _diff_base)
	mat.set_shader_parameter("tex_normal", _diff_norm)
	mat.set_shader_parameter("tex_roughness", _diff_rough)
	if in_field:
		mat.set_shader_parameter("panel_tint", Color(1.0, 0.92, 0.66))
		mat.set_shader_parameter("edge_tint", Color(0.84, 0.80, 0.64))
		mat.set_shader_parameter("emission_strength", 2.15)
	else:
		mat.set_shader_parameter("panel_tint", Color(1.0, 0.96, 0.85))
		mat.set_shader_parameter("edge_tint", Color(0.84, 0.86, 0.82))
		mat.set_shader_parameter("emission_strength", 2.35)
	mat.set_shader_parameter("flicker_amount", flicker_amount)
	mat.set_shader_parameter("flicker_seed", flicker_seed)
	mat.set_shader_parameter("is_lit", is_lit)
	return mat

func _make_plaster_shader(
	prefix: String,
	tint: Color,
	wear: Color,
	uv_scale_val: float,
	normal_str: float,
	wear_str: float
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PLASTER_SHADER
	mat.set_shader_parameter("tex_albedo", load(prefix + "_basecolor.png"))
	mat.set_shader_parameter("tex_normal", load(prefix + "_normal.png"))
	mat.set_shader_parameter("tex_roughness", load(prefix + "_roughness.png"))
	mat.set_shader_parameter("tex_ao", load(prefix + "_ambientocclusion.png"))
	mat.set_shader_parameter("albedo_tint", tint)
	mat.set_shader_parameter("wear_tint", wear)
	mat.set_shader_parameter("uv_scale", uv_scale_val)
	mat.set_shader_parameter("normal_strength", normal_str)
	mat.set_shader_parameter("wear_strength", wear_str)
	return mat

func _make_pbr(
	prefix: String,
	tint: Color,
	triplanar_scale: Vector3,
	normal_strength: float,
	ao_affect: float
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = load(prefix + "_basecolor.png") as Texture2D

	mat.normal_enabled = true
	mat.normal_texture = load(prefix + "_normal.png") as Texture2D
	mat.normal_scale = normal_strength

	mat.roughness = 1.0
	mat.roughness_texture = load(prefix + "_roughness.png") as Texture2D

	mat.ao_enabled = true
	mat.ao_texture = load(prefix + "_ambientocclusion.png") as Texture2D
	mat.ao_light_affect = ao_affect

	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = triplanar_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat
