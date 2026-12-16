extends RefCounted

## Canonical deterministic serialization and SHA-256 helpers for chunk plans.


static func canonical_value(val: Variant) -> String:
	match typeof(val):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if bool(val) else "false"
		TYPE_INT:
			return "i:%d" % int(val)
		TYPE_FLOAT:
			var f := float(val)
			if absf(f) < 0.0000005:
				f = 0.0
			return "f:%.5f" % f
		TYPE_STRING, TYPE_STRING_NAME:
			return "s:%s" % JSON.stringify(str(val))
		TYPE_VECTOR2:
			var v2 := val as Vector2
			return "v2(%.5f,%.5f)" % [v2.x, v2.y]
		TYPE_VECTOR3:
			var v3 := val as Vector3
			return "v3(%.5f,%.5f,%.5f)" % [v3.x, v3.y, v3.z]
		TYPE_RECT2:
			var r := val as Rect2
			return "rect(%.5f,%.5f,%.5f,%.5f)" % [r.position.x, r.position.y, r.size.x, r.size.y]
		TYPE_COLOR:
			var c := val as Color
			return "rgba(%.5f,%.5f,%.5f,%.5f)" % [c.r, c.g, c.b, c.a]
		TYPE_ARRAY:
			var arr := val as Array
			var parts: PackedStringArray = []
			for item in arr:
				parts.append(canonical_value(item))
			return "[" + ",".join(parts) + "]"
		TYPE_DICTIONARY:
			var d := val as Dictionary
			var keys: Array[String] = []
			for k in d.keys():
				keys.append(str(k))
			keys.sort()
			var parts: PackedStringArray = []
			for k_str in keys:
				var raw_val: Variant = d[k_str] if d.has(k_str) else d[StringName(k_str)]
				parts.append("%s=%s" % [k_str, canonical_value(raw_val)])
			return "{" + ";".join(parts) + "}"
		_:
			return "u:%s" % str(val)


static func hash_plans(plans: Array[Dictionary]) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for plan in plans:
		var line := canonical_value(plan) + "\n"
		ctx.update(line.to_utf8_buffer())
	return ctx.finish().hex_encode()
