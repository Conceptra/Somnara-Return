extends RefCounted

# A set is the compatibility unit. All links read the same unmodified field.
const BUILTIN := {
 "version": 2,
 "id": "yellow_rooms",
 "name": "Yellow Rooms · Crosscurrents",
 "generation": "pass-a-v2-1",
 "revision": 1,
 "packs": [
  {
   "id": "chalk",
   "boundary": "fluid",
   "scale": 24,
   "threshold": 0.22,
   "axes": {
    "contact": 0.9,
    "stillness": 0.42,
    "residue": 0.97,
    "perception": 0.65,
    "delay": 0.24,
    "light": 0.78,
    "hum": 0.44,
    "wear": 0.8
   }
  },
  {
   "id": "undertone",
   "boundary": "fluid",
   "scale": 31,
   "threshold": 0.26,
   "axes": {
    "contact": 0.6,
    "stillness": 0.96,
    "residue": 0.5,
    "perception": 0.86,
    "delay": 0.56,
    "light": 0.52,
    "hum": 0.89,
    "wear": 0.4
   }
  },
  {
   "id": "drain",
   "boundary": "fluid",
   "scale": 17,
   "threshold": 0.51,
   "axes": {
    "contact": 0.34,
    "stillness": 0.51,
    "residue": 0.18,
    "perception": 0.4,
    "delay": 0.95,
    "light": 0.04,
    "hum": 0.1,
    "wear": 0.1
   }
  },
  {
   "id": "concrete",
   "boundary": "hard",
   "scale": 28,
   "threshold": 0.74,
   "axes": {
    "contact": 0.32,
    "stillness": 0.25,
    "residue": 0.8,
    "perception": 0.38,
    "delay": 0.73,
    "light": 0.55,
    "hum": 0.51,
    "wear": 0.05
   }
  }
 ],
 "links": [
  {
   "a": "chalk",
   "b": "undertone",
   "gain": [
    0.8,
    0.64
   ]
  },
  {
   "a": "chalk",
   "b": "drain",
   "gain": [
    -0.91,
    0.88
   ]
  },
  {
   "a": "undertone",
   "b": "drain",
   "gain": [
    0.45,
    0
   ]
  }
 ]
}
const KEYS := ["contact", "stillness", "residue", "perception", "delay", "light", "hum", "wear"]
const LIMIT := 32768
var history
var folder := ""
var library := {}
var current := {}
var warnings := PackedStringArray()
var selected := ""
var quiet := false
var full_effects := false
var touch_range := 2.0
var hold_seconds := 3.0
var seed_value := 0


static func _bounded(v: Variant, low: float, high: float) -> bool:
	return typeof(v) in [TYPE_FLOAT, TYPE_INT] and is_finite(v) and v >= low and v <= high


static func _id(v: Variant) -> bool:
	return v is String and v.length() <= 40 and v.is_valid_ascii_identifier() and v == v.to_lower()


static func problem(spec: Variant) -> String:
	if not spec is Dictionary or spec.size() != 7 or spec.get("version") != 2 or spec.get("generation") != BUILTIN.generation:
		return "Expected a v2 Field set for " + BUILTIN.generation
	if not _id(spec.get("id")) or not _bounded(spec.get("revision"), 1, 99999) or int(spec.revision) != spec.revision:
		return "Invalid set identifier or revision."
	if not spec.get("name") is String or spec.name.strip_edges().is_empty() or spec.name.length() > 44 or spec.name.contains("\n"):
		return "Invalid set name."
	if not spec.get("packs") is Array or spec.packs.is_empty() or spec.packs.size() > 12 or not spec.get("links") is Array or spec.links.size() > 66:
		return "Use 1–12 packs and at most one relationship per pair."
	var ids := {}
	for p in spec.packs:
		if not p is Dictionary or p.size() != 5 or not _id(p.get("id")) or ids.has(p.id):
			return "Invalid or repeated pack ID."
		ids[p.id] = true
		if p.get("boundary") not in ["hard", "fluid"] or not _bounded(p.get("scale"), 6, 160) or not _bounded(p.get("threshold"), 0, 0.95):
			return "Invalid boundary, scale or threshold."
		if not p.get("axes") is Dictionary or p.axes.size() != KEYS.size():
			return "Expected all eight rule axes."
		for axis in KEYS:
			if not _bounded(p.axes.get(axis), 0, 1):
				return "Expected " + axis + " between zero and one."
	var pairs := {}
	for link in spec.links:
		if not link is Dictionary or link.size() != 3 or not link.get("a") is String or not link.get("b") is String or not ids.has(link.a) or not ids.has(link.b) or link.a == link.b:
			return "A relationship needs two different known packs."
		if not link.get("gain") is Array or link.gain.size() != 2 or not _bounded(link.gain[0], -1, 1) or not _bounded(link.gain[1], -1, 1):
			return "Each relationship needs two signed gains."
		if pairs.has(link.a + "/" + link.b) or pairs.has(link.b + "/" + link.a):
			return "Repeated relationship."
		pairs[link.a + "/" + link.b] = true
	return ""


static func canonical(spec: Dictionary) -> Dictionary:
	var out := spec.duplicate(true)
	# JSON parses all numbers as floats. Canonicalize built-in and external
	# numeric representations before hashing, mixing or pinning a set.
	out.revision = int(out.revision)
	out.version = 2
	for layer in out.packs:
		layer.threshold = float(layer.threshold)
		layer.scale = float(layer.scale)
		for key in KEYS:
			layer.axes[key] = float(layer.axes[key])
	out.packs.sort_custom(func(a,b): return a.id < b.id)
	for pair in out.links:
		pair.gain = [float(pair.gain[0]), float(pair.gain[1])]
		if pair.a > pair.b:
			var a: String = pair.a
			pair.a = pair.b
			pair.b = a
			pair.gain.reverse()
	out.links.sort_custom(func(a,b): return a.a + "/" + a.b < b.a + "/" + b.b)
	return out


static func fingerprint(spec: Dictionary) -> String:
	return JSON.stringify(canonical(spec), "", true, true).sha256_text()


func setup(store) -> void:
	history = store
	folder = history.directory.path_join("field_sets")
	var prefs: Dictionary = history.data.get_or_add("field_settings", {})
	history.data.get_or_add("bindings", {})
	history.data.get_or_add("sets", {})
	history.data.get_or_add("marks", {})
	selected = prefs.get("selected", BUILTIN.id)
	quiet = prefs.get("quiet", false)
	full_effects = prefs.get("full_effects", false)
	touch_range = prefs.get("touch_range", 2.0)
	hold_seconds = prefs.get("hold_seconds", 3.0)
	rescan()
	bind_seed(int(history.data.seed))


func save_settings() -> void:
	history.data.field_settings = {"selected": selected, "quiet": quiet, "full_effects": full_effects,
		"hold_seconds": hold_seconds, "touch_range": touch_range}
	history.save()


func _read(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	var parser := JSON.new()
	if f and f.get_length() <= LIMIT and parser.parse(f.get_as_text()) == OK:
		return parser.data
	return null


func rescan() -> void:
	library = {BUILTIN.id: canonical(BUILTIN)}
	warnings.clear()
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		warnings.append("Cannot open the Field sets folder.")
		return
	var files := DirAccess.get_files_at(folder)
	files.sort()
	for name in files:
		if name.get_extension().to_lower() != "json":
			continue
		var spec: Variant = _read(folder.path_join(name))
		var issue := problem(spec)
		if issue == "" and library.has(spec.id):
			issue = "Duplicate set ID."
		if issue.is_empty():
			library[spec.id] = canonical(spec)
		else:
			warnings.append(name + " — " + issue)
	if not library.has(selected):
		warnings.append("Missing selection. New seeds use " + BUILTIN.name)
		selected = BUILTIN.id
		if not current.is_empty():
			save_settings()
	if not current.is_empty() and (not library.has(current.id) or fingerprint(library[current.id]) != fingerprint(current)):
		warnings.append("Active set missing or changed. Keeping its saved copy.")


func install(path: String) -> String:
	var spec: Variant = _read(path)
	var issue := problem(spec)
	if not issue.is_empty():
		return issue
	var dest := folder.path_join("set_" + str(spec.id) + ".json")
	if library.has(spec.id) or FileAccess.file_exists(dest):
		return "Set ID already installed."
	var bytes := JSON.stringify(spec, "", true, true).to_utf8_buffer()
	if bytes.size() > LIMIT:
		return "Set exceeds 32 KiB."
	var f := FileAccess.open(dest, FileAccess.WRITE)
	if not f or not f.store_buffer(bytes):
		return "Could not save the set."
	f.close()
	rescan()
	if not library.has(spec.id):
		return "Cannot read installed set."
	selected = spec.id
	save_settings()
	return ""


func bind_seed(value: int) -> void:
	seed_value = value
	var key: String = history.configuration + "/" + str(value)
	var data: Dictionary = history.data
	var digest: String = data.bindings.get(key, "")
	if digest.is_empty():
		current = library.get(selected, canonical(BUILTIN))
		digest = fingerprint(current)
		data.bindings[key] = digest
		data.sets[digest] = current.duplicate(true)
		history.dirty = true
	else:
		var saved: Variant = data.sets.get(digest)
		if problem(saved) != "" or fingerprint(saved) != digest:
			warnings.append("Damaged set. Saved binding preserved. Using built-in rules.")
			current = canonical(BUILTIN)
			return
		current = saved
		if not library.has(current.id) or fingerprint(library[current.id]) != digest:
			var msg := "Active set missing or changed. Keeping its saved copy."
			if not warnings.has(msg):
				warnings.append(msg)


func _noise(point: Vector2, layer: Dictionary) -> float:
	var v: Vector2 = point / float(layer.scale)
	var base := v.floor()
	var f := v - base
	f = f * f * (Vector2(3, 3) - f * 2)
	var result := 0.0
	for i in 2:
		for j in 2:
			var h := ("%d/%s/%d/%d" % [seed_value, layer.id, base.x+i, base.y+j]).sha256_text().left(8).hex_to_int()
			result += (float(h) / 4294967295.0) * (f.x if i else 1.0-f.x) * (f.y if j else 1.0-f.y)
	return result


func sample(point: Vector2) -> Dictionary:
	var raw := {}
	var hard := ""
	var greatest := -1.0
	for layer in current.packs:
		var v := _noise(point, layer)
		var w := smoothstep(layer.threshold, 1.0, v)
		if layer.boundary == "hard":
			if v >= layer.threshold and w > greatest:
				greatest = w
				hard = layer.id
			w = 0
		raw[layer.id] = w
	var strength := raw.duplicate()
	if hard != "":
		for id in raw:
			strength[id] = 1.0 if id == hard else 0.0
	else:
		for pair in current.links:
			var overlap: float = raw[pair.a] * raw[pair.b]
			strength[pair.a] += overlap * pair.gain[0]
			strength[pair.b] += overlap * pair.gain[1]
	var total := 0.0 if hard != "" else 0.12
	for id in strength:
		strength[id] = clampf(strength[id], 0, 2)
		total += strength[id]
	var axes := {}
	for axis in KEYS:
		axes[axis] = 0.0 if hard != "" else 0.06 / total
	for layer in current.packs:
		strength[layer.id] /= total
		for axis in KEYS:
			axes[axis] += layer.axes[axis] * strength[layer.id]
	return {"axes": axes, "weights": strength, "hard": hard, "raw": raw}
