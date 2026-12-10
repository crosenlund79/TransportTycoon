class_name SaveGame
extends RefCounted
## Save slots: one manual slot and one autosave slot (written every 3 game
## months and on quit). The world is stored as plain Variant data with
## FileAccess.store_var (no objects), then rebuilt on load: rail occupancy,
## road lane registrations and station catchments are derived again.

const VERSION := 1
const MANUAL := "user://save_manual.tts"
const AUTO := "user://save_auto.tts"

static func slot_path(auto: bool) -> String:
	return AUTO if auto else MANUAL

static func exists(auto: bool) -> bool:
	return FileAccess.file_exists(slot_path(auto))

static func slot_info(auto: bool) -> Dictionary:
	var p := slot_path(auto)
	if not FileAccess.file_exists(p):
		return {}
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return {}
	var head = f.get_var()
	if head is Dictionary:
		head["mtime"] = FileAccess.get_modified_time(p)
		return head
	return {}

static func to_data(w: World) -> Dictionary:
	var vehicles: Array = []
	for v in w.vehicle_order:
		vehicles.append(v.to_dict())
	return {
		"version": VERSION, "seed": w.seed, "day": w.day, "day_frac": w.day_frac,
		"company": w.company.to_dict(), "map": w.map.to_dict(),
		"towns": w.towns.map(func(t): return t.to_dict()),
		"industries": w.industries.map(func(i): return i.to_dict()),
		"stations": w.stations.values().map(func(s): return s.to_dict()),
		"depots": w.depots, "buildings": w.buildings, "vehicles": vehicles,
		"next": [w.next_station, w.next_depot, w.next_building, w.next_vehicle],
		"storage_cap": w.storage_cap, "name_counters": w.name_counters,
		"rng": w.rng.state, "pass_acc": w.cargo._pass_acc,
	}

static func save(w: World, auto: bool) -> Error:
	var p := slot_path(auto)
	var tmp := p + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	var p3 := w.date_parts()
	f.store_var({"version": VERSION, "date": w.date_string(), "company": w.company.name, "money": w.company.money,
		"vehicles": w.vehicle_order.size(), "year": p3.x})
	f.store_var(to_data(w))
	f.close()
	DirAccess.rename_absolute(tmp, p)
	return OK

static func load_slot(auto: bool) -> World:
	var f := FileAccess.open(slot_path(auto), FileAccess.READ)
	if f == null:
		return null
	var head = f.get_var()
	if not (head is Dictionary) or int(head.get("version", 0)) != VERSION:
		return null
	var d = f.get_var()
	if not (d is Dictionary):
		return null
	return from_data(d)

static func from_data(d: Dictionary) -> World:
	var w := World.new()
	w.seed = d.seed
	w.day = d.day
	w.day_frac = d.day_frac
	w.map.from_dict(d.map)
	w.company.from_dict(d.company)
	for td in d.towns:
		var t := Town.new()
		t.from_dict(td)
		w.towns.append(t)
	for idd in d.industries:
		var ind := Industry.new()
		ind.from_dict(idd)
		w.industries.append(ind)
	for sd in d.stations:
		var st := Station.new()
		st.from_dict(sd)
		w.stations[st.id] = st
	w.depots = d.depots
	w.buildings = d.buildings
	w.next_station = d.next[0]
	w.next_depot = d.next[1]
	w.next_building = d.next[2]
	w.next_vehicle = d.next[3]
	w.storage_cap = d.storage_cap
	w.name_counters = d.name_counters
	w.rng.state = d.rng
	w.cargo._pass_acc = d.pass_acc
	w.cargo.recompute_all()
	for vd in d.vehicles:
		var v: Vehicle = Train.new(w) if vd.type == "train" else RoadVehicle.new(w)
		v.from_dict(vd)
		w.vehicles[v.id] = v
		w.vehicle_order.append(v)
	w.rail.rebuild_occupancy()
	return w
