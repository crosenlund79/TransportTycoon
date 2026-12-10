class_name Company
extends RefCounted
## Player company finances. Every expense and income goes through spend()/earn()
## so monthly and yearly reports stay consistent.

var name := "Meridian Transport Co."
var money := float(C.START_MONEY)
var loan := 0
var year_fin := PackedFloat32Array()     # current year by category (expenses negative)
var last_year_fin := PackedFloat32Array()
var month_income := 0.0
var month_expense := 0.0
var monthly: Array = []                  # last 24 months: {y, m, income, expense, money}
var yearly: Array = []                   # past years summaries

func _init() -> void:
	year_fin.resize(C.Fin.size())
	last_year_fin.resize(C.Fin.size())

func can_afford(cost: float) -> bool:
	return cost <= 0.0 or money >= cost

func spend(cat: int, amount: float) -> void:
	money -= amount
	year_fin[cat] -= amount
	month_expense += amount

func earn(cat: int, amount: float) -> void:
	money += amount
	year_fin[cat] += amount
	month_income += amount

func to_dict() -> Dictionary:
	return {"name": name, "money": money, "loan": loan, "year_fin": year_fin, "last_year_fin": last_year_fin,
		"month_income": month_income, "month_expense": month_expense, "monthly": monthly, "yearly": yearly}

func from_dict(d: Dictionary) -> void:
	for k in d:
		set(k, d[k])
