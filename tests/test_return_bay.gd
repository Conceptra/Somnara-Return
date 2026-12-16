extends SceneTree

# An actual swept player capsule and a view through the former closed bay.
# Do not depend on lighting or on player preferences for either check.
func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var field := FieldStreamer.new()
	root.add_child(field)
	field.setup(1001, MaterialLibrary.new())
	var plan := FieldRNG.make_chunk_plan(1001, -3, 18)
	field.add_child(field._build_chunk(plan))
	var player := preload("res://scenes/Player.tscn").instantiate() as CharacterBody3D
	root.add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	player.position = Vector3(-33.70, 0, -227.0)
	await physics_frame
	await physics_frame
	var eye := player.position + Vector3.UP * PlayerController.BASE_EYE_Y
	var query := PhysicsRayQueryParameters3D.create(eye, eye + Vector3.BACK * 6.0)
	query.exclude = [player.get_rid()]
	var visible := player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	var entered := player.move_and_collide(Vector3.BACK * 6.0) == null
	var returned := player.move_and_collide(Vector3.FORWARD * 6.0) == null
	var flank := player.move_and_collide(Vector3(1.5, 0, 0)) == null and player.test_move(player.transform, Vector3.BACK * 3.0)
	var ok := visible and entered and returned and flank
	print("TEST_RETURN_BAY visible=%s entered=%s returned=%s flank_solid=%s" % [visible, entered, returned, flank])
	player.queue_free()
	field.queue_free()
	for i in 10:
		await process_frame
	quit(0 if ok else 1)
