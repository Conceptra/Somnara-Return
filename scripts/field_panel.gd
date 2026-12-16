extends PanelContainer

var menu
var field
var rules
var choice := OptionButton.new()
var status := Label.new()
var live := Label.new()
var quiet := CheckBox.new()
var quality := CheckBox.new()
var browser := FileDialog.new()


func _button(parent, label: String, action: Callable) -> void:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size.y = 34
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(action)
	parent.add_child(b)


func setup(system, pause_panel) -> void:
	field = system
	rules = field.rules
	menu = pause_panel
	hide()
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -355
	offset_right = 355
	offset_top = -380
	offset_bottom = 380
	add_theme_stylebox_override("panel", menu.get_theme_stylebox("panel"))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	add_child(box)
	live.add_theme_font_size_override("font_size", 18)
	live.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 236
	live.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(live)
	box.add_child(scroll)
	var row := HBoxContainer.new()
	box.add_child(row)
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(choice)
	choice.item_selected.connect(func(index):
		rules.selected = choice.get_item_metadata(index)
		rules.save_settings()
		_refresh())
	_button(row, "Load JSON…", func():browser.popup_centered_ratio(0.7))
	_button(row, "Rescan", func():
		rules.rescan()
		_refresh())
	_button(row, "Folder", func(): OS.shell_open(ProjectSettings.globalize_path(rules.folder)))
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.max_lines_visible = 3
	box.add_child(status)
	var use_set := Button.new()
	use_set.text = "Use selection on a new seed in the Den"
	use_set.custom_minimum_size.y = 34
	use_set.name = "ActivateSet"
	box.add_child(use_set)
	use_set.pressed.connect(func():
		field.game.apply_new_seed_now()
		_refresh())
	quiet.text = "Quiet exploration   ·   hide tags and prompts, suspend Field interactions"
	quiet.button_pressed = rules.quiet
	quiet.toggled.connect(func(on):
		rules.quiet = on
		field.ui.asset_labels.quiet = on)
	field.ui.asset_labels.quiet = rules.quiet
	box.add_child(quiet)
	quality.text = "Full lighting effects   ·   higher GPU cost"
	quality.button_pressed = rules.full_effects
	quality.toggled.connect(func(on):
		rules.full_effects = on
		field.apply_effects())
	box.add_child(quality)
	for key in ["touch_range","hold_seconds"]:
		var label := Label.new()
		box.add_child(label)
		var slider := HSlider.new()
		slider.min_value = 1
		slider.max_value = 3 if key == "touch_range" else 8
		slider.step = 0.1
		slider.value_changed.connect(func(value):
			rules.set(key, value)
			label.text = ("Wall reach   %.1f m" if key == "touch_range" else "Stillness base   %.1f s") % value)
		slider.value = rules.get(key)
		slider.value_changed.emit(slider.value)
		box.add_child(slider)
	var help := Label.new()
	help.text = "Beyond the first room, face a wall. Tap or hold E. C leaves chalk.\nHold your view on a mark until it brightens. Watch or walk away."
	box.add_child(help)
	_button(box, "Back", close)
	browser.title = "Load a Field set"
	browser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	browser.access = FileDialog.ACCESS_FILESYSTEM
	browser.add_filter("*.json","Field set")
	browser.file_selected.connect(func(path):
		var err: String = rules.install(path)
		_refresh()
		if err != "":
			status.text = err)
	add_child(browser)


func open() -> void:
	menu.hide()
	find_child("ActivateSet", true, false).disabled = field.player.position.z < FieldRNG.EDGE_Z
	show()
	_refresh()


func close() -> void:
	browser.hide()
	rules.save_settings()
	hide()
	menu.show()


func _refresh() -> void:
	choice.clear()
	for id in rules.library:
		choice.add_item(rules.library[id].name)
		choice.set_item_metadata(choice.item_count-1, id)
		if id == rules.selected:
			choice.select(choice.item_count-1)
	var pos: Vector3 = field.player.position
	var mix: Dictionary = rules.sample(Vector2(pos.x, pos.z))
	var weights := PackedStringArray()
	for key in mix.weights:
		weights.append("%s %d%%" % [key, roundi(mix.weights[key]*100)])
	var base := 1.0
	for w in mix.weights.values():
		base -= float(w)
	if base > 0.005:
		weights.append("base %d%%" % roundi(base*100))
	var axes := PackedStringArray()
	for axis in rules.KEYS:
		axes.append("%s %.2f" % [axis,mix.axes[axis]])
	var links := PackedStringArray()
	for pair in rules.current.links:
		var a: float = pair.gain[0]
		var b: float = pair.gain[1]
		var kind := "support" if minf(a,b) == 0 else "mutualism"
		if a*b < 0:
			kind = "parasitism"
		elif maxf(a,b) <= 0:
			kind = "competition" if minf(a,b) < 0 else "neutral"
		links.append("%s %+.2f   /   %s %+.2f     %s" % [pair.a, a, pair.b, b, kind])
	var label := "Local influence"
	if pos.z >= FieldRNG.EDGE_Z or FieldRNG.coordinates(pos.x,pos.z) == Vector2i.ZERO:
		label = "Protected area · weights here are inactive"
	elif mix.hard != "":
		label = "Hard boundary · " + str(mix.hard)
	live.text = "Field sets     /     " + str(rules.current.name) + "     ·     " + rules.fingerprint(rules.current).left(10)
	live.text += "\n" + label + "\n" + "    ".join(weights) + "\n" + "\n".join(links)
	live.text += "\n" + "    ".join(axes)
	status.text = "The selector applies to new seeds. Existing seeds keep their saved rules."
	if not rules.warnings.is_empty():
		status.text = rules.warnings[0]
	status.tooltip_text = "\n".join(rules.warnings)
