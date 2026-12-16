class_name PlayerController
extends CharacterBody3D

## First-person controller with WASD + mouse look, Escape cursor release, and Notebook interaction.

signal contact_requested(chalk: bool)
signal field_action
signal desk_requested

const MOVE_SPEED := 2.45
const TURN_SPEED := 1.7
const PITCH_KEY_SPEED := 1.35
const MOUSE_SENS_X := 0.0022
const MOUSE_SENS_Y := 0.0020
const MAX_PITCH := 1.10
const NOTEBOOK_RANGE := 1.62
const BASE_EYE_Y := 1.58

const IDLE_SWAY_Y := 0.0025
const IDLE_SWAY_X := 0.0018
const IDLE_SWAY_SPEED := 1.15

const MOVE_ACCEL := 14.0
const MOVE_DECEL := 10.5
const TURN_DAMPING := 15.5
const LOOK_PITCH_DAMPING := 17.0
const TURN_ROLL_AMOUNT := 0.009
const TURN_ROLL_DAMPING := 12.0

const NOTEBOOK_OPEN_DUCK_DB := -11.0
const WRITING_FOCUS_DUCK_DB := -15.0
const AUDIO_DUCK_SPEED := 7.0

@onready var camera: Camera3D = $Camera3D

var yaw := 0.0
var pitch := -0.05
var _render_yaw := 0.0
var _render_pitch := -0.05
var _turn_roll := 0.0
var _prev_yaw := 0.0
var _prev_pitch := -0.05
var _smoothed_move_vel := Vector2.ZERO
var _smooth_motion_vel := Vector2.ZERO

var _idle_time := 0.0
var _ducked_bus_idx := -1
var _current_bus_db := 0.0

var _step_phase := 0.0
var _sway_blend := 0.0
var _last_step_half := 0
var _photo_rect: ColorRect
var ui: NotebookUI
var audio: RoomAudio
var streamer: FieldStreamer
const DenSeat := preload("res://scripts/den_seat.gd")
var seat: DenSeat


func _ready() -> void:
	position = Vector3(0.0, 0.0, 2.10)
	_render_yaw = yaw
	_render_pitch = pitch
	_prev_yaw = yaw
	_prev_pitch = pitch
	_ducked_bus_idx = AudioServer.get_bus_index(&"Master")
	if _ducked_bus_idx >= 0:
		_current_bus_db = AudioServer.get_bus_volume_db(_ducked_bus_idx)
	_apply_look()


func bind_systems(p_ui: NotebookUI, p_audio: RoomAudio, p_streamer: FieldStreamer) -> void:
	ui = p_ui
	audio = p_audio
	streamer = p_streamer
	ui.notebook_opened.connect(_release_cursor)
	ui.notebook_closed.connect(_capture_cursor)
	ui.controls_toggled.connect(func(open: bool) -> void:
		if open:
			_release_cursor()
	)
	ui.pause_toggled.connect(func(open: bool) -> void:
		if open:
			_release_cursor()
	)
	ui.resume_requested.connect(_capture_cursor)


func restore_view(at: Vector3, heading: float, tilt: float) -> void:
	if seat != null and seat.phase == seat.Phase.SEATED:
		seat.motion.reduced = true
		seat.toggle(self)
	position = at
	yaw = heading
	pitch = tilt
	_render_yaw = heading
	_render_pitch = tilt
	_prev_yaw = heading
	_prev_pitch = tilt
	_turn_roll = 0
	_smoothed_move_vel = Vector2.ZERO
	_smooth_motion_vel = Vector2.ZERO
	velocity = Vector3.ZERO
	_sway_blend = 0
	_apply_look()
	if audio != null:
		audio.update_zone(at.z)


func can_write_notebook() -> bool:
	if position.z <= FieldRNG.EDGE_Z:
		return false
	var dist := Vector2(position.x, position.z).distance_to(FieldRNG.NOTE_POSITION)
	return dist <= NOTEBOOK_RANGE


func _release_cursor() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _capture_cursor() -> void:
	if ui != null and ui.is_blocking_input():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if ui != null:
		ui.dismiss_walk_hint()
	if audio != null:
		audio.ensure_started()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if ui == null or not ui.is_blocking_input():
				_capture_cursor()
				get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and (ui == null or not ui.is_blocking_input()):
			var mm := event as InputEventMouseMotion
			if seat != null and seat.phase != seat.Phase.WALK:
				if seat.phase == seat.Phase.RISE or mm.relative.is_zero_approx():
					return
				seat.interrupt()
			yaw -= clampf(mm.relative.x, -80.0, 80.0) * MOUSE_SENS_X
			pitch = clampf(pitch - clampf(mm.relative.y, -80.0, 80.0) * MOUSE_SENS_Y, -MAX_PITCH, MAX_PITCH)
			_apply_look()
		return

	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		if k.keycode == KEY_ESCAPE:
			if ui != null and ui.is_notebook_open():
				ui.close_notebook()
			elif ui != null and ui.is_controls_open():
				ui.close_controls()
			elif ui != null:
				ui.toggle_pause()
			else:
				_release_cursor()
			get_viewport().set_input_as_handled()
			return

		if ui != null and ui.is_notebook_open():
			return

		if (k.unicode == 63) or k.keycode == KEY_F1:
			if ui != null:
				ui.toggle_controls()
			get_viewport().set_input_as_handled()
			return

		if ui != null and ui.is_controls_open():
			return

		if ui != null and ui.is_pause_open():
			return
		if seat != null:
			if k.keycode == KEY_F:
				seat.toggle(self)
				_apply_look()
				get_viewport().set_input_as_handled()
				return
			if k.keycode == KEY_SPACE and seat.phase == seat.Phase.SEATED:
				seat.glance(self, not seat.toward_page)
				_apply_look()
				get_viewport().set_input_as_handled()
				return
			if seat.phase in [seat.Phase.LOWER, seat.Phase.RISE] and k.keycode == KEY_E:
				return
		if k.keycode == KEY_E and can_write_notebook():
			if ui != null:
				ui.open_notebook()
			get_viewport().set_input_as_handled()
			return

		if k.keycode in [KEY_E, KEY_C] and position.z < FieldRNG.EDGE_Z:
			contact_requested.emit(k.keycode == KEY_C)
			get_viewport().set_input_as_handled()
			return
		if k.keycode in [KEY_G, KEY_R] and position.z < FieldRNG.EDGE_Z:
			if k.keycode == KEY_G:
				field_action.emit()
			else:
				desk_requested.emit()
			get_viewport().set_input_as_handled()
			return
		if k.keycode == KEY_F5:
			var main_node := get_parent()
			if main_node != null:
				if k.shift_pressed and main_node.has_method("apply_new_seed_now"):
					main_node.call("apply_new_seed_now")
				elif main_node.has_method("arm_new_seed_for_threshold"):
					main_node.call("arm_new_seed_for_threshold")
			get_viewport().set_input_as_handled()
			return

		if k.keycode == KEY_M:
			if audio != null:
				audio.toggle()
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_F3:
			var post_rect := _get_photo_rect()
			if post_rect != null and post_rect.material is ShaderMaterial:
				var sm := post_rect.material as ShaderMaterial
				var next_state := not bool(sm.get_shader_parameter("effect_enabled"))
				sm.set_shader_parameter("effect_enabled", next_state)
				if ui != null:
					ui.show_status_toast("Photo Finish: ON" if next_state else "Photo Finish: OFF")
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_F4:
			if ui != null:
				var st := ui.toggle_debug()
				ui.show_status_toast("Spatial Debug: ON" if st else "Spatial Debug: OFF")
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	var dt := maxf(delta, 0.0001)
	if ui != null and ui.is_blocking_input():
		_smoothed_move_vel = _smoothed_move_vel.lerp(Vector2.ZERO, 1.0 - exp(-MOVE_DECEL * dt))
		velocity = Vector3(_smoothed_move_vel.x, 0.0, _smoothed_move_vel.y)
		if _smoothed_move_vel.length_squared() > 0.0001:
			move_and_slide()
			position.y = 0.0
		_sway_blend = lerpf(_sway_blend, 0.0, clampf(dt * 8.0, 0.0, 1.0))
		_apply_look(dt)
		ui.set_notebook_prompt_visible(false)
		return

	var pitch_delta := 0.0
	if Input.is_key_pressed(KEY_PAGEUP):
		pitch_delta += 1.0
	if Input.is_key_pressed(KEY_PAGEDOWN):
		pitch_delta -= 1.0
	if seat != null and seat.phase != seat.Phase.WALK:
		if pitch_delta != 0.0 and seat.phase != seat.Phase.RISE:
			seat.interrupt()
			pitch = clampf(pitch + pitch_delta * PITCH_KEY_SPEED * delta, -MAX_PITCH, MAX_PITCH)
		seat.advance(self, delta)
		_apply_look(dt)
		if audio != null:
			audio.update_acoustics(self, delta)
		if ui != null:
			var ready_to_write := seat.phase == seat.Phase.SEATED
			ui.set_notebook_prompt_visible(ready_to_write, false, ready_to_write)
		return
	if pitch_delta != 0.0:
		pitch = clampf(pitch + pitch_delta * PITCH_KEY_SPEED * delta, -MAX_PITCH, MAX_PITCH)

	var fwd := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		fwd += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		fwd -= 1.0

	var strafe := 0.0
	if Input.is_key_pressed(KEY_D):
		strafe += 1.0
	if Input.is_key_pressed(KEY_A):
		strafe -= 1.0

	var input_dir := Vector2(strafe, -fwd)
	if input_dir.length_squared() > 0.0001:
		if ui != null:
			ui.dismiss_walk_hint()
		if audio != null:
			audio.ensure_started()
		input_dir = input_dir.normalized()

	var prev_pos := position
	var basis_y := Basis(Vector3.UP, yaw)
	var move_world := basis_y * Vector3(input_dir.x, 0.0, input_dir.y) * MOVE_SPEED
	var desired_vel := Vector2(move_world.x, move_world.z)
	var accel_rate := MOVE_ACCEL if desired_vel.length_squared() > _smoothed_move_vel.length_squared() else MOVE_DECEL
	_smoothed_move_vel = _smoothed_move_vel.lerp(desired_vel, 1.0 - exp(-accel_rate * dt))

	velocity = Vector3(_smoothed_move_vel.x, 0.0, _smoothed_move_vel.y)
	move_and_slide()
	position.y = 0.0

	var actual_speed := Vector2(position.x - prev_pos.x, position.z - prev_pos.z).length() / dt
	var target_blend := clampf(actual_speed / MOVE_SPEED, 0.0, 1.0)
	_sway_blend = lerpf(_sway_blend, target_blend, clampf(dt * 8.0, 0.0, 1.0))

	if actual_speed > 0.15:
		_step_phase += actual_speed * 2.55 * delta
		var step_half := int(floor(_step_phase / PI))
		if step_half != _last_step_half:
			_last_step_half = step_half
			if audio != null and _sway_blend > 0.25:
				audio.play_footstep((step_half & 1) == 0)

	_apply_look(dt)

	if streamer != null:
		streamer.sync_around(position)
	if audio != null:
		audio.update_zone(position.z)
		audio.update_acoustics(self, delta)
	if ui != null:
		ui.set_notebook_prompt_visible(can_write_notebook(), seat != null and seat.available(position))
		if ui.is_debug_open():
			var c := FieldRNG.coordinates(position.x, position.z)
			var key := "%d,%d" % [c.x, c.y]
			var s_val := streamer.seed_val if streamer != null else FieldRNG.DEFAULT_SEED
			var plan: Dictionary = {}
			if streamer != null and streamer.chunks.has(key):
				plan = (streamer.chunks[key] as Dictionary).get("plan", {})
			elif position.z <= FieldRNG.EDGE_Z:
				plan = FieldRNG.make_chunk_plan(s_val, c.x, c.y)
			ui.update_debug_info(position, s_val, plan)


func _process(delta: float) -> void:
	_idle_time += maxf(delta, 0.0)
	_apply_look(delta)
	_update_notebook_audio_duck(delta)
	var post_rect := _get_photo_rect()
	if post_rect != null and post_rect.material is ShaderMaterial:
		var dyaw := yaw - _prev_yaw
		var dpitch := pitch - _prev_pitch
		_prev_yaw = yaw
		_prev_pitch = pitch
		var inv_dt := 1.0 / maxf(delta, 0.001)
		var target_vel := Vector2(-dyaw * inv_dt * 0.0022, dpitch * inv_dt * 0.0022)
		_smooth_motion_vel = _smooth_motion_vel.lerp(target_vel, clampf(delta * 18.0, 0.0, 1.0))
		(post_rect.material as ShaderMaterial).set_shader_parameter("motion_vel", _smooth_motion_vel)


func _update_notebook_audio_duck(delta: float) -> void:
	if _ducked_bus_idx < 0:
		return
	var base_linear := ui.get_user_volume_linear() if (ui != null and ui.has_method("get_user_volume_linear")) else 1.0
	if base_linear <= 0.0001:
		AudioServer.set_bus_volume_db(_ducked_bus_idx, -80.0)
		return
	var base_db := linear_to_db(base_linear)
	var duck_db := 0.0
	if ui != null and ui.is_notebook_open():
		duck_db = WRITING_FOCUS_DUCK_DB if (ui.notebook_text != null and ui.notebook_text.has_focus()) else NOTEBOOK_OPEN_DUCK_DB
	var target_db := base_db + duck_db
	var t := 1.0 - exp(-AUDIO_DUCK_SPEED * maxf(delta, 0.0001))
	_current_bus_db = lerpf(_current_bus_db, target_db, t)
	AudioServer.set_bus_volume_db(_ducked_bus_idx, _current_bus_db)


func _get_photo_rect() -> ColorRect:
	if _photo_rect == null and get_tree() != null and get_tree().root != null:
		_photo_rect = get_tree().root.find_child("PhotoFinishRect", true, false) as ColorRect
	return _photo_rect


func _apply_look(delta: float = -1.0) -> void:
	var dt := delta if delta > 0.0 else get_physics_process_delta_time()
	dt = clampf(dt, 0.0001, 0.05)

	var yaw_t := 1.0 - exp(-TURN_DAMPING * dt)
	var pitch_t := 1.0 - exp(-LOOK_PITCH_DAMPING * dt)
	var prev_render_yaw := _render_yaw

	_render_yaw = lerp_angle(_render_yaw, yaw, yaw_t)
	_render_pitch = lerpf(_render_pitch, pitch, pitch_t)

	var yaw_vel := angle_difference(prev_render_yaw, _render_yaw) / dt
	var target_roll := clampf(-yaw_vel * TURN_ROLL_AMOUNT, -0.022, 0.022)
	_turn_roll = lerpf(_turn_roll, target_roll, 1.0 - exp(-TURN_ROLL_DAMPING * dt))

	rotation.y = _render_yaw
	if camera != null:
		if seat != null and seat.phase != seat.Phase.WALK:
			camera.rotation = Vector3(_render_pitch, 0.0, 0.0)
			return
		var idle_weight := 1.0 - _sway_blend
		var idle_x := sin(_idle_time * IDLE_SWAY_SPEED) * IDLE_SWAY_X * idle_weight
		var idle_y := sin(_idle_time * IDLE_SWAY_SPEED * 0.85 + 0.7) * IDLE_SWAY_Y * idle_weight
		var walk_y := cos(_step_phase * 2.0) * 0.02 * _sway_blend
		camera.position = Vector3(idle_x, BASE_EYE_Y + walk_y + idle_y, 0.01)
		camera.rotation = Vector3(_render_pitch, 0.0, _turn_roll)
