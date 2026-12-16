extends PanelContainer

signal reload_requested
signal imported(id: String)
signal tint_changed(role: String, tint: Color)

var packs: RefCounted
var menu: Control
var heading: Label
var status: Label
var tag_toggle: CheckButton
var distance: HSlider
var text_size: HSlider
var roles: OptionButton
var picker: ColorPickerButton
var reset: Button
var browser: FileDialog


func setup(source: RefCounted, pause_panel: Control) -> void:
	packs = source
	menu = pause_panel
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -255
	offset_right = 255
	offset_top = -243
	offset_bottom = 243
	add_theme_stylebox_override("panel", menu.get_theme_stylebox("panel"))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	add_child(stack)
	heading = Label.new()
	heading.add_theme_font_size_override("font_size", 21)
	heading.clip_text = true
	stack.add_child(heading)

	var files := _row(stack)
	_button(files, "Load JSON…", func(): browser.popup_centered_ratio(0.7))
	_button(files, "Rescan", func(): reload_requested.emit())
	_button(files, "Packs folder", func():
		if OS.shell_open(ProjectSettings.globalize_path(packs.DIRECTORY)) != OK:
			status.text = "Cannot open the packs folder."
	)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 50
	status.max_lines_visible = 3
	stack.add_child(status)
	stack.add_child(HSeparator.new())
	tag_toggle = CheckButton.new()
	tag_toggle.text = "Show graybox asset tags"
	tag_toggle.button_pressed = packs.show_tags
	tag_toggle.toggled.connect(func(on: bool):
		packs.show_tags = on
		_save()
	)
	stack.add_child(tag_toggle)
	distance = _slider(stack, "Tag distance", " m", 2, 16, 0.5, packs.tag_distance)
	text_size = _slider(stack, "Tag size", " px", 14, 30, 1, packs.tag_size)
	distance.value_changed.connect(func(value): packs.tag_distance = value)
	text_size.value_changed.connect(func(value): packs.tag_size = int(value))
	stack.add_child(HSeparator.new())
	var caption := Label.new()
	caption.text = "Surface tint   ·   saved separately for each clay pack"
	stack.add_child(caption)
	var colors := _row(stack)
	roles = OptionButton.new()
	roles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for key in packs.PALETTE:
		roles.add_item(key)
	roles.item_selected.connect(func(_index): _refresh_tint())
	colors.add_child(roles)
	picker = ColorPickerButton.new()
	picker.edit_alpha = false
	picker.custom_minimum_size = Vector2(70, 36)
	picker.color_changed.connect(func(value: Color):
		var key := roles.get_item_text(roles.selected)
		packs.set_tint(key, value)
		tint_changed.emit(key, value)
	)
	picker.popup_closed.connect(_save)
	colors.add_child(picker)
	reset = _button(colors, "Reset tints", func():
		packs.reset_tints()
		var palette: Dictionary = packs.palette()
		for key in palette:
			tint_changed.emit(key, Color.html(palette[key]))
		_refresh_tint()
		_save()
	)
	_button(stack, "Back", close)
	browser = FileDialog.new()
	browser.title = "Load a Somnara palette"
	browser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	browser.access = FileDialog.ACCESS_FILESYSTEM
	browser.add_filter("*.json", "Palette packs")
	browser.file_selected.connect(_load_file)
	add_child(browser)
	hide()


func _load_file(path: String) -> void:
	var problem: String = packs.import_file(path)
	if problem.is_empty():
		imported.emit(packs.imported_id)
		status.text = "Loaded " + packs.names[packs.selected] + ". A copy is in the packs folder."
	else:
		status.text = problem


func open() -> void:
	menu.hide()
	show()
	refresh()


func close() -> void:
	_save()
	hide()
	menu.show()


func refresh() -> void:
	heading.text = "Pack settings   ·   " + packs.names[packs.selected]
	status.text = "%d packs available. Choose a pack in the pause menu." % packs.names.size()
	if not packs.issues.is_empty():
		status.text = packs.issues[0]
	status.tooltip_text = "\n".join(packs.issues)
	var locked: bool = packs.selected == packs.ORIGINAL
	roles.disabled = locked
	picker.disabled = locked
	reset.disabled = locked
	if locked:
		picker.color = Color.WHITE
	else:
		_refresh_tint()


func _save() -> void:
	if packs.save() != OK:
		status.text = "Changes apply to this session only. Settings could not be saved."


func _refresh_tint() -> void:
	var key := roles.get_item_text(roles.selected)
	picker.color = Color.html(packs.palette()[key])


func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row


func _button(parent: Node, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 36
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _slider(parent: Node, title: String, unit: String, lo: float, hi: float, step_size: float, initial: float) -> HSlider:
	var row := _row(parent)
	var label := Label.new()
	label.custom_minimum_size.x = 200
	label.text = title + "   " + String.num(initial, 1) + unit
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step_size
	slider.value = initial
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(value): label.text = title + "   " + String.num(value, 1) + unit)
	slider.drag_ended.connect(func(_changed): _save())
	row.add_child(slider)
	return slider
