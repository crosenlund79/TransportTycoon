class_name MinHeap
extends RefCounted
## Binary min-heap of (priority, value) pairs stored in parallel arrays.

var pri := PackedFloat32Array()
var val := PackedInt64Array()

func size() -> int:
	return pri.size()

func is_empty() -> bool:
	return pri.is_empty()

func push(p: float, v: int) -> void:
	pri.append(p)
	val.append(v)
	var i := pri.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if pri[parent] <= pri[i]:
			break
		_swap(i, parent)
		i = parent

func top_priority() -> float:
	return pri[0]

func pop() -> int:
	var out := val[0]
	var last := pri.size() - 1
	pri[0] = pri[last]
	val[0] = val[last]
	pri.resize(last)
	val.resize(last)
	var i := 0
	var n := last
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < n and pri[l] < pri[m]:
			m = l
		if r < n and pri[r] < pri[m]:
			m = r
		if m == i:
			break
		_swap(i, m)
		i = m
	return out

func _swap(a: int, b: int) -> void:
	var tp := pri[a]; pri[a] = pri[b]; pri[b] = tp
	var tv := val[a]; val[a] = val[b]; val[b] = tv
