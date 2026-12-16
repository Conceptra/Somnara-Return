extends RefCounted

enum Phase { WALK, LOWER, SEATED, RISE }

var phase := Phase.WALK
var chair: Node3D
var collider: StaticBody3D
var page: Node3D
var rest: Vector3
var collider_rest: Vector3
var approach: Vector3
var standing_angles: Vector2
var start_angles: Vector2
var standing_height: float
var elapsed := 0.0
var turning := false
var toward_page := false
var manual := false
var settings: Dictionary
var motion: Dictionary


func _init(den: Node3D, preferences: Dictionary) -> void:
	chair = den.get_node("ReturnChair")
	collider = den.get_node("ChairCollider")
	page = den.get_node("OpenNotebook")
	rest = chair.position
	collider_rest = collider.position
	settings = preferences


func available(pos: Vector3) -> bool:
	return phase == Phase.WALK and pos.z >= rest.z and pos.distance_to(rest) <= 1.45


func toggle(p) -> void:
	if available(p.position):
		# The Den is fixed. Reserve the exact clear point from which we sat.
		approach = p.position
		standing_angles = Vector2(p._render_yaw, p._render_pitch)
		standing_height = p.camera.position.y
		start_angles = standing_angles
		motion = settings.duplicate()
		p.get_node("CollisionShape3D").set_deferred("disabled", true)
		p.velocity = Vector3.ZERO
		p._smoothed_move_vel = Vector2.ZERO
		p._sway_blend = 0.0
		p._turn_roll = 0.0
		phase = Phase.LOWER
		manual = false
	elif phase == Phase.SEATED:
		start_angles = Vector2(p._render_yaw, p._render_pitch)
		phase = Phase.RISE
		turning = false
		manual = false
	else:
		return
	elapsed = 0.0
	advance(p, 0.0)


func interrupt() -> void:
	if phase == Phase.LOWER or phase == Phase.SEATED:
		manual = true
		turning = false


func glance(p, at_page: bool, delay := 0.0) -> void:
	if phase != Phase.SEATED:
		return
	start_angles = Vector2(p._render_yaw, p._render_pitch)
	toward_page = at_page
	manual = false
	turning = true
	elapsed = -delay
	advance(p, 0.0)


func _angles(eye: Vector3, at_page: bool) -> Vector2:
	var target := page.global_position + Vector3.UP * 0.018
	if not at_page:
		target = Vector3(settings.center, settings.sill + settings.height * 0.35, FieldRNG.EDGE_Z)
	var direction := (target - eye).normalized()
	return Vector2(atan2(-direction.x, -direction.z), asin(direction.y))


func _aim(p, target: Vector2, weight: float) -> void:
	p.yaw = lerp_angle(start_angles.x, target.x, weight)
	p.pitch = lerpf(start_angles.y, target.y, weight)
	p._render_yaw = p.yaw
	p._render_pitch = p.pitch
	if motion.reduced:
		p._prev_yaw = p.yaw
		p._prev_pitch = p.pitch


func advance(p, delta: float) -> void:
	elapsed += delta
	if phase == Phase.SEATED:
		if turning:
			var u := 1.0 if motion.reduced else smoothstep(0.0, motion.gaze, elapsed)
			_aim(p, _angles(p.camera.global_position, toward_page), u)
			turning = u < 1.0
		return
	# Lead with the slide, then lower the eyes. Reverse the same path to stand.
	var t := 1.0 if motion.reduced else clampf(elapsed / motion.duration, 0.0, 1.0)
	var progress := t if phase == Phase.LOWER else 1.0 - t
	var slide := Vector3.BACK * float(motion.pull) * smoothstep(0.0, 0.55, progress)
	chair.position = rest + slide
	collider.position = collider_rest + slide
	var seat := rest + Vector3.BACK * (float(motion.pull) - 0.055)
	p.position = approach.lerp(seat, smoothstep(0.12, 0.88, progress))
	p.camera.position = Vector3(0, lerpf(standing_height, motion.eye, smoothstep(0.32, 1.0, progress)), 0.01)
	if phase == Phase.RISE:
		_aim(p, standing_angles, smoothstep(0.0, 1.0, t))
	elif not manual:
		_aim(p, _angles(seat + Vector3.UP * float(motion.eye), true), smoothstep(0.08, 1.0, t))
	if t < 1.0:
		return
	if phase == Phase.RISE:
		p.position = approach
		p.get_node("CollisionShape3D").set_deferred("disabled", false)
		phase = Phase.WALK
		return
	phase = Phase.SEATED
	toward_page = true
	if motion.auto and not manual:
		glance(p, false, motion.delay)
