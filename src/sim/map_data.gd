class_name MapData
extends RefCounted
## Tile-level world storage. Each tile keeps its own four corner heights
## (NW, NE, SE, SW) so a tile can be levelled ("foundation") without
## disturbing its neighbours; the renderer draws skirts where edges differ.

const NO_LEVEL := -999

var w: int
var h: int
var th: PackedInt32Array        # w*h*4 corner heights (levels)
var ground: PackedByteArray     # C.Ground
var trees: PackedByteArray      # 0..4 scenery tree density
var rail: PackedByteArray       # bitmask of 6 track pieces
var road: PackedByteArray       # bitmask N=1 E=2 S=4 W=8
var road_owner: PackedByteArray # 0 none, 1 player, 2 town
var occ: PackedInt32Array       # (Occ kind << 24) | id
var stile: PackedByteArray      # station tile kind | (axis << 4); axis 0 = N-S, 1 = E-W
var signals: Dictionary = {}    # edge key -> mask (bit0 positive crossing, bit1 negative)
var bridges: Dictionary = {}    # id -> Dictionary
var bridge_over: Dictionary = {} # tile index -> bridge id (span tiles)
var next_bridge_id := 1

func _init(width: int = C.MAP_W, height: int = C.MAP_H) -> void:
	w = width
	h = height
	th.resize(w * h * 4)
	ground.resize(w * h)
	trees.resize(w * h)
	rail.resize(w * h)
	road.resize(w * h)
	road_owner.resize(w * h)
	occ.resize(w * h)
	stile.resize(w * h)

func idx(x: int, y: int) -> int:
	return y * w + x

func inb(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < w and y < h

func corner(x: int, y: int, c: int) -> int:
	return th[(y * w + x) * 4 + c]

func set_corners(x: int, y: int, a: int, b: int, c: int, d: int) -> void:
	var i := (y * w + x) * 4
	th[i] = a; th[i + 1] = b; th[i + 2] = c; th[i + 3] = d

func level_tile(x: int, y: int, lvl: int) -> void:
	set_corners(x, y, lvl, lvl, lvl, lvl)

const EDGE_CORNERS := [[0, 1], [1, 2], [2, 3], [3, 0]]

func edge_level(x: int, y: int, e: int) -> int:
	var i := (y * w + x) * 4
	var a: int = th[i + EDGE_CORNERS[e][0]]
	var b: int = th[i + EDGE_CORNERS[e][1]]
	return a if a == b else NO_LEVEL

func is_flat(x: int, y: int) -> bool:
	var i := (y * w + x) * 4
	return th[i] == th[i + 1] and th[i] == th[i + 2] and th[i] == th[i + 3]

func tile_min(x: int, y: int) -> int:
	var i := (y * w + x) * 4
	return mini(mini(th[i], th[i + 1]), mini(th[i + 2], th[i + 3]))

func tile_max(x: int, y: int) -> int:
	var i := (y * w + x) * 4
	return maxi(maxi(th[i], th[i + 1]), maxi(th[i + 2], th[i + 3]))

## Height (world units) on the tile surface at local coords (0..1).
func surface_y(x: int, y: int, lx: float, lz: float) -> float:
	var i := (y * w + x) * 4
	var a := float(th[i]); var b := float(th[i + 1]); var c := float(th[i + 2]); var d := float(th[i + 3])
	var top := lerpf(a, b, lx)
	var bot := lerpf(d, c, lx)
	return lerpf(top, bot, lz) * C.H_STEP

func height_at(wx: float, wz: float) -> float:
	var x := clampi(int(floor(wx)), 0, w - 1)
	var y := clampi(int(floor(wz)), 0, h - 1)
	return surface_y(x, y, clampf(wx - x, 0.0, 1.0), clampf(wz - y, 0.0, 1.0))

func is_water(x: int, y: int) -> bool:
	return ground[y * w + x] == C.Ground.WATER

func occ_kind(i: int) -> int:
	return occ[i] >> 24

func occ_id(i: int) -> int:
	return occ[i] & 0xFFFFFF

func set_occ(i: int, kind: int, id: int) -> void:
	occ[i] = (kind << 24) | id

func stile_kind(i: int) -> int:
	return stile[i] & 15

func stile_axis(i: int) -> int:
	return stile[i] >> 4

## Edge keys identify the boundary between two tiles. Tile (x,y) north edge and
## west edge are stored on the (w+1)x(h+1) lattice.
func edge_key(x: int, y: int, e: int) -> int:
	match e:
		C.N: return (y * (w + 1) + x) * 2
		C.S: return ((y + 1) * (w + 1) + x) * 2
		C.W: return (y * (w + 1) + x) * 2 + 1
		_: return (y * (w + 1) + x + 1) * 2 + 1

## True if leaving the tile through edge e is a "positive" crossing (+x or +z).
static func edge_positive(e: int) -> bool:
	return e == C.S or e == C.E

func signal_mask_at(x: int, y: int, e: int) -> int:
	return signals.get(edge_key(x, y, e), 0)

## Does a signal on this edge apply to a train leaving the tile through e?
func signal_faces(x: int, y: int, e: int) -> bool:
	var m: int = signals.get(edge_key(x, y, e), 0)
	if m == 0:
		return false
	return (m & 1) != 0 if edge_positive(e) else (m & 2) != 0

## Is crossing edge e (leaving tile) forbidden by a one-way signal facing the other way?
func signal_blocks(x: int, y: int, e: int) -> bool:
	var m: int = signals.get(edge_key(x, y, e), 0)
	if m == 0 or m == 3:
		return false
	return (m & 1) == 0 if edge_positive(e) else (m & 2) == 0

func has_structure(i: int) -> bool:
	return occ[i] != 0

func to_dict() -> Dictionary:
	return {"w": w, "h": h, "th": th, "ground": ground, "trees": trees, "rail": rail, "road": road,
		"road_owner": road_owner, "occ": occ, "stile": stile, "signals": signals, "bridges": bridges,
		"bridge_over": bridge_over, "next_bridge_id": next_bridge_id}

func from_dict(d: Dictionary) -> void:
	w = d.w; h = d.h
	th = d.th; ground = d.ground; trees = d.trees; rail = d.rail; road = d.road
	road_owner = d.road_owner; occ = d.occ; stile = d.stile
	signals = d.signals; bridges = d.bridges; bridge_over = d.bridge_over; next_bridge_id = d.next_bridge_id
