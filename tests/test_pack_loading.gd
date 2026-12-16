extends SceneTree

# Exercise only a unique test directory, never the real preferences or notebook.
const Packs := preload("res://scripts/material_packs.gd")
var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	else:
		print("PASS ", label)


func _init() -> void:
	var base := "user://pack_test_%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	var folder := base.path_join("packs")
	var settings := base.path_join("test.cfg")
	var packs := Packs.new(folder, settings)
	_check(packs.selected == "clay" and packs.names.size() == 2, "built-ins")
	var path := base.path_join("return_chair.json")
	var sample := {"version": 1, "id": "proof", "name": "Proof", "colors": {"chair_fabric": "#898989"}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(sample))
	file.close()
	_check(packs.import_file(path).is_empty() and packs.select("proof") == OK, "valid palette")
	_check(not packs.import_file(path).is_empty(), "duplicate rejected")
	packs.set_tint("metal", Color.html("#123456"))
	packs.tag_size = 22
	packs.tag_distance = 8.5
	packs.show_tags = false
	packs.save()
	var reload_packs := Packs.new(folder, settings)
	_check(reload_packs.selected == "proof" and reload_packs.palette().metal == "#123456" and reload_packs.palette().chair_fabric == "#898989", "restore and tint")
	_check(reload_packs.tag_size == 22 and reload_packs.tag_distance == 8.5 and not reload_packs.show_tags, "tag settings")
	reload_packs.reset_tints()
	_check(reload_packs.palette().metal == Packs.PALETTE.metal, "reset inherits clay")
	for invalid in ["{", "[]", "x".repeat(16385), JSON.stringify({"version":2}), JSON.stringify({"version":1,"id":"../x","name":"X","colors":{"metal":"#010101"}}), JSON.stringify({"version":1,"id":"bad","name":"Bad","colors":{"unknown":"#909090"}})]:
		file = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(invalid)
		file.close()
		_check(not packs.import_file(path).is_empty() and packs.selected == "proof" and packs.names.size() == 3, "reject invalid without switching")
	var test_file := folder.path_join("palette_proof.json")
	DirAccess.remove_absolute(test_file)
	packs.rescan()
	_check(packs.selected == Packs.CLAY and not packs.issues.is_empty(), "missing pack fallback")
	for entry in [path, settings, folder, base]:
		DirAccess.remove_absolute(entry)
	quit(0 if failures == 0 else 1)
