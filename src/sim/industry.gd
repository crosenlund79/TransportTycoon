class_name Industry
extends RefCounted
## Primary industries produce cargo; secondary industries convert delivered
## inputs into outputs. Output waits in storage until a serving station takes it.

var id := 0
var type := 0
var name := ""
var x := 0
var y := 0
var w := 1
var h := 1
var town_id := -1
var rate := PackedFloat32Array()      # monthly production per cargo (primary)
var out_stock := PackedFloat32Array()
var in_stock := PackedFloat32Array()
var prod_month := PackedInt32Array()
var trans_month := PackedInt32Array()
var recv_month := PackedInt32Array()
var last_prod := PackedInt32Array()
var last_trans := PackedInt32Array()
var last_recv := PackedInt32Array()
var history: Array = []               # last 12 months: {p: produced total, t: transported total}
var status := "Starting up"
var working := false                  # produced or processed recently (smoke, sound)
var acc := 0.0

func _init() -> void:
	for arr in [rate, out_stock, in_stock]:
		arr.resize(C.CARGO_COUNT)
	for arr in [prod_month, trans_month, recv_month, last_prod, last_trans, last_recv]:
		arr.resize(C.CARGO_COUNT)

func def() -> Dictionary:
	return C.INDUSTRIES[type]

func produces() -> Array:
	return C.INDUSTRIES[type]["produces"]

func accepts_list() -> Array:
	return C.INDUSTRIES[type]["accepts"]

func is_primary() -> bool:
	return accepts_list().is_empty()

func contains(tx: int, ty: int) -> bool:
	return tx >= x and ty >= y and tx < x + w and ty < y + h

func center() -> Vector2:
	return Vector2(x + w * 0.5, y + h * 0.5)

func to_dict() -> Dictionary:
	var d := {}
	for k in ["id", "type", "name", "x", "y", "w", "h", "town_id", "rate", "out_stock", "in_stock", "prod_month",
			"trans_month", "recv_month", "last_prod", "last_trans", "last_recv", "history", "status", "working", "acc"]:
		d[k] = get(k)
	return d

func from_dict(d: Dictionary) -> void:
	for k in d:
		set(k, d[k])
