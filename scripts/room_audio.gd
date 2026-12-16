class_name RoomAudio
extends Node

## Procedural 49 Hz / 60 Hz ambient bed, carpeted footsteps, ray-probed room reverb,
## directional early wall reflections, and line-of-sight fixture occlusion.

const MIX_RATE := 44100.0
const MIX_RATE_INT := 44100
const PROBE_INTERVAL := 0.09
const PROBE_MAX_DIST := 12.0
const BOUNCE_MAX_DIST := 5.2
const SPEED_OF_SOUND := 343.0

static var _cached_fluorescent_loop: AudioStreamWAV

var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var footstep_player: AudioStreamPlayer
var _footstep_streams: Array[AudioStreamWAV] = []
var _bounce_players: Array[AudioStreamPlayer3D] = []
var _bounce_cursor := 0
var _pending_bounces: Array[Dictionary] = []
var _wall_hits: Array[Dictionary] = []
var _footstep_reverb: AudioEffectReverb

var _probe_timer := 0.0
var _reverb_room_size := 0.28
var _reverb_wet := 0.16
var _reverb_damping := 0.62
var _reverb_predelay := 16.0

var rng := RandomNumberGenerator.new()

var enabled := false
var started := false

var target_freq := 49.0
var current_freq := 49.0
var target_osc_gain := 0.022
var current_osc_gain := 0.022
var target_air_cutoff := 210.0
var current_air_cutoff := 210.0
var target_master := 0.0
var current_master := 0.0

var _phase := 0.0
var _hum120_phase := 0.0
var _brown := 0.0
var _lp := 0.0


func _enter_tree() -> void:
	_setup_audio_buses()


func _ready() -> void:
	_setup_audio_buses()
	rng.randomize()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.25

	player = AudioStreamPlayer.new()
	player.stream = gen
	player.bus = &"Ambience"
	player.volume_db = -8.0
	add_child(player)

	footstep_player = AudioStreamPlayer.new()
	footstep_player.bus = &"Footsteps"
	footstep_player.volume_db = -21.0
	add_child(footstep_player)

	for i in range(4):
		var bp := AudioStreamPlayer3D.new()
		bp.name = "WallBouncePlayer_%d" % i
		bp.bus = &"WallBounce"
		bp.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		bp.unit_size = 1.6
		bp.max_distance = 12.0
		add_child(bp)
		_bounce_players.append(bp)

	_build_footstep_bank()


func _setup_audio_buses() -> void:
	if AudioServer.get_bus_index(&"FixturesDirect") != -1:
		var idx_f := AudioServer.get_bus_index(&"Footsteps")
		if idx_f != -1 and AudioServer.get_bus_effect_count(idx_f) > 0:
			_footstep_reverb = AudioServer.get_bus_effect(idx_f, 0) as AudioEffectReverb
		return

	_ensure_bus(&"Ambience", &"Master")

	var fs_idx := _ensure_bus(&"Footsteps", &"Master")
	var fs_rev := AudioEffectReverb.new()
	fs_rev.room_size = _reverb_room_size
	fs_rev.damping = _reverb_damping
	fs_rev.spread = 0.72
	fs_rev.hipass = 0.12
	fs_rev.dry = 0.92
	fs_rev.wet = _reverb_wet
	fs_rev.predelay_msec = _reverb_predelay
	fs_rev.predelay_feedback = 0.14
	AudioServer.add_bus_effect(fs_idx, fs_rev)
	_footstep_reverb = fs_rev

	var wb_idx := _ensure_bus(&"WallBounce", &"Master")
	var wb_lp := AudioEffectLowPassFilter.new()
	wb_lp.cutoff_hz = 1950.0
	wb_lp.resonance = 0.45
	AudioServer.add_bus_effect(wb_idx, wb_lp)
	var wb_rev := AudioEffectReverb.new()
	wb_rev.room_size = 0.44
	wb_rev.damping = 0.60
	wb_rev.spread = 0.55
	wb_rev.dry = 0.86
	wb_rev.wet = 0.28
	wb_rev.predelay_msec = 8.0
	AudioServer.add_bus_effect(wb_idx, wb_rev)

	var fd_idx := _ensure_bus(&"FixturesDirect", &"Master")
	var fd_rev := AudioEffectReverb.new()
	fd_rev.room_size = 0.40
	fd_rev.damping = 0.52
	fd_rev.spread = 0.60
	fd_rev.dry = 0.95
	fd_rev.wet = 0.08
	fd_rev.predelay_msec = 14.0
	AudioServer.add_bus_effect(fd_idx, fd_rev)

	var fo_idx := _ensure_bus(&"FixturesOccluded", &"Master")
	var fo_lp := AudioEffectLowPassFilter.new()
	fo_lp.cutoff_hz = 850.0
	fo_lp.resonance = 0.35
	AudioServer.add_bus_effect(fo_idx, fo_lp)
	var fo_rev := AudioEffectReverb.new()
	fo_rev.room_size = 0.50
	fo_rev.damping = 0.68
	fo_rev.spread = 0.70
	fo_rev.dry = 0.90
	fo_rev.wet = 0.15
	AudioServer.add_bus_effect(fo_idx, fo_rev)


static func _ensure_bus(bus_name: StringName, send_to: StringName) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, send_to)
	return idx


func ensure_started() -> void:
	if started:
		return
	started = true
	enabled = true
	target_master = 0.34
	AudioServer.set_bus_mute(0, false)
	player.play()
	playback = player.get_stream_playback() as AudioStreamGeneratorPlayback


func toggle() -> bool:
	if not started:
		ensure_started()
		return enabled
	enabled = not enabled
	target_master = 0.34 if enabled else 0.0
	AudioServer.set_bus_mute(0, not enabled)
	return enabled


func update_zone(player_z: float) -> void:
	var in_field := player_z < FieldRNG.EDGE_Z
	target_freq = 60.0 if in_field else 49.0
	target_osc_gain = 0.032 if in_field else 0.022
	target_air_cutoff = 480.0 if in_field else 210.0


func play_footstep(is_left: bool) -> void:
	if _footstep_streams.is_empty() or not enabled:
		return
	var idx := rng.randi_range(0, _footstep_streams.size() - 1)
	var stream := _footstep_streams[idx]
	footstep_player.stream = stream
	var base_pitch := 0.96 if is_left else 1.03
	var pitch := base_pitch + rng.randf_range(-0.03, 0.03)
	footstep_player.pitch_scale = pitch
	footstep_player.volume_db = -24.2 + rng.randf_range(-1.5, 1.0)
	footstep_player.play()

	var bounce_count := mini(2, _wall_hits.size())
	for i in range(bounce_count):
		var hit: Dictionary = _wall_hits[i]
		var dist: float = float(hit["dist"])
		if dist < 0.45 or dist > BOUNCE_MAX_DIST:
			continue
		var hit_pos: Vector3 = hit["pos"]
		_pending_bounces.append({
			"delay": clampf((2.0 * dist) / SPEED_OF_SOUND, 0.004, 0.032),
			"pos": Vector3(hit_pos.x, 1.05, hit_pos.z),
			"vol": -32.5 - dist * 1.45,
			"pitch": pitch * 0.94,
			"stream": stream,
		})


func update_acoustics(listener: Node3D, delta: float) -> void:
	if listener == null or not listener.is_inside_tree():
		return
	_probe_timer -= delta
	if _probe_timer > 0.0:
		return
	_probe_timer = PROBE_INTERVAL

	var world_3d := listener.get_world_3d()
	if world_3d == null:
		return
	var space := world_3d.direct_space_state
	if space == null:
		return

	var eye_pos := listener.global_position + Vector3(0.0, 1.58, 0.0)
	var exclude: Array[RID] = []
	if listener is CollisionObject3D:
		exclude.append((listener as CollisionObject3D).get_rid())

	var dist_sum := 0.0
	_wall_hits.clear()
	for k in range(8):
		var angle := float(k) * TAU / 8.0
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var query := PhysicsRayQueryParameters3D.create(eye_pos, eye_pos + dir * PROBE_MAX_DIST)
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			dist_sum += PROBE_MAX_DIST
		else:
			var hit_pos: Vector3 = hit["position"]
			var d := eye_pos.distance_to(hit_pos)
			dist_sum += d
			if d <= BOUNCE_MAX_DIST:
				_wall_hits.append({"pos": hit_pos, "dist": d})

	if _wall_hits.size() > 1:
		_wall_hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["dist"]) < float(b["dist"])
		)

	var avg_dist := dist_sum / 8.0
	var openness := clampf((avg_dist - 1.8) / 8.5, 0.0, 1.0)
	var smooth := clampf(PROBE_INTERVAL * 4.5, 0.0, 1.0)
	_reverb_room_size = lerpf(_reverb_room_size, lerpf(0.24, 0.72, openness), smooth)
	_reverb_wet = lerpf(_reverb_wet, lerpf(0.15, 0.28, openness), smooth)
	_reverb_damping = lerpf(_reverb_damping, lerpf(0.64, 0.46, openness), smooth)
	_reverb_predelay = lerpf(_reverb_predelay, lerpf(14.0, 38.0, openness), smooth)

	if _footstep_reverb != null:
		_footstep_reverb.room_size = _reverb_room_size
		_footstep_reverb.wet = _reverb_wet
		_footstep_reverb.damping = _reverb_damping
		_footstep_reverb.predelay_msec = _reverb_predelay

	if get_tree() == null:
		return
	var occ_smooth := clampf(PROBE_INTERVAL * 8.0, 0.0, 1.0)
	for node in get_tree().get_nodes_in_group(&"fluorescent_hum"):
		if not (node is AudioStreamPlayer3D):
			continue
		var hum := node as AudioStreamPlayer3D
		if not hum.is_inside_tree():
			continue
		var target_pos := hum.global_position - Vector3(0.0, 0.14, 0.0)
		var lamp_dist := eye_pos.distance_to(target_pos)
		if lamp_dist > 12.5:
			continue
		var occ_query := PhysicsRayQueryParameters3D.create(eye_pos, target_pos)
		occ_query.exclude = exclude
		var occ_hit := space.intersect_ray(occ_query)
		var is_occluded := false
		if not occ_hit.is_empty():
			var block_dist := eye_pos.distance_to(occ_hit["position"] as Vector3)
			is_occluded = block_dist < lamp_dist - 0.35

		var cur_blend := float(hum.get_meta(&"occ_blend", 0.0))
		var target_blend := 1.0 if is_occluded else 0.0
		var next_blend := lerpf(cur_blend, target_blend, occ_smooth)
		hum.set_meta(&"occ_blend", next_blend)
		hum.bus = &"FixturesOccluded" if next_blend >= 0.5 else &"FixturesDirect"
		var base_db := float(hum.get_meta(&"base_volume_db", -27.2))
		hum.volume_db = base_db - 4.8 * next_blend


static func get_fluorescent_loop_stream() -> AudioStreamWAV:
	if _cached_fluorescent_loop != null:
		return _cached_fluorescent_loop

	# 2.0-second seamless loop: all frequencies are multiples of 0.5 Hz for zero-click wrap.
	# Matches measured magnetic ballast comb (strong 120*k Hz up to 1.44 kHz, crisp mechanical buzz, minimal 180/300 odd resonance).
	var duration := 2.0
	var count := int(MIX_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)

	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = 23117
	var lp_room := 0.0
	var buzz_lp := 0.0
	var buzz_hp_prev := 0.0

	for i in range(count):
		var t := float(i) / MIX_RATE
		# 120 Hz magnetostriction mechanical buzz comb (dominant 360 Hz, 240 Hz, 120 Hz + upper mechanical rattle up to 1440 Hz)
		var comb := sin(TAU * 60.0 * t + 0.10) * 0.15
		comb += sin(TAU * 120.0 * t + 0.25) * 0.62
		comb += sin(TAU * 240.0 * t + 0.70) * 0.72
		comb += sin(TAU * 360.0 * t + 1.15) * 1.00
		comb += sin(TAU * 480.0 * t + 1.85) * 0.20
		comb += sin(TAU * 600.0 * t + 2.40) * 0.17
		comb += sin(TAU * 720.0 * t + 0.50) * 0.065
		comb += sin(TAU * 840.0 * t + 1.30) * 0.093
		comb += sin(TAU * 960.0 * t + 2.10) * 0.035
		comb += sin(TAU * 1080.0 * t + 0.90) * 0.058
		comb += sin(TAU * 1200.0 * t + 1.65) * 0.101
		comb += sin(TAU * 1320.0 * t + 2.75) * 0.067
		comb += sin(TAU * 1440.0 * t + 0.40) * 0.027
		# Tiny 3840 Hz tube/driver filament harmonic from reference clip (-13.5 dB peak -> very quiet)
		comb += sin(TAU * 3840.0 * t + 0.85) * 0.014

		# 120 Hz rectified mechanical vibration envelope + dry broadband electrical chatter (800-4000 Hz)
		var white := local_rng.randf_range(-1.0, 1.0)
		buzz_lp = buzz_lp * 0.68 + white * 0.32
		var buzz_band := buzz_lp - buzz_hp_prev * 0.65
		buzz_hp_prev = buzz_lp
		var cycle_120 := 0.5 + 0.5 * sin(TAU * 120.0 * t)
		var mech_buzz := buzz_band * (0.045 + 0.065 * cycle_120 * cycle_120)

		# Soft steady fixture air/housing floor
		lp_room = lp_room * 0.92 + white * 0.08
		var sample := clampf(comb * 0.23 + mech_buzz + lp_room * 0.045, -0.95, 0.95)
		var pcm := clampi(int(round(sample * 32767.0)), -32768, 32767)
		data.encode_s16(i * 2, pcm)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE_INT
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	wav.data = data
	_cached_fluorescent_loop = wav
	return wav


func _build_footstep_bank() -> void:
	var duration := 0.115
	var count := int(MIX_RATE * duration)
	for v in range(4):
		var data := PackedByteArray()
		data.resize(count * 2)
		var lp_brush := 0.0
		var hp_prev := 0.0
		var lp_soft := 0.0
		var freq_start := 62.0 + float(v) * 3.0

		for i in range(count):
			var t := float(i) / MIX_RATE
			var norm_t := t / duration
			var attack := clampf(t / 0.018, 0.0, 1.0)
			var decay := exp(-norm_t * 4.8)
			var tail_fade := clampf((1.0 - norm_t) / 0.22, 0.0, 1.0)

			# Soft cushioned carpet weight thump
			var f := lerpf(freq_start, 34.0, norm_t)
			var thump := sin(TAU * f * t) * 0.24 * exp(-norm_t * 5.8)

			# Muffled wool/carpet pile brush
			var white := rng.randf_range(-1.0, 1.0)
			lp_brush = lp_brush * 0.94 + white * 0.06
			var band := lp_brush - hp_prev * 0.35
			hp_prev = lp_brush
			lp_soft = lp_soft * 0.80 + band * 0.20
			var brush := lp_soft * 0.24 * exp(-pow((norm_t - 0.30) / 0.32, 2.0))

			var sample := clampf((thump + brush) * attack * decay * tail_fade, -0.95, 0.95)
			var pcm := clampi(int(round(sample * 32767.0)), -32768, 32767)
			data.encode_s16(i * 2, pcm)

		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = MIX_RATE_INT
		wav.stereo = false
		wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
		wav.data = data
		_footstep_streams.append(wav)


func _process(delta: float) -> void:
	if not _pending_bounces.is_empty():
		for i in range(_pending_bounces.size() - 1, -1, -1):
			var b: Dictionary = _pending_bounces[i]
			var rem: float = float(b["delay"]) - delta
			if rem <= 0.0:
				if enabled and not _bounce_players.is_empty():
					var bp := _bounce_players[_bounce_cursor % _bounce_players.size()]
					_bounce_cursor += 1
					bp.global_position = b["pos"] as Vector3
					bp.stream = b["stream"] as AudioStreamWAV
					bp.volume_db = float(b["vol"])
					bp.pitch_scale = float(b["pitch"])
					bp.play()
				_pending_bounces.remove_at(i)
			else:
				b["delay"] = rem

	if not started or playback == null:
		return

	var k_freq := 1.0 - exp(-delta / 0.5)
	var k_gain := 1.0 - exp(-delta / 0.4)
	var k_air := 1.0 - exp(-delta / 0.7)
	var k_master := 1.0 - exp(-delta / 0.3)

	current_freq = lerpf(current_freq, target_freq, k_freq)
	current_osc_gain = lerpf(current_osc_gain, target_osc_gain, k_gain)
	current_air_cutoff = lerpf(current_air_cutoff, target_air_cutoff, k_air)
	current_master = lerpf(current_master, target_master, k_master)

	var frames_available := playback.get_frames_available()
	if frames_available <= 0:
		return

	var phase_step := TAU * current_freq / MIX_RATE
	var hum120_step := TAU * 120.0 / MIX_RATE
	var rc := 1.0 / (TAU * maxf(20.0, current_air_cutoff))
	var dt := 1.0 / MIX_RATE
	var alpha := dt / (rc + dt)

	for _i in range(frames_available):
		_phase = fmod(_phase + phase_step, TAU)
		_hum120_phase = fmod(_hum120_phase + hum120_step, TAU)
		var osc := sin(_phase) * current_osc_gain + sin(_hum120_phase) * 0.004

		var white := rng.randf_range(-1.0, 1.0)
		_brown = (_brown + 0.02 * white) / 1.02
		var raw_air := _brown * 2.8
		_lp = _lp + alpha * (raw_air - _lp)
		var air := _lp * 0.018

		var sample := clampf((osc + air) * current_master, -0.95, 0.95)
		playback.push_frame(Vector2(sample, sample))
