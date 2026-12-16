extends RefCounted

# History is independent of streamed nodes and personal notebook text.
# Only witnessed transitions enter the notebook index.
const GENERATION := "pass-a-v2-1"
const FORMAT := 1
const DEFAULTS := {"delay": 1.6, "dim": 0.20, "reach": 6.0}
var directory := "user://field_memory"
var data := {
	"seed": FieldRNG.DEFAULT_SEED, "visits": {}, "events": [], "pending": {},
	"lights": {}, "observations": [], "preferences": DEFAULTS.duplicate(), "walk": 0
}
var revision := 0
var locked := false
var dirty := false
var warning := ""
var walk := 0
var last_place := ""
var configuration := ""
var visited := {}


func _parse(text: String) -> Variant:
	var parser := JSON.new()
	return parser.data if parser.parse(text) == OK else null


func setup(stream) -> void:
	# Changing the generator or geometry dials must not redirect an old source.
	var dials := [stream.mutation_rate, stream.echo_chance, stream.remove_bias,
		stream.open_region_cap, stream.tight_region_cap, stream.drift_wavelength_scale,
		stream.contrast_bias, stream.braid, stream.maze_pitch_mode, stream.weight_vista,
		stream.weight_open, stream.weight_normal, stream.weight_tight, stream.weight_maze]
	configuration = GENERATION + "-" + JSON.stringify(dials).sha256_text().left(12)
	var damaged := false
	for index in 2:
		var path := directory.path_join("history%d.json" % index)
		if not FileAccess.file_exists(path):
			continue
		var envelope: Variant = _parse(FileAccess.get_file_as_string(path))
		if not envelope is Dictionary or not envelope.get("payload") is String or envelope.payload.sha256_text() != envelope.get("digest"):
			damaged = true
			continue
		if envelope.get("format") != FORMAT:
			locked = true
			warning = "This history needs another version. Saving is disabled."
			return
		var loaded: Variant = _parse(envelope.payload)
		if not loaded is Dictionary or not loaded.has_all(data.keys()) or not loaded.preferences is Dictionary or not loaded.preferences.has_all(DEFAULTS.keys()):
			damaged = true
			continue
		if int(envelope.revision) > revision:
			data = loaded
			revision = int(envelope.revision)
	if damaged:
		if revision == 0:
			locked = true
			warning = "Cannot read Field history. Files preserved. Saving is disabled."
		else:
			warning = "Restored the last readable Field history."


func save() -> bool:
	if locked:
		return false
	dirty = true
	if DirAccess.make_dir_recursive_absolute(directory) == OK:
		var path := directory.path_join("history%d.json" % ((revision + 1) % 2))
		var payload := JSON.stringify(data, "", false, true)
		var record := JSON.stringify({"revision": revision + 1, "format": FORMAT,
			"digest": payload.sha256_text(), "payload": payload})
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file:
			file.store_string(record)
			file.flush()
			var ok := file.get_error() == OK
			file.close()
			if ok and FileAccess.get_file_as_string(path) == record:
				revision += 1
				dirty = false
				warning = ""
				return true
	warning = "History could not be saved. Changes are in this session only."
	return false


func select_world(value: int) -> void:
	if int(data.seed) != value:
		leave()
		data.seed = value
		save()


func leave() -> void:
	walk = 0
	last_place = ""
	visited.clear()
	if dirty:
		save()


func place(cx: int, cz: int) -> String:
	return "%s/%d/%d,%d" % [configuration, int(data.seed), cx, cz]


func visit(pos: Vector3) -> void:
	if pos.z >= FieldRNG.EDGE_Z:
		if walk != 0:
			leave()
		return
	var cell := FieldRNG.coordinates(pos.x, pos.z)
	var key := place(cell.x, cell.y)
	if key == last_place:
		return
	if walk == 0:
		walk = int(data.walk) + 1
		data.walk = walk
	last_place = key
	if visited.has(key):
		return
	visited[key] = true
	var stats: Dictionary = data.visits.get(key, {"count": 0, "first": walk})
	stats.count = int(stats.count) + 1
	stats.last = walk
	data.visits[key] = stats
	dirty = true


func feature(plan: Dictionary, index: int) -> String:
	return place(plan.cx, plan.cz) + "/lamp_%d" % index


func request(plan: Dictionary, index: int, now: float) -> bool:
	var key := feature(plan, index)
	if locked or walk == 0 or plan.threshold or data.pending.has(key):
		return false
	var lamp: Dictionary = plan.lamps[index]
	if not lamp.lit or lamp.power <= 0.01:
		return false
	data.pending[key] = {"key": key, "version": configuration, "seed": int(data.seed),
		"cx": plan.cx, "cz": plan.cz, "lamp": index, "x": lamp.x, "z": lamp.z,
		"walk": walk, "time": now, "due": now + float(data.preferences.delay),
		"level": 1.0 if data.lights.has(key) else data.preferences.dim}
	save()
	return true


func resolve(now: float, witness: Callable, apply: Callable) -> void:
	if locked or data.pending.is_empty():
		return
	for key in data.pending.keys():
		var event: Dictionary = data.pending[key]
		if now < event.due or event.version != configuration:
			continue
		data.pending.erase(key)
		if event.has("kind"):
			if event.kind in ["chalk", "bloom"]:
				data.marks[event.anchor] = event
		elif event.level < 1.0:
			data.lights[key] = event.level
		else:
			data.lights.erase(key)
		event.id = data.events.size()
		data.events.append(event)
		if int(event.seed) == int(data.seed):
			apply.call(event)
			var pose: Dictionary = witness.call(event)
			if not pose.is_empty():
				data.observations.append({"event": event.id, "view": pose, "visit": walk,
					"seen": now, "kept": false, "pair": "", "note": ""})
		save()


func fact(observation: Dictionary) -> String:
	var event: Dictionary = data.events[int(observation.event)]
	if event.has("kind"):
		return {"chalk": "A chalk stroke stayed on the wall.", "touch": "A tap sounded at the wall.",
			"echo": "A quieter tap came back from the same spot.", "still": "The chalk brightened after a pause.",
			"bloom": "A second chalk line appeared beside the first."}.get(event.kind, "A mark remained.")
	return "The ceiling light dimmed." if event.level < 1.0 else "The ceiling light returned to full brightness."


func source(observation: Dictionary) -> Dictionary:
	if not observation.get("kept", false):
		return {}
	var event: Dictionary = data.events[int(observation.event)]
	if event.version != configuration:
		return {}
	var pose: Dictionary = observation.view
	for key in ["x", "z", "yaw", "pitch"]:
		if not is_finite(float(pose[key])):
			return {}
	if pose.z >= FieldRNG.EDGE_Z or absf(pose.pitch) > PlayerController.MAX_PITCH:
		return {}
	if Vector2(pose.x, pose.z).distance_to(Vector2(event.x, event.z)) > 12.0:
		return {}
	var plan := FieldRNG.make_chunk_plan(int(event.seed), int(event.cx), int(event.cz))
	if event.has("kind"):
		return {"seed": int(event.seed), "pose": pose}
	var i := int(event.lamp)
	if i < 0 or i >= plan.lamps.size():
		return {}
	var lamp: Dictionary = plan.lamps[i]
	if not is_equal_approx(lamp.x, event.x) or not is_equal_approx(lamp.z, event.z) or not lamp.lit:
		return {}
	return {"seed": int(event.seed), "pose": pose}
