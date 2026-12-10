class_name Town
extends RefCounted
## A town owns houses and roads, generates passengers near served stations,
## accepts goods in its denser parts and grows when it is well served.

var id := 0
var name := ""
var cx := 0
var cy := 0
var houses: Array = []        # building ids
var population := 0
var pass_gen_month := 0
var pass_trans_month := 0
var goods_month := 0
var last_pass_gen := 0
var last_pass_trans := 0
var last_goods := 0
var growth := 0.0
var houses_built := 0         # houses added by growth since founding
var radius := 6
var history: Array = []       # monthly population
var recent_pass := 0          # since the last growth tick
var recent_goods := 0

func to_dict() -> Dictionary:
	var d := {}
	for k in ["id", "name", "cx", "cy", "houses", "population", "pass_gen_month", "pass_trans_month", "goods_month",
			"last_pass_gen", "last_pass_trans", "last_goods", "growth", "houses_built", "radius", "history", "recent_pass", "recent_goods"]:
		d[k] = get(k)
	return d

func from_dict(d: Dictionary) -> void:
	for k in d:
		set(k, d[k])
