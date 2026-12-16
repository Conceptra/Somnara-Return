class_name NotebookUI
extends CanvasLayer

## In-game HUD: reticle, walk hint, [E] Notebook prompt, Controls help,
## Pause menu (with volume slider), Spatial Debug readout, and persistent Notebook editor.

signal notebook_opened
signal notebook_closed
signal controls_toggled(open: bool)
signal pause_toggled(open: bool)
signal resume_requested
signal new_seed_requested
signal pack_selected(id: String)

var pages := preload("res://scripts/observation_pages.gd").new()
var _writing_dirty := false
var pack_choice: OptionButton
var den_settings := preload("res://scripts/den_settings.gd").new()
var rule_panel := preload("res://scripts/field_panel.gd").new()
var pack_settings := preload("res://scripts/pack_settings.gd").new()
var asset_labels := preload("res://scripts/asset_tag_overlay.gd").new()

var notes_path := "user://return_notebook.txt"

const COLOR_INK_LIGHT := Color(0.96, 0.93, 0.87)
const COLOR_MUTED_LIGHT := Color(0.85, 0.80, 0.70)
const COLOR_INK_DARK := Color(0.19, 0.17, 0.14)
const COLOR_PAPER_BG := Color(0.973, 0.953, 0.910)
const COLOR_PAPER_PANEL := Color(0.933, 0.906, 0.843, 1.0)
const COLOR_PAPER_BORDER := Color(0.608, 0.545, 0.439, 1.0)
const COLOR_DARK_PANEL := Color(0.11, 0.10, 0.086, 0.88)
const COLOR_DARK_BORDER := Color(0.65, 0.61, 0.46, 0.36)

var reticle: ColorRect
var walk_hint: Label
var notebook_hint: Label
var debug_label: Label
var controls_panel: PanelContainer
var controls_seed_label: Label
var pause_backdrop: ColorRect
var pause_panel: PanelContainer
var pause_seed_label: Label
var pause_fullscreen_btn: Button
var pause_volume_slider: HSlider
var pause_volume_label: Label
var notebook_backdrop: ColorRect
var notebook_panel: PanelContainer
var notebook_text: TextEdit
var notebook_status: Label

var _master_bus_idx := -1
var _user_volume_linear := 1.0
var _debug_open := false
var _notebook_open := false
var _controls_open := false
var _pause_open := false
var _hint_dismissed := false
var _hint_timer := 8.5
var _toast_timer := 0.0


func _ready() -> void:
	_init_audio_volume()
	layer = 10
	_build_hud()
	_load_notes()


func _init_audio_volume() -> void:
	_master_bus_idx = AudioServer.get_bus_index(&"Master")
	if _master_bus_idx >= 0:
		_user_volume_linear = clampf(db_to_linear(AudioServer.get_bus_volume_db(_master_bus_idx)), 0.0, 1.0)


func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	root.add_child(asset_labels)
	_build_world_overlays(root)
	_build_controls_panel(root)
	_build_pause_menu(root)
	_build_notebook_modal(root)


func _build_world_overlays(root: Control) -> void:
	reticle = ColorRect.new()
	reticle.color = Color(0.97, 0.94, 0.80, 0.40)
	reticle.custom_minimum_size = Vector2(3, 3)
	reticle.size = Vector2(3, 3)
	reticle.set_anchors_preset(Control.PRESET_CENTER)
	reticle.offset_left = -1.5
	reticle.offset_top = -1.5
	reticle.offset_right = 1.5
	reticle.offset_bottom = 1.5
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(reticle)

	walk_hint = _make_pill_label("WASD to walk · Click to look · Esc for menu")
	walk_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	walk_hint.offset_left = -210
	walk_hint.offset_right = 210
	walk_hint.offset_top = -52
	walk_hint.offset_bottom = -20
	root.add_child(walk_hint)

	notebook_hint = _make_pill_label("[E]  Notebook")
	notebook_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	notebook_hint.offset_left = -90
	notebook_hint.offset_right = 90
	notebook_hint.offset_top = -104
	notebook_hint.offset_bottom = -70
	notebook_hint.visible = false
	root.add_child(notebook_hint)

	debug_label = _make_pill_label("")
	debug_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	debug_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	debug_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	debug_label.offset_left = 16
	debug_label.offset_top = 16
	debug_label.offset_right = 520
	debug_label.offset_bottom = 260
	debug_label.visible = false
	root.add_child(debug_label)


func _build_controls_panel(root: Control) -> void:
	controls_panel = PanelContainer.new()
	controls_panel.set_anchors_preset(Control.PRESET_CENTER)
	controls_panel.offset_left = -220
	controls_panel.offset_right = 220
	controls_panel.offset_top = -140
	controls_panel.offset_bottom = 140
	controls_panel.add_theme_stylebox_override("panel", _make_dark_style())
	controls_panel.visible = false
	root.add_child(controls_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	controls_panel.add_child(vbox)

	var title := Label.new()
	title.text = "Return Desk"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", COLOR_INK_LIGHT)
	vbox.add_child(title)

	var body := Label.new()
	body.text = (
		"WASD to walk. Click to capture mouse look.\n"
		+ "Arrow keys move and turn. Page Up / Page Down look up and down.\n"
		+ "F sits at the Den chair or stands. Space looks between page and window.\n"
		+ "E opens the notebook when near the desk.\n"
		+ "Field walls: E taps, C leaves chalk. Stay still facing a mark.\n"
		+ "G changes a nearby lit Field fixture. R comes home after a notebook return.\n"
		+ "F5 arms a seed for next threshold crossing (Shift+F5 applies now).\n"
		+ "M toggles ambient hum. F3 toggles photo finish. F4 toggles spatial debug.\n"
		+ "Escape opens the pause menu."
	)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_color_override("font_color", Color(0.92, 0.89, 0.82))
	vbox.add_child(body)

	controls_seed_label = Label.new()
	controls_seed_label.text = "Seed %d" % FieldRNG.DEFAULT_SEED
	controls_seed_label.add_theme_color_override("font_color", COLOR_MUTED_LIGHT)
	vbox.add_child(controls_seed_label)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	close_btn.pressed.connect(close_controls)
	vbox.add_child(close_btn)


func _build_pause_menu(root: Control) -> void:
	pause_backdrop = ColorRect.new()
	pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_backdrop.color = Color(0.06, 0.055, 0.04, 0.68)
	pause_backdrop.visible = false
	root.add_child(pause_backdrop)

	pause_panel = PanelContainer.new()
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.offset_left = -175
	pause_panel.offset_right = 175
	pause_panel.offset_top = -248
	pause_panel.offset_bottom = 248
	pause_panel.add_theme_stylebox_override("panel", _make_dark_style())
	pause_backdrop.add_child(pause_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	pause_panel.add_child(vbox)

	var title := Label.new()
	title.text = "Somnara Return"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", COLOR_INK_LIGHT)
	vbox.add_child(title)

	pause_seed_label = Label.new()
	pause_seed_label.text = "Seed %d" % FieldRNG.DEFAULT_SEED
	pause_seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_seed_label.add_theme_font_size_override("font_size", 13)
	pause_seed_label.add_theme_color_override("font_color", Color(0.80, 0.74, 0.62))
	vbox.add_child(pause_seed_label)

	var pack_label := Label.new()
	pack_label.text = "Material pack"
	pack_label.add_theme_color_override("font_color", COLOR_MUTED_LIGHT)
	vbox.add_child(pack_label)
	pack_choice = OptionButton.new()
	pack_choice.fit_to_longest_item = false
	pack_choice.custom_minimum_size.y = 34
	pack_choice.item_selected.connect(func(index: int) -> void:
		pack_selected.emit(pack_choice.get_item_metadata(index))
	)
	vbox.add_child(pack_choice)
	var settings_btn := _make_menu_button("Pack settings…")
	settings_btn.pressed.connect(pack_settings.open)
	var settings_row := HBoxContainer.new()
	vbox.add_child(settings_row)
	settings_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_row.add_child(settings_btn)
	var den_btn := _make_menu_button("Den settings…")
	den_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	den_btn.pressed.connect(den_settings.open)
	settings_btn.custom_minimum_size.x = 145
	den_btn.custom_minimum_size.x = 145
	settings_row.add_child(den_btn)
	pause_backdrop.add_child(den_settings)
	den_settings.setup(pause_panel)
	den_settings.save_failed.connect(func(): show_status_toast("Den changes applied for this session only"))
	pause_backdrop.add_child(pack_settings)
	pause_backdrop.add_child(rule_panel)
	rule_panel.hide()
	var field_btn := _make_menu_button("Field sets & exploration…")
	field_btn.pressed.connect(rule_panel.open)
	vbox.add_child(field_btn)

	var vol_row := HBoxContainer.new()
	vol_row.add_theme_constant_override("separation", 8)
	vbox.add_child(vol_row)

	pause_volume_label = Label.new()
	pause_volume_label.text = "Volume %d%%" % int(round(_user_volume_linear * 100.0))
	pause_volume_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pause_volume_label.add_theme_font_size_override("font_size", 13)
	pause_volume_label.add_theme_color_override("font_color", COLOR_MUTED_LIGHT)
	vol_row.add_child(pause_volume_label)

	pause_volume_slider = HSlider.new()
	pause_volume_slider.min_value = 0.0
	pause_volume_slider.max_value = 1.0
	pause_volume_slider.step = 0.01
	pause_volume_slider.value = _user_volume_linear
	pause_volume_slider.custom_minimum_size = Vector2(120, 20)
	pause_volume_slider.value_changed.connect(_on_volume_slider_changed)
	vol_row.add_child(pause_volume_slider)

	var resume_btn := _make_menu_button("Resume")
	resume_btn.pressed.connect(func() -> void: close_pause(true))
	vbox.add_child(resume_btn)

	var controls_btn := _make_menu_button("Controls")
	controls_btn.pressed.connect(func() -> void:
		close_pause(false)
		toggle_controls()
	)
	vbox.add_child(controls_btn)

	pause_fullscreen_btn = _make_menu_button("Windowed")
	pause_fullscreen_btn.pressed.connect(_toggle_fullscreen)
	vbox.add_child(pause_fullscreen_btn)

	var quit_btn := _make_menu_button("Quit Game")
	quit_btn.pressed.connect(_quit_game)
	vbox.add_child(quit_btn)


func bind_packs(packs: RefCounted) -> void:
	asset_labels.packs = packs
	asset_labels.ui = self
	pack_settings.setup(packs, pause_panel)
	setup_packs(packs.names, packs.selected)


func setup_packs(names: Dictionary, selected: String) -> void:
	pack_choice.clear()
	for id in names:
		var index := pack_choice.item_count
		pack_choice.add_item(names[id])
		pack_choice.set_item_metadata(index, id)
		if id == selected:
			pack_choice.select(index)


func _build_notebook_modal(root: Control) -> void:
	notebook_backdrop = ColorRect.new()
	notebook_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	notebook_backdrop.color = Color(0.08, 0.07, 0.05, 0.72)
	notebook_backdrop.visible = false
	root.add_child(notebook_backdrop)

	notebook_panel = PanelContainer.new()
	notebook_panel.set_anchors_preset(Control.PRESET_CENTER)
	notebook_panel.offset_left = -555
	notebook_panel.offset_right = 555
	notebook_panel.offset_top = -351
	notebook_panel.offset_bottom = 351
	notebook_panel.add_theme_stylebox_override("panel", _make_paper_style())
	notebook_backdrop.add_child(notebook_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	notebook_panel.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)

	var title := Label.new()
	title.text = "Return Notebook"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", COLOR_INK_DARK)
	header.add_child(title)

	pages.button(header, "New Seed", func(): new_seed_requested.emit())
	pages.button(header, "Close", close_notebook)
	vbox.add_child(HSeparator.new())
	var spread := HBoxContainer.new()
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation", 24)
	vbox.add_child(spread)
	var writing := VBoxContainer.new()
	writing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spread.add_child(writing)
	spread.add_child(VSeparator.new())
	spread.add_child(pages)
	notebook_text = TextEdit.new()
	notebook_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	notebook_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notebook_text.placeholder_text = "Write what you remember…"
	notebook_text.deselect_on_focus_loss_enabled = false
	notebook_text.add_theme_font_size_override("font_size", 20)
	notebook_text.add_theme_color_override("font_placeholder_color", Color("766757"))
	notebook_text.add_theme_color_override("selection_color", Color("c5d4cc"))
	notebook_text.add_theme_color_override("font_selected_color", COLOR_INK_DARK)
	var page_style := StyleBoxFlat.new()
	page_style.bg_color = COLOR_PAPER_BG
	page_style.set_content_margin_all(18)
	notebook_text.add_theme_stylebox_override("normal", page_style)
	notebook_text.add_theme_color_override("font_color", COLOR_INK_DARK)
	notebook_text.add_theme_color_override("background_color", COLOR_PAPER_BG)
	notebook_text.add_theme_color_override("caret_color", COLOR_INK_DARK)
	notebook_text.text_changed.connect(_on_text_changed)
	writing.add_child(notebook_text)

	notebook_status = Label.new()
	notebook_status.text = "Saved to %s" % notes_path
	notebook_status.add_theme_font_size_override("font_size", 12)
	notebook_status.add_theme_color_override("font_color", Color(0.35, 0.32, 0.27))
	writing.add_child(notebook_status)


# --- Styling & Helper Builders ---

func _make_pill_label(text_val: String) -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", COLOR_INK_LIGHT)
	lbl.add_theme_stylebox_override("normal", _make_dark_style())
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _make_dark_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_DARK_PANEL
	sb.border_color = COLOR_DARK_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(12)
	return sb


func _make_paper_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_PAPER_PANEL
	sb.border_color = COLOR_PAPER_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(20)
	return sb


func _make_menu_button(label_text: String) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(220, 38)
	return btn


# --- Public HUD & State Methods ---

func get_user_volume_linear() -> float:
	return _user_volume_linear


func set_seed_display(seed_val: int) -> void:
	if controls_seed_label != null:
		controls_seed_label.text = "Seed %d" % seed_val
	if pause_seed_label != null:
		pause_seed_label.text = "Seed %d" % seed_val


func dismiss_walk_hint() -> void:
	_hint_dismissed = true
	if walk_hint != null:
		walk_hint.visible = false


func show_status_toast(msg: String) -> void:
	if walk_hint == null:
		return
	walk_hint.text = msg
	walk_hint.visible = true
	_toast_timer = 1.6


func set_notebook_prompt_visible(show_prompt: bool, can_sit := false, seated := false) -> void:
	if notebook_hint == null:
		return
	notebook_hint.visible = (show_prompt or can_sit or seated) and not is_blocking_input()
	if not notebook_hint.visible:
		return
	var actions := PackedStringArray()
	if seated:
		actions.append("[F] Stand     [Space] Page / window")
	elif can_sit:
		actions.append("[F] Sit")
	if show_prompt:
		actions.append("[E] Notebook")
	notebook_hint.text = "     ".join(actions)
	var half := 260 if seated else (135 if can_sit else 90)
	notebook_hint.offset_left = -half
	notebook_hint.offset_right = half


func toggle_debug() -> bool:
	_debug_open = not _debug_open
	if debug_label != null:
		debug_label.visible = _debug_open
	return _debug_open


func is_debug_open() -> bool:
	return _debug_open


func update_debug_info(world_pos: Vector3, seed_val: int, plan: Dictionary) -> void:
	if debug_label == null or not _debug_open:
		return
	if world_pos.z > FieldRNG.EDGE_Z or plan.is_empty():
		debug_label.text = (
			"Seed: %d  |  Zone: Return Desk (Den)\n"
			+ "Pos: (%.2f, %.2f, %.2f)"
		) % [seed_val, world_pos.x, world_pos.y, world_pos.z]
		return

	var cx := int(plan.get("cx", 0))
	var cz := int(plan.get("cz", 0))
	var macro := FieldRNG.macro_cell_of(cx, cz)
	var tone := plan.get("carpet_tone", Color.WHITE) as Color
	var tone_str := "(%.3f, %.3f, %.3f)" % [tone.r, tone.g, tone.b]
	debug_label.text = (
		"Seed: %d  |  Chunk: (%d, %d)  |  Macro: (%d, %d)\n"
		+ "Regime: %s (Light: %s)  |  Profile: %s\n"
		+ "Cap: %s\n"
		+ "Ceil: %.2f m  |  wall_density: %.3f  |  lamp_spacing: %.3f\n"
		+ "hum_pitch: %.4f  |  carpet_tone: %s"
	) % [
		seed_val, cx, cz, macro.x, macro.y,
		str(plan.get("spatial_regime", "NORMAL")), str(plan.get("regime", "?")), str(plan.get("profile", "?")),
		str(plan.get("cap_status", "none")),
		float(plan.get("ceiling_y", FieldRNG.WALL_HEIGHT)),
		float(plan.get("wall_density", 0.5)), float(plan.get("lamp_spacing", 0.5)),
		float(plan.get("hum_pitch", 1.0)), tone_str,
	]

	var oddities: Array = plan.get("oddities", [])
	if not oddities.is_empty():
		var oddity_types := PackedStringArray()
		for oddity: Dictionary in oddities:
			oddity_types.append(str(oddity.get("kind", "unknown")))
		debug_label.text += "\nOddities: %d  |  %s" % [oddities.size(), ", ".join(oddity_types)]


func is_notebook_open() -> bool:
	return _notebook_open


func is_controls_open() -> bool:
	return _controls_open


func is_pause_open() -> bool:
	return _pause_open


func is_blocking_input() -> bool:
	return _notebook_open or _controls_open or _pause_open


func open_notebook() -> void:
	if _notebook_open:
		return
	pages.reset()
	_notebook_open = true
	notebook_backdrop.visible = true
	notebook_hint.visible = false
	dismiss_walk_hint()
	notebook_opened.emit()
	notebook_text.grab_focus()


func close_notebook() -> void:
	if not _notebook_open:
		return
	if pages.busy:
		return
	pages.flush()
	_notebook_open = false
	notebook_backdrop.visible = false
	_save_notes()
	notebook_closed.emit()


func toggle_controls() -> void:
	if _notebook_open:
		return
	_controls_open = not _controls_open
	controls_panel.visible = _controls_open
	controls_toggled.emit(_controls_open)


func close_controls() -> void:
	if not _controls_open:
		return
	_controls_open = false
	controls_panel.visible = false
	controls_toggled.emit(false)


func toggle_pause() -> void:
	if _notebook_open or _controls_open:
		return
	if _pause_open:
		close_pause(true)
	else:
		open_pause()


func open_pause() -> void:
	if _pause_open or _notebook_open:
		return
	_pause_open = true
	_refresh_fullscreen_label()
	if pause_volume_slider != null:
		pause_volume_slider.value = _user_volume_linear
	pause_backdrop.visible = true
	notebook_hint.visible = false
	dismiss_walk_hint()
	pause_toggled.emit(true)


func close_pause(resume_play: bool = false) -> void:
	if not _pause_open:
		return
	if rule_panel.visible:
		rule_panel.close()
	if den_settings.visible:
		den_settings.close()
	if pack_settings.visible:
		pack_settings.close()
	_pause_open = false
	pause_backdrop.visible = false
	pause_toggled.emit(false)
	if resume_play:
		resume_requested.emit()


# --- Audio, Display, & File Persistence ---

func _on_volume_slider_changed(value: float) -> void:
	_user_volume_linear = clampf(value, 0.0, 1.0)
	if pause_volume_label != null:
		pause_volume_label.text = "Volume %d%%" % int(round(_user_volume_linear * 100.0))
	if _master_bus_idx >= 0:
		var db_val := linear_to_db(maxf(_user_volume_linear, 0.0001)) if _user_volume_linear > 0.0001 else -80.0
		AudioServer.set_bus_volume_db(_master_bus_idx, db_val)


func _refresh_fullscreen_label() -> void:
	if pause_fullscreen_btn == null:
		return
	var is_fs := DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED
	pause_fullscreen_btn.text = "Windowed" if is_fs else "Fullscreen"


func _toggle_fullscreen() -> void:
	var is_fs := DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if is_fs else DisplayServer.WINDOW_MODE_FULLSCREEN)
	_refresh_fullscreen_label()


func _quit_game() -> void:
	_save_notes()
	get_tree().quit()


func _load_notes() -> void:
	if FileAccess.file_exists(notes_path):
		var f := FileAccess.open(notes_path, FileAccess.READ)
		if f != null:
			notebook_text.text = f.get_as_text()
			notebook_status.text = "Loaded from %s" % notes_path
			_writing_dirty = false
			return
		notebook_text.editable = false
		notebook_status.text = "Unable to read writing. Original file left untouched."
		return
	notebook_status.text = "Ready (auto-saves to %s)" % notes_path


func _save_notes() -> void:
	if not _writing_dirty:
		return
	var f := FileAccess.open(notes_path, FileAccess.WRITE)
	if f != null:
		f.store_string(notebook_text.text)
		f.flush()
		_writing_dirty = f.get_error() != OK
		notebook_status.text = "Unable to save notes." if _writing_dirty else "Saved to %s" % notes_path
	else:
		notebook_status.text = "Unable to save notes."


func _on_text_changed() -> void:
	_writing_dirty = true
	_save_notes()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and walk_hint != null:
			walk_hint.visible = false
	if not _hint_dismissed:
		_hint_timer -= delta
		if _hint_timer <= 0.0:
			dismiss_walk_hint()
