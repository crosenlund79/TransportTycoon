class_name C
## Shared constants and data tables. Pure data, no state.

const MAP_W := 128
const MAP_H := 128
const TILE := 1.0
const H_STEP := 0.4            # world units per height level
const CHUNK := 16              # render chunk size in tiles

# --- Time -------------------------------------------------------------------
const SECONDS_PER_DAY := 2.0   # real seconds per game day at 1x speed
const MAX_STEP_DAYS := 1.0 / 24.0
const START_YEAR := 1950
const DAYS_IN_MONTH: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const MONTH_NAMES: Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const SPEEDS: Array[int] = [0, 1, 2, 4, 8]
const KMH_PER_TILE_DAY := 20.0  # display conversion for speeds

# --- Directions ---------------------------------------------------------------
# Edges / cardinal directions: N (-z), E (+x), S (+z), W (-x)
enum { N = 0, E = 1, S = 2, W = 3 }
const DX: Array[int] = [0, 1, 0, -1]
const DY: Array[int] = [-1, 0, 1, 0]
const DIR_NAMES: Array[String] = ["N", "E", "S", "W"]

# --- Ground cover ------------------------------------------------------------
enum Ground { GRASS, WATER, SAND, ROCK, FIELD, FOREST, PAVED, MEADOW }

# --- Occupancy kinds (stored in MapData.occ high bits) ------------------------
enum Occ { NONE, HOUSE, INDUSTRY, STATION, DEPOT }

# --- Station tile kinds ------------------------------------------------------
enum STile { NONE, RAIL, BUS, TRUCK }

# --- Cargo -------------------------------------------------------------------
enum Cargo { PASSENGERS, COAL, IRON_ORE, TIMBER, STEEL, GOODS }
const CARGO_COUNT := 6
const CARGO := [
	{"name": "Passengers", "unit": "passengers", "short": "pax", "color": Color(0.95, 0.85, 0.35), "rate": 1.55, "d1": 8, "d2": 32},
	{"name": "Coal", "unit": "tonnes", "short": "t", "color": Color(0.25, 0.25, 0.27), "rate": 1.9, "d1": 30, "d2": 120},
	{"name": "Iron Ore", "unit": "tonnes", "short": "t", "color": Color(0.70, 0.36, 0.25), "rate": 1.95, "d1": 28, "d2": 110},
	{"name": "Timber", "unit": "tonnes", "short": "t", "color": Color(0.62, 0.45, 0.25), "rate": 2.05, "d1": 24, "d2": 100},
	{"name": "Steel", "unit": "tonnes", "short": "t", "color": Color(0.55, 0.62, 0.72), "rate": 2.5, "d1": 20, "d2": 80},
	{"name": "Goods", "unit": "crates", "short": "crates", "color": Color(0.85, 0.42, 0.55), "rate": 3.1, "d1": 12, "d2": 48},
]

static func cargo_name(c: int) -> String:
	return CARGO[c]["name"]

static func cargo_amount(c: int, amount: int) -> String:
	return "%s %s" % [fmt_int(amount), CARGO[c]["unit"]]

# --- Vehicles ----------------------------------------------------------------
enum VKind { LOCO, WAGON, BUS, TRUCK }
# speed in tiles/day, cost in currency, running cost per year, length in tiles.
const VEHICLES := {
	"loco_steam": {"kind": VKind.LOCO, "name": "Kestrel 2-6-0 Steam", "price": 62000, "running": 9000,
		"speed": 3.3, "power": 620.0, "mass": 70.0, "length": 0.78, "desc": "Cheap and robust steam locomotive. Modest speed."},
	"loco_diesel": {"kind": VKind.LOCO, "name": "Vanguard DL-1 Diesel", "price": 118000, "running": 14500,
		"speed": 5.2, "power": 1250.0, "mass": 80.0, "length": 0.86, "desc": "Fast, powerful diesel-electric. Expensive to run."},
	"wagon_pass": {"kind": VKind.WAGON, "name": "Passenger Carriage", "cargo": Cargo.PASSENGERS, "capacity": 40, "price": 9500,
		"running": 700, "speed": 6.0, "mass": 18.0, "length": 0.64, "unit_mass": 0.08},
	"wagon_coal": {"kind": VKind.WAGON, "name": "Coal Hopper", "cargo": Cargo.COAL, "capacity": 30, "price": 7800,
		"running": 600, "speed": 6.0, "mass": 14.0, "length": 0.56, "unit_mass": 1.0},
	"wagon_ore": {"kind": VKind.WAGON, "name": "Iron Ore Hopper", "cargo": Cargo.IRON_ORE, "capacity": 30, "price": 8000,
		"running": 600, "speed": 6.0, "mass": 14.0, "length": 0.56, "unit_mass": 1.0},
	"wagon_timber": {"kind": VKind.WAGON, "name": "Timber Flat", "cargo": Cargo.TIMBER, "capacity": 26, "price": 7600,
		"running": 600, "speed": 6.0, "mass": 13.0, "length": 0.62, "unit_mass": 1.0},
	"wagon_steel": {"kind": VKind.WAGON, "name": "Steel Flat", "cargo": Cargo.STEEL, "capacity": 26, "price": 8400,
		"running": 650, "speed": 6.0, "mass": 15.0, "length": 0.62, "unit_mass": 1.0},
	"wagon_goods": {"kind": VKind.WAGON, "name": "Goods Van", "cargo": Cargo.GOODS, "capacity": 32, "price": 9000,
		"running": 650, "speed": 6.0, "mass": 15.0, "length": 0.62, "unit_mass": 0.5},
	"bus": {"kind": VKind.BUS, "name": "Metro Coach Bus", "cargo": Cargo.PASSENGERS, "capacity": 31, "price": 16500,
		"running": 2300, "speed": 2.9, "length": 0.50, "desc": "Town and intercity passenger service."},
	"truck_light": {"kind": VKind.TRUCK, "name": "Carter 3-Ton Truck", "cargo": Cargo.GOODS, "capacity": 16, "price": 12500,
		"running": 1700, "speed": 3.1, "length": 0.42, "desc": "Nimble light truck for short freight runs.",
		"cargos": [Cargo.GOODS, Cargo.TIMBER, Cargo.STEEL, Cargo.COAL, Cargo.IRON_ORE]},
	"truck_heavy": {"kind": VKind.TRUCK, "name": "Titan 8-Ton Truck", "cargo": Cargo.COAL, "capacity": 30, "price": 24500,
		"running": 2900, "speed": 2.5, "length": 0.56, "desc": "Slower heavy hauler for bulk cargo.",
		"cargos": [Cargo.COAL, Cargo.IRON_ORE, Cargo.TIMBER, Cargo.STEEL, Cargo.GOODS]},
}
const LOCOS: Array[String] = ["loco_steam", "loco_diesel"]
const WAGONS: Array[String] = ["wagon_pass", "wagon_coal", "wagon_ore", "wagon_timber", "wagon_steel", "wagon_goods"]
const ROAD_VEHICLES: Array[String] = ["bus", "truck_light", "truck_heavy"]

# --- Industries --------------------------------------------------------------
enum Ind { COAL_MINE, IRON_MINE, FOREST, SAWMILL, STEEL_MILL, FACTORY, POWER }
const INDUSTRIES := [
	{"name": "Coal Mine", "w": 4, "h": 3, "produces": [Cargo.COAL], "rate": [115, 150], "accepts": [], "color": Color(0.2, 0.2, 0.22)},
	{"name": "Iron Ore Mine", "w": 4, "h": 3, "produces": [Cargo.IRON_ORE], "rate": [100, 135], "accepts": [], "color": Color(0.7, 0.35, 0.25)},
	{"name": "Forest", "w": 4, "h": 4, "produces": [Cargo.TIMBER], "rate": [95, 125], "accepts": [], "color": Color(0.2, 0.45, 0.2)},
	{"name": "Sawmill", "w": 4, "h": 3, "produces": [Cargo.GOODS], "rate": [0, 0], "accepts": [Cargo.TIMBER], "color": Color(0.6, 0.45, 0.25)},
	{"name": "Steel Mill", "w": 5, "h": 4, "produces": [Cargo.STEEL], "rate": [0, 0], "accepts": [Cargo.COAL, Cargo.IRON_ORE], "color": Color(0.5, 0.55, 0.65)},
	{"name": "Goods Factory", "w": 4, "h": 4, "produces": [Cargo.GOODS], "rate": [0, 0], "accepts": [Cargo.STEEL], "color": Color(0.8, 0.45, 0.55)},
	{"name": "Power Station", "w": 4, "h": 4, "produces": [], "rate": [0, 0], "accepts": [Cargo.COAL], "color": Color(0.85, 0.8, 0.4)},
]
const PROCESS_CAPACITY := 420     # max units a secondary industry processes per month

# --- Economy -----------------------------------------------------------------
const START_MONEY := 500000
const LOAN_STEP := 50000
const MAX_LOAN := 400000
const LOAN_INTEREST := 0.045       # per year
const COST := {
	"road": 900, "rail": 1400, "rail_diag": 1000, "slope_extra": 400, "level": 1500, "trees": 180,
	"bridge_road": 6500, "bridge_rail": 8500,
	"station_rail": 5200, "stop_bus": 4200, "stop_truck": 4600,
	"depot_road": 7200, "depot_rail": 9600, "signal": 1300, "house": 7500,
}
const DEMOLISH_FRACTION := 0.25
const MAINTENANCE := {  # per month
	"rail": 28, "road": 9, "station": 85, "depot": 60, "signal": 14, "bridge": 55,
}
const STORAGE_PRESETS: Array[int] = [600, 1200, 2400]    # station waiting cargo cap per cargo type
const STATION_CATCHMENT := {STile.RAIL: 4, STile.BUS: 3, STile.TRUCK: 3}
const SERVICE_MEMORY_DAYS := 60    # station keeps receiving cargo this long after last pickup attempt

# Finance categories
enum Fin { CONSTRUCTION, NEW_VEHICLES, RUNNING, MAINTENANCE, INCOME_TRAIN, INCOME_ROAD, INTEREST, OTHER }
const FIN_NAMES: Array[String] = ["Construction", "New vehicles", "Vehicle running costs", "Property maintenance",
	"Train income", "Road vehicle income", "Loan interest", "Other"]

# --- Helpers -----------------------------------------------------------------
static func fmt_int(v: int) -> String:
	var neg := v < 0
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if neg else "") + out

static func money(v: float) -> String:
	var i := int(round(v))
	return ("-$" if i < 0 else "$") + fmt_int(absi(i))

static func kmh(tiles_per_day: float) -> String:
	return "%d km/h" % int(round(tiles_per_day * KMH_PER_TILE_DAY))

static func opposite(d: int) -> int:
	return (d + 2) & 3
