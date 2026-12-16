extends SceneTree

const TestUtils = preload("res://tests/test_utils.gd")

## Populated from the untouched v1 generator baseline before Stage 1 edits.
const EXPECTED_V1_HASH_20X20 := "6e81a65d006af25b021610dfa7b98fc960511d17a26f6193c0891846d1aed830"


func _init() -> void:
	var rng_script: Script = FieldRNG
	var cmap := rng_script.get_script_constant_map()
	var has_v2 := cmap.has("USE_V2")
	var plans: Array[Dictionary] = []
	for cz in range(0, 20):
		for cx in range(-10, 10):
			if has_v2:
				plans.append(rng_script.call("make_chunk_plan_v1", FieldRNG.DEFAULT_SEED, cx, cz))
			else:
				plans.append(FieldRNG.make_chunk_plan(FieldRNG.DEFAULT_SEED, cx, cz))

	var actual := TestUtils.hash_plans(plans)
	print("TEST_REGRESSION v1_hash_20x20=", actual)

	if has_v2:
		var use_v2 := bool(cmap["USE_V2"])
		if use_v2:
			print("NOTE: USE_V2 is true; verifying make_chunk_plan_v1 vs baseline")
		else:
			var via_main: Array[Dictionary] = []
			for cz in range(0, 20):
				for cx in range(-10, 10):
					via_main.append(FieldRNG.make_chunk_plan(FieldRNG.DEFAULT_SEED, cx, cz))
			var main_hash := TestUtils.hash_plans(via_main)
			print("TEST_REGRESSION USE_V2=false hash=", main_hash)
			if main_hash != actual:
				printerr("FAIL: make_chunk_plan with USE_V2=false diverges from make_chunk_plan_v1!")
				quit(1)
				return

	if not EXPECTED_V1_HASH_20X20.is_empty() and actual != EXPECTED_V1_HASH_20X20:
		printerr("FAIL: v1 hash changed! expected=%s got=%s" % [EXPECTED_V1_HASH_20X20, actual])
		quit(1)
		return

	print("TEST_REGRESSION PASS")
	quit(0)
