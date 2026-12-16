extends RefCounted

## Version 1 packs are palettes for the shared clay material. Data only.
const SETTINGS := "user://material_pack.cfg"
const DIRECTORY := "user://packs"
const CLAY := "clay"
const ORIGINAL := "pass_a"
const PALETTE := {
	"den_plaster": "#e5ddd1", "field_yellow_wall": "#d9cdb8",
	"den_carpet": "#b9ac9d", "field_carpet": "#bfb3a2", "field_carpet_wear": "#998e80",
	"ceiling_grid_den": "#ede6db", "ceiling_grid_field": "#e6dfd2",
	"trim_den": "#ab9b8b", "trim_field": "#b7a993",
	"desk_wood": "#bba58f", "chair_fabric": "#b4a08d", "metal": "#776f66",
	"notebook_pages": "#fff8e9", "notebook_cover": "#887565", "fixture_frame": "#bab2a5"
}
const MAX_BYTES := 16384
var names := {}
var palettes := {}
var selected := CLAY
var imported_id := ""
var show_tags := true
var tag_distance := 7.0
var tag_size := 18
var issues := PackedStringArray()
var _directory: String
var _settings: String
var _edits := {}


func _init(directory := DIRECTORY, settings := SETTINGS) -> void:
	_directory = directory
	_settings = settings
	var cfg := ConfigFile.new()
	if cfg.load(_settings) == OK:
		var preferred: Variant = cfg.get_value("appearance", "pack", CLAY)
		if preferred is String:
			selected = preferred
		var enabled: Variant = cfg.get_value("tags", "visible", true)
		var distance: Variant = cfg.get_value("tags", "distance", 7.0)
		var size: Variant = cfg.get_value("tags", "size", 18)
		if enabled is bool:
			show_tags = enabled
		if typeof(distance) in [TYPE_FLOAT, TYPE_INT] and is_finite(distance):
			tag_distance = clampf(distance, 2.0, 16.0)
		if typeof(size) in [TYPE_FLOAT, TYPE_INT] and is_finite(size):
			tag_size = clampi(int(size), 14, 30)
		var edits: Variant = cfg.get_value("appearance", "edits", {})
		if edits is Dictionary:
			for id in edits:
				if id is String and _valid_colors(edits[id]):
					_edits[id] = edits[id]
	rescan()


func rescan() -> void:
	names = {CLAY: "MatCap Clay", ORIGINAL: "Pass A · Original textures"}
	palettes = {CLAY: PALETTE, ORIGINAL: {}}
	issues.clear()
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_directory))
	if err != OK:
		issues.append("Cannot open the packs folder.")
	else:
		for filename in DirAccess.get_files_at(_directory):
			if filename.get_extension().to_lower() != "json":
				continue
			var data := _read(_directory.path_join(filename))
			var problem := _problem(data)
			if problem.is_empty():
				_register(data)
			else:
				issues.append(filename + " — " + problem)
	if not palettes.has(selected):
		selected = CLAY
		issues.append("Saved pack unavailable. Using MatCap Clay.")


func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary:
		return {}
	return parser.data


static func _valid_colors(colors: Variant) -> bool:
	if not colors is Dictionary or colors.is_empty():
		return false
	for key in colors:
		var value: Variant = colors[key]
		if not PALETTE.has(key) or not value is String or value.length() != 7 or not value.begins_with("#") or not value.is_valid_html_color():
			return false
	return true


func _problem(data: Dictionary) -> String:
	if data.is_empty():
		return "Choose a readable JSON object up to 16 KiB."
	if typeof(data.get("version")) not in [TYPE_INT, TYPE_FLOAT] or data.version != 1:
		return "Expected palette version 1."
	var id: Variant = data.get("id")
	var label: Variant = data.get("name")
	if not id is String or not id.is_valid_ascii_identifier() or id.length() > 48:
		return "Invalid pack ID."
	if not label is String or label.strip_edges().is_empty() or label.length() > 32 or label.contains("\n"):
		return "Invalid pack name."
	if names.has(id) or names.values().has(label):
		return "Pack ID or name already loaded."
	if not _valid_colors(data.get("colors")):
		return "Check surface keys and #RRGGBB colors."
	return ""


func _register(data: Dictionary) -> void:
	var palette := PALETTE.duplicate()
	palette.merge(data.colors, true)
	names[data.id] = data.name
	palettes[data.id] = palette


func import_file(path: String) -> String:
	imported_id = ""
	var data := _read(path)
	var problem := _problem(data)
	if not problem.is_empty():
		return problem
	# Use a fixed prefix so IDs cannot become Windows device filenames.
	var dest := _directory.path_join("palette_" + str(data.id) + ".json")
	if FileAccess.file_exists(dest) or DirAccess.dir_exists_absolute(dest):
		return "A file already uses that ID. Nothing replaced."
	var bytes := JSON.stringify({"id": data.id, "version": 1, "name": data.name, "colors": data.colors}, "  ").to_utf8_buffer()
	if bytes.size() > MAX_BYTES:
		return "Pack exceeds 16 KiB when formatted."
	var file := FileAccess.open(dest, FileAccess.WRITE)
	if file == null or not file.store_buffer(bytes):
		return "Could not save a copy in the packs folder."
	file.close()
	_register(data)
	imported_id = data.id
	return ""


func palette() -> Dictionary:
	var values: Dictionary = palettes[selected].duplicate()
	if selected != ORIGINAL:
		values.merge(_edits.get(selected, {}), true)
	return values


func set_tint(role: String, color: Color) -> void:
	if selected == ORIGINAL or not PALETTE.has(role):
		return
	if not _edits.has(selected):
		_edits[selected] = {}
	_edits[selected][role] = "#" + color.to_html(false)


func reset_tints() -> void:
	_edits.erase(selected)


func select(id: String) -> Error:
	if not palettes.has(id):
		return ERR_INVALID_PARAMETER
	selected = id
	return save()


func save() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("appearance", "pack", selected)
	cfg.set_value("appearance", "edits", _edits)
	cfg.set_value("tags", "visible", show_tags)
	cfg.set_value("tags", "distance", tag_distance)
	cfg.set_value("tags", "size", tag_size)
	return cfg.save(_settings)
