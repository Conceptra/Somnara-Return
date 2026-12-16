extends Control

# Project nearby graybox bounds into a single HUD. No labels or colliders
# are added to the streamed rooms. The centered object gets first choice.
var packs: RefCounted
var quiet := false
var ui: NotebookUI
var labels: Array[Dictionary] = []
var _elapsed := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _physics_process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	visible = not quiet and packs != null and packs.show_tags and not ui.is_blocking_input() and camera != null
	if not visible:
		return
	_elapsed += delta
	if _elapsed < 1.0 / 30.0:
		return
	_elapsed = 0.0
	labels.clear()
	var origin := camera.global_position
	var forward := -camera.global_basis.z
	var reach: float = packs.tag_distance
	var candidates: Array[Dictionary] = []
	var headers: Array[AABB] = []
	var eye_line := origin + forward * reach
	var space := camera.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.exclude = [ui.get_parent().get_node("Player").get_rid()]
	query.from = origin
	for item in get_tree().get_nodes_in_group(&"pack_placeholders"):
		var mi := item as MeshInstance3D
		if not mi.is_visible_in_tree():
			continue
		var bounds: AABB = mi.global_transform * mi.get_aabb()
		var tag := str(mi.get_meta(&"asset_tag"))
		# The two faces of the Den lintel intentionally have no physics body.
		if tag == "door_lintel":
			headers.append(bounds)
		var hit: Variant = bounds.intersects_segment(origin, eye_line)
		var point := bounds.get_center()
		# Aim at solid surfaces instead of the empty space under the desk or inside a frame.
		if tag.begins_with("threshold_doorframe"):
			hit = null
			var width_axis := 0 if bounds.size.x > bounds.size.z else 2
			point[width_axis] = bounds.position[width_axis] + 0.02 * bounds.size[width_axis]
			var jamb: Variant = bounds.intersects_segment(origin, point)
			if jamb != null:
				point = jamb
		elif tag == "return_desk":
			point = bounds.position + bounds.size * Vector3(0.12, 0.98, 0.99)
		elif tag == "open_notebook":
			point = bounds.position + bounds.size * Vector3(0.12, 1.0, 0.50)
		elif hit != null:
			point = hit
		else:
			# Use the front face, with a nearby anchor for room-sized planes.
			var nearest := origin.clamp(bounds.position, bounds.end)
			if origin.distance_squared_to(nearest) > reach * reach:
				continue
			var face: Variant = bounds.intersects_segment(origin, point)
			if face != null:
				point = face
			if bounds.get_longest_axis_size() > 4.0:
				var ahead := (origin + forward * 3.65).clamp(bounds.position, bounds.end)
				point = point.lerp(ahead, 0.94)
		var distance := origin.distance_to(point)
		if distance > reach or distance < 0.08 or camera.is_position_behind(point):
			continue
		var anchor := camera.unproject_position(point)
		if not Rect2(Vector2.ZERO, size).has_point(anchor):
			continue
		query.to = point.move_toward(origin, 0.055)
		var obstruction := space.intersect_ray(query)
		# The chair uses a full-height walking box. A ray above the seat can
		# pass through its empty front half on the way to the book.
		if tag == "open_notebook" and obstruction.get("collider") != null and obstruction.collider.name == &"ChairCollider":
			var body := obstruction.collider as StaticBody3D
			var back := AABB(body.global_position + Vector3(-0.235, 0.0, 0.15), Vector3(0.47, 0.45, 0.07))
			if back.intersects_segment(query.from, query.to) == null:
				query.exclude = [ui.get_parent().get_node("Player").get_rid(), body.get_rid()]
				obstruction = space.intersect_ray(query)
				query.exclude = [ui.get_parent().get_node("Player").get_rid()]
		if not obstruction.is_empty():
			continue
		candidates.append({"tag": tag, "anchor": anchor, "sight_end": query.to,
			"distance": distance, "focused": hit != null})
	candidates.sort_custom(func(a, b):
		if a.focused != b.focused:
			return a.focused
		return a.distance < b.distance)
	var font := get_theme_default_font()
	for item in candidates:
		if headers.any(func(header): return header.intersects_segment(origin, item.sight_end) != null):
			continue
		# Two sides of one lintel or adjacent trims can project to the same pixel.
		if labels.any(func(other): return item.tag == other.tag and (item.tag == "den_window" or item.anchor.distance_to(other.anchor) < 24.0)):
			continue
		var extent := font.get_string_size(item.tag, HORIZONTAL_ALIGNMENT_LEFT, -1, packs.tag_size).ceil() + Vector2(16, 8)
		var start: Vector2 = item.anchor - Vector2(extent.x * 0.5, extent.y + 15)
		if item.focused:
			start.y += extent.y + 42
		for step in [0, -1, 1, -2, 2, -3, 3, -4, 4]:
			var pos := start + Vector2(0, step * (extent.y + 5))
			var box := Rect2(pos.clamp(Vector2(6,6), size - extent - Vector2(6,6)).round(), extent)
			if labels.any(func(other): return box.grow(2).intersects(other.box)):
				continue
			item.box = box
			labels.append(item)
			break
	queue_redraw()


func _draw() -> void:
	if packs == null:
		return
	var font := get_theme_default_font()
	for label in labels:
		var box: Rect2 = label.box
		var point: Vector2 = label.anchor
		var ink := Color("ffe1a8") if label.focused else Color("f5f3eb")
		draw_line(point, point.clamp(box.position, box.end), ink, 1.5, true)
		draw_circle(point, 3.0, ink)
		draw_rect(box, Color(0.04, 0.04, 0.04, 0.83))
		draw_string(font, box.position + Vector2(8, 4 + font.get_ascent(packs.tag_size)),
			label.tag, HORIZONTAL_ALIGNMENT_LEFT, -1, packs.tag_size, ink)
