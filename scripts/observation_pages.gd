extends VBoxContainer

signal return_requested(observation: Dictionary)
const INK := Color("382f25")
const MUTED := Color("695d4e")
const PAPER := Color("faf6ea")
const ACCENT := Color("435950")

var history
var ui
var cover := VBoxContainer.new()
var ledger := VBoxContainer.new()
var options := VBoxContainer.new()
var message: Label
var fact: Label
var source_info: Label
var when: Label
var paired: Label
var note := TextEdit.new()
var keep: Button
var pair: Button
var origin: Button
var travel: Button
var older: Button
var newer: Button
var filter: Button
var sliders := {}
var items: Array = []
var cursor := 0
var only_kept := false
var busy := false
var _rendering := false


func _label(parent, caption: String, font_size := 17, color := INK) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func button(parent, caption: String, callback: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 38
	b.add_theme_font_size_override("font_size", 16)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.set_content_margin_all(8)
		style.set_corner_radius_all(4)
		style.bg_color = ACCENT if primary else Color("ddd6c5")
		if state in ["hover", "pressed"]:
			style.bg_color = style.bg_color.darkened(0.1)
		if state == "disabled":
			style.bg_color = Color("e4ded1")
		b.add_theme_stylebox_override(state, style)
	for kind in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(kind, PAPER if primary else INK)
	b.add_theme_color_override("font_disabled_color", Color("8a7f70"))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _row(parent) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row


func _spacer(parent) -> void:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(spacer)


func setup(store, notebook) -> void:
	history = store
	ui = notebook
	custom_minimum_size.x = 454
	add_theme_constant_override("separation", 12)
	for section in [cover, ledger, options]:
		add_child(section)
		section.add_theme_constant_override("separation", 12)
		section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_spacer(cover)
	_label(cover, "FROM THE FIELD", 15, MUTED)
	_label(cover, "What stayed with you?", 26)
	_label(cover, "Write freely on the left. When you’re ready, you can compare your memory with what you saw.", 18, MUTED)
	button(cover, "Reveal observations", reveal, true)
	_spacer(cover)
	_label(cover, "Look up beyond the first room. Press G near a lit panel and watch what happens.", 16, MUTED)
	var bar := _row(ledger)
	filter = button(bar, "Kept only", func():
		only_kept = not only_kept
		reveal())
	filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	newer = button(bar, "Newer", func(): _move(-1))
	older = button(bar, "Older", func(): _move(1))
	when = _label(ledger, "", 15, MUTED)
	fact = _label(ledger, "", 23)
	var actions := _row(ledger)
	keep = button(actions, "Keep", _keep, true)
	pair = button(actions, "Pair selection", _pair)
	pair.tooltip_text = "Select a passage in your writing to copy it here."
	origin = button(actions, "Show source", _toggle_source)
	source_info = _label(ledger, "", 15, MUTED)
	paired = _label(ledger, "", 17, ACCENT)
	paired.max_lines_visible = 3
	paired.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	note.placeholder_text = "A note about this observation…"
	note.size_flags_vertical = Control.SIZE_EXPAND_FILL
	note.custom_minimum_size.y = 92
	note.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	note.add_theme_color_override("font_color", INK)
	note.add_theme_color_override("caret_color", INK)
	note.add_theme_color_override("background_color", PAPER)
	note.add_theme_color_override("font_placeholder_color", MUTED)
	note.text_changed.connect(func():
		if not _rendering and not items.is_empty() and note.editable:
			items[cursor].note = note.text
			history.dirty = true)
	ledger.add_child(note)
	travel = button(ledger, "Return to this view", func():
		flush()
		if not items.is_empty():
			return_requested.emit(items[cursor]), true)
	button(ledger, "Close observations", reset)
	_label(options, "Field settings", 24)
	_label(options, "Beyond the first room, face a nearby lit ceiling panel and press G. Look away and the change still happens. Press G again to reverse it.", 17, MUTED)
	for key in ["delay", "reach", "dim"]:
		var spec: Array = {"delay": ["Response delay", 0.5, 5.0, 0.1, "s"], "reach": ["Viewing distance", 3.0, 10.0, 0.25, "m"], "dim": ["Remaining light", 0.05, 0.65, 0.05, ""]}[key]
		var readout := _label(options, "", 17)
		var slider := HSlider.new()
		slider.min_value = spec[1]
		slider.max_value = spec[2]
		slider.step = spec[3]
		slider.value_changed.connect(func(value: float):
			var formatted := "%d%%" % roundi(value * 100) if key == "dim" else "%.2f %s" % [value, spec[4]]
			readout.text = spec[0] + "    " + formatted
			history.data.preferences[key] = value
			history.dirty = true)
		options.add_child(slider)
		sliders[key] = slider
	_spacer(options)
	button(options, "Reset Field settings", func():
		for key in sliders:
			sliders[key].value = history.DEFAULTS[key])
	button(options, "Back to writing", reset, true)
	message = _label(self, "", 15, MUTED)
	button(cover, "Field settings", _settings).disabled = history.locked
	reset()


func _settings() -> void:
	cover.hide()
	options.show()
	for key in sliders:
		sliders[key].set_value_no_signal(history.data.preferences[key])
		sliders[key].value_changed.emit(sliders[key].value)


func flush() -> void:
	if history == null:
		return
	if history.dirty:
		history.save()
	message.text = history.warning


func reset() -> void:
	if busy:
		return
	flush()
	only_kept = false
	items.clear()
	note.clear()
	cover.show()
	ledger.hide()
	options.hide()


func reveal() -> void:
	flush()
	items.clear()
	for observation in history.data.observations:
		if not only_kept or observation.kept:
			items.append(observation)
	items.reverse()
	cursor = 0
	cover.hide()
	ledger.show()
	_show_current()


func _move(by: int) -> void:
	flush()
	cursor = clampi(cursor + by, 0, items.size() - 1)
	_show_current()


func _show_current() -> void:
	newer.disabled = cursor == 0
	older.disabled = cursor >= items.size() - 1
	filter.text = "All observations" if only_kept else "Kept only"
	source_info.hide()
	origin.text = "Show source"
	for item in [when, keep, pair, origin, paired, note, travel]:
		item.visible = not items.is_empty()
	if items.is_empty():
		fact.text = "No kept observations." if only_kept else "No changes witnessed yet."
		return
	var obs: Dictionary = items[cursor]
	var event: Dictionary = history.data.events[int(obs.event)]
	var local := int(obs.seen) + int(Time.get_time_zone_from_system().bias) * 60
	when.text = "%s    ·    Walk %d" % [Time.get_datetime_string_from_unix_time(local, true).left(16), obs.visit]
	fact.text = history.fact(obs)
	var detail: String = event.get("place_label", "Light %d" % int(event.get("lamp", 0)))
	source_info.text = "Seed %d   ·   Room (%d, %d)   ·   %s\nStood at %.2f, %.2f m   ·   View %.0f° / %.0f°\n%s" % [
		event.seed, event.cx, event.cz, detail, obs.view.x, obs.view.z,
		rad_to_deg(obs.view.yaw), rad_to_deg(obs.view.pitch), event.version]
	keep.text = "Kept" if obs.kept else "Keep"
	keep.disabled = obs.kept or history.locked
	pair.disabled = not obs.kept or history.locked
	pair.text = "Unpair" if obs.pair != "" else "Pair selection"
	paired.visible = obs.pair != ""
	paired.text = "“" + obs.pair + "”"
	paired.tooltip_text = obs.pair
	_rendering = true
	note.text = obs.note
	note.editable = obs.kept and not history.locked
	note.placeholder_text = "A note about this observation…" if obs.kept else "Keep this observation to annotate, pair or revisit it."
	note.clear_undo_history()
	_rendering = false
	travel.disabled = not obs.kept


func _keep() -> void:
	items[cursor].kept = true
	history.save()
	message.text = history.warning
	_show_current()


func _pair() -> void:
	var obs: Dictionary = items[cursor]
	var passage: String = ui.notebook_text.get_selected_text()
	if obs.pair != "":
		obs.pair = ""
	elif passage.strip_edges().is_empty():
		message.text = "Select a passage on the left, then choose Pair selection."
		return
	else:
		obs.pair = passage
	history.save()
	message.text = history.warning
	_show_current()


func _toggle_source() -> void:
	source_info.visible = not source_info.visible
	origin.text = "Hide source" if source_info.visible else "Show source"


func set_busy(active: bool) -> void:
	busy = active
	ui.notebook_panel.process_mode = Node.PROCESS_MODE_DISABLED if busy else Node.PROCESS_MODE_INHERIT
