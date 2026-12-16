extends Node3D

@onready var den_room: DenBuilder = $DenRoom
@onready var field_streamer: FieldStreamer = $FieldStreamer
@onready var player: PlayerController = $Player
@onready var room_audio: RoomAudio = $RoomAudio
@onready var notebook_ui: NotebookUI = $NotebookUI

var memory_directory := "user://field_memory"
var field_memory := preload("res://scripts/field_encounters.gd").new()
var world_seed := FieldRNG.DEFAULT_SEED
var armed_seed := -1
var _was_in_field := false
var mats: MaterialLibrary
var packs := preload("res://scripts/material_packs.gd").new()


func _ready() -> void:
	var walk_seconds := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--field-walk="):
			walk_seconds = clampi(int(arg.get_slice("=",1)), 10, 3600)
	if walk_seconds:
		memory_directory = "user://walk_%s_%s" % [OS.get_process_id(),Time.get_ticks_usec()]
		packs = preload("res://scripts/material_packs.gd").new(memory_directory+"/palettes",memory_directory+"/palette.cfg")
	_load_materials()
	den_room.build(mats, notebook_ui.den_settings.values)
	player.seat = preload("res://scripts/den_seat.gd").new(den_room, notebook_ui.den_settings.values)
	notebook_ui.den_settings.applied.connect(func(values: Dictionary): den_room.set_window(mats, values))
	mats.apply_surfaces(den_room)
	notebook_ui.bind_packs(packs)
	notebook_ui.pack_settings.reload_requested.connect(_rescan_packs)
	notebook_ui.pack_settings.imported.connect(_activate_import)
	notebook_ui.pack_settings.tint_changed.connect(func(role: String, tint: Color):
		mats.update_tint(role, tint)
	)
	notebook_ui.pack_selected.connect(_switch_pack)
	add_child(field_memory)
	field_memory.setup(self, memory_directory)
	field_streamer.setup(world_seed, mats)
	_was_in_field = player.position.z < FieldRNG.EDGE_Z
	field_streamer.sync_around(player.position)
	player.bind_systems(notebook_ui, room_audio, field_streamer)
	_refresh_seed_hud()
	if notebook_ui.has_signal("new_seed_requested"):
		notebook_ui.new_seed_requested.connect(apply_new_seed_now)
	if notebook_ui.has_signal("arm_seed_requested"):
		notebook_ui.arm_seed_requested.connect(arm_new_seed_for_threshold)
	room_audio.update_zone(player.position.z)
	if walk_seconds:
		var driver := preload("res://tests/walk_field.gd").new()
		add_child(driver)
		driver.begin(walk_seconds)
	elif DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _load_materials() -> void:
	mats = MaterialLibrary.new(packs.palette())
	$PostFinishLayer/PhotoFinishRect.material.set_shader_parameter("effect_enabled", packs.selected == packs.ORIGINAL)


func _rescan_packs() -> void:
	packs.rescan()
	_apply_pack(packs.selected)
	notebook_ui.setup_packs(packs.names, packs.selected)
	notebook_ui.pack_settings.refresh()


func _activate_import(id: String) -> void:
	_switch_pack(id)
	notebook_ui.setup_packs(packs.names, packs.selected)
	notebook_ui.pack_settings.refresh()


func _switch_pack(id: String) -> void:
	if id == packs.selected or not packs.palettes.has(id):
		return
	_apply_pack(id)


func _apply_pack(id: String) -> void:
	var saved := packs.select(id)
	_load_materials()
	field_streamer.mats = mats
	mats.apply_surfaces(den_room, true)
	mats.apply_surfaces(field_streamer, true)
	field_memory.refresh()
	if saved != OK:
		notebook_ui.show_status_toast("Pack applied for this session only")


func _process(_delta: float) -> void:
	var in_field := player.position.z < FieldRNG.EDGE_Z
	if in_field and not _was_in_field and armed_seed != -1:
		apply_seed(armed_seed)
		notebook_ui.show_status_toast("Crossed threshold -> Seed %d" % world_seed)
	_was_in_field = in_field


func generate_fresh_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var candidate := rng.randi_range(1000, 2147483000)
	if candidate == world_seed:
		candidate += 1
	return candidate


func arm_new_seed_for_threshold() -> void:
	armed_seed = generate_fresh_seed()
	_refresh_seed_hud()
	notebook_ui.show_status_toast("Armed Seed %d for next threshold crossing" % armed_seed)


func apply_new_seed_now() -> void:
	apply_seed(generate_fresh_seed())
	notebook_ui.show_status_toast("Regenerated Field -> Seed %d" % world_seed)


func apply_seed(new_seed: int) -> void:
	field_memory.history.select_world(new_seed)
	field_memory.rules.bind_seed(new_seed)
	field_memory.returning_to_desk = false
	world_seed = new_seed
	armed_seed = -1
	field_streamer.set_seed_and_rebuild(world_seed, player.position)
	_refresh_seed_hud()


func _refresh_seed_hud() -> void:
	notebook_ui.set_seed_display(world_seed)
	if notebook_ui.has_method("set_armed_seed_display"):
		notebook_ui.set_armed_seed_display(armed_seed)
