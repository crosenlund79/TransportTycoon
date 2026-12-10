class_name Station
extends RefCounted
## A station groups rail platforms, bus stops and truck stops. Cargo waits
## here as packets that remember their origin for distance-based payment.

var id := 0
var name := ""
var x := 0                       # sign / reference tile
var y := 0
var tiles: Array = []            # tile indices
var town_id := -1
var waiting: Array = []          # per cargo: Array of packet Dictionaries
var last_pickup := PackedInt32Array()   # day of last pickup attempt per cargo
var acceptance := PackedFloat32Array()  # acceptance per cargo (>=1.0 accepted)
var catchment := PackedInt32Array()     # tile indices covered
var deliveries: Array = []       # recent: {day, cargo, amount, income}
var received_month := PackedInt32Array()
var picked_month := PackedInt32Array()
var last_received := PackedInt32Array()
var last_picked := PackedInt32Array()
var industries: Array = []       # industry ids in catchment
var houses: Array = []           # building ids in catchment

func _init() -> void:
	for c in C.CARGO_COUNT:
		waiting.append([])
	last_pickup.resize(C.CARGO_COUNT)
	last_pickup.fill(-99999)
	acceptance.resize(C.CARGO_COUNT)
	received_month.resize(C.CARGO_COUNT)
	picked_month.resize(C.CARGO_COUNT)
	last_received.resize(C.CARGO_COUNT)
	last_picked.resize(C.CARGO_COUNT)

func waiting_amount(c: int) -> int:
	var t := 0
	for p in waiting[c]:
		t += p.a
	return t

func total_waiting() -> int:
	var t := 0
	for c in C.CARGO_COUNT:
		t += waiting_amount(c)
	return t

func accepts(c: int) -> bool:
	return acceptance[c] >= 1.0

func has_kind(map: MapData, kind: int) -> bool:
	for t in tiles:
		if map.stile_kind(t) == kind:
			return true
	return false

## Add cargo, merging with a packet from the same origin when possible.
func add_packet(c: int, pk: Dictionary, cap: int) -> int:
	var room := cap - waiting_amount(c)
	if room <= 0:
		return 0
	var amt := mini(pk.a, room)
	for q in waiting[c]:
		if q.src == pk.src and q.ex == pk.get("ex", -1) and absf(q.days - pk.days) < 4.0:
			var tot: int = q.a + amt
			q.days = (q.days * q.a + pk.days * amt) / float(tot)
			q.fs = q.fs + pk.fs * float(amt) / float(maxi(1, pk.a))
			q.a = tot
			return amt
	var n := pk.duplicate()
	if amt < pk.a:
		n.fs = pk.fs * float(amt) / float(pk.a)
	n.a = amt
	waiting[c].append(n)
	return amt

func to_dict() -> Dictionary:
	return {"id": id, "name": name, "x": x, "y": y, "tiles": tiles, "town_id": town_id, "waiting": waiting,
		"last_pickup": last_pickup, "deliveries": deliveries, "received_month": received_month,
		"picked_month": picked_month, "last_received": last_received, "last_picked": last_picked}

func from_dict(d: Dictionary) -> void:
	for k in d:
		set(k, d[k])
