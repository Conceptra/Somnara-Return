extends PanelContainer

signal applied(values: Dictionary)
signal save_failed

var config_path := "user://den_seating.cfg"
# Label, unit, minimum, maximum, step, starting value.
const RANGES := {
	"pull": ["Chair pullback", "m", 0.25, 0.60, 0.01, 0.43],
	"eye": ["Seated eye height", "m", 1.04, 1.35, 0.01, 1.17],
	"duration": ["Sit / stand", "s", 0.55, 2.5, 0.05, 1.25],
	"gaze": ["Glance duration", "s", 0.2, 1.6, 0.05, 0.65],
	"delay": ["Pause before looking up", "s", 0.0, 1.5, 0.05, 0.15],
	"center": ["Window center X", "m", 1.65, 2.15, 0.01, 1.78],
	"width": ["Clear width", "m", 0.85, 1.55, 0.01, 1.48],
	"height": ["Clear height", "m", 0.75, 1.65, 0.01, 1.14],
	"sill": ["Sill above floor", "m", 0.85, 1.06, 0.01, 0.93],
}
const TOGGLES := {"auto": "Look up to the window after sitting", "reduced": "Reduced motion · instant transitions"}

var menu: Control
var inputs := {}
var values := {}


static func defaults() -> Dictionary:
	var result := {"auto": true, "reduced": false}
	for key in RANGES:
		result[key] = RANGES[key][5]
	return result


func setup(pause_panel: Control) -> void:
	menu = pause_panel
	hide()
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -300
	offset_right = 300
	offset_top = -290
	offset_bottom = 290
	add_theme_stylebox_override("panel", menu.get_theme_stylebox("panel"))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 9)
	add_child(stack)
	var heading := Label.new()
	heading.text = "Den · Chair and window"
	heading.add_theme_font_size_override("font_size", 22)
	stack.add_child(heading)
	values = defaults()
	var cfg := ConfigFile.new()
	cfg.load(config_path)
	for key in RANGES:
		var spec: Array = RANGES[key]
		var row := HBoxContainer.new()
		stack.add_child(row)
		var label := Label.new()
		label.text = spec[0]
		label.custom_minimum_size.x = 210
		row.add_child(label)
		var slider := HSlider.new()
		slider.min_value = spec[2]
		slider.max_value = spec[3]
		slider.step = spec[4]
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(slider)
		var readout := Label.new()
		readout.custom_minimum_size.x = 80
		readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(readout)
		slider.value_changed.connect(func(v: float): readout.text = "%.2f %s" % [v, spec[1]])
		inputs[key] = slider
		var saved: Variant = cfg.get_value("den", key, values[key])
		if (saved is float or saved is int) and is_finite(saved):
			values[key] = clampf(saved, spec[2], spec[3])
	for key in TOGGLES:
		var toggle := CheckBox.new()
		toggle.text = TOGGLES[key]
		stack.add_child(toggle)
		inputs[key] = toggle
		var saved: Variant = cfg.get_value("den", key, values[key])
		if saved is bool:
			values[key] = saved
	var hint := Label.new()
	hint.text = "Window changes apply on close. Chair changes apply on the next sit."
	hint.add_theme_font_size_override("font_size", 14)
	stack.add_child(hint)
	var buttons := HBoxContainer.new()
	stack.add_child(buttons)
	var reset := Button.new()
	reset.text = "Reset Den defaults"
	reset.pressed.connect(func(): _display(defaults()))
	buttons.add_child(reset)
	var done := Button.new()
	done.text = "Apply and back"
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	done.pressed.connect(close)
	buttons.add_child(done)


func _display(v: Dictionary) -> void:
	for key in RANGES:
		inputs[key].value = v[key]
		inputs[key].value_changed.emit(inputs[key].value)
	for key in TOGGLES:
		inputs[key].button_pressed = v[key]


func open() -> void:
	_display(values)
	menu.hide()
	show()


func close() -> void:
	hide()
	menu.show()
	var cfg := ConfigFile.new()
	for key in inputs:
		values[key] = inputs[key].value if key in RANGES else inputs[key].button_pressed
		cfg.set_value("den", key, values[key])
	applied.emit(values)
	if cfg.save(config_path) != OK:
		save_failed.emit()
