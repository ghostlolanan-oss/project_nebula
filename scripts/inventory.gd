extends Node

signal inventory_changed(resource_type: StringName, new_amount: int, delta: int)

const RESOURCE_DATA := {
	&"silica": {
		"name": "Silica",
		"symbol": "Si",
		"drop_weight": 0.20,
		"color": Color("#73c4f0"),
	},
	&"ferrum": {
		"name": "Ferrum",
		"symbol": "Fe",
		"drop_weight": 0.24,
		"color": Color("#96a2b4"),
	},
	&"oxa": {
		"name": "Oxa",
		"symbol": "O",
		"drop_weight": 0.15,
		"color": Color("#389de8"),
	},
	&"ndymium": {
		"name": "Ndymium",
		"symbol": "Nd",
		"drop_weight": 0.12,
		"color": Color("#5aa8e6"),
	},
	&"hydro": {
		"name": "Hydro",
		"symbol": "H",
		"drop_weight": 0.14,
		"color": Color("#1e3c77"),
	},
	&"nevun": {
		"name": "Nevun",
		"symbol": "Ne",
		"drop_weight": 0.07,
		"color": Color("#26cc72"),
	},
	&"aurum": {
		"name": "Aurum",
		"symbol": "Au",
		"drop_weight": 0.08,
		"color": Color("#fddc59"),
	},
}

var items: Dictionary = {
	&"silica": 0,
	&"ferrum": 0,
	&"oxa": 0,
	&"ndymium": 0,
	&"hydro": 0,
	&"nevun": 0,
	&"aurum": 0,
}


func add_resource(resource_type: StringName, amount: int = 1) -> void:
	if not items.has(resource_type):
		items[resource_type] = 0
	items[resource_type] += amount
	inventory_changed.emit(resource_type, items[resource_type], amount)


func get_amount(resource_type: StringName) -> int:
	return int(items.get(resource_type, 0))


func get_display_label(resource_type: StringName) -> String:
	var data: Dictionary = RESOURCE_DATA.get(resource_type, {})
	if data.is_empty():
		return str(resource_type).capitalize()
	return "%s (%s)" % [str(data["name"]), str(data["symbol"])]


func pick_random_resource(rng: RandomNumberGenerator) -> StringName:
	var total: float = 0.0
	for res_type in RESOURCE_DATA.keys():
		total += float(RESOURCE_DATA[res_type]["drop_weight"])
	var roll: float = rng.randf() * maxf(total, 0.0001)
	var acc: float = 0.0
	for res_type in RESOURCE_DATA.keys():
		acc += float(RESOURCE_DATA[res_type]["drop_weight"])
		if roll <= acc:
			return res_type
	return &"ferrum"


func pick_from_drop_table(rng: RandomNumberGenerator, table: Dictionary) -> StringName:
	var total: float = 0.0
	for res_type in table.keys():
		total += float(table[res_type])
	var roll: float = rng.randf() * maxf(total, 0.0001)
	var acc: float = 0.0
	for res_type in table.keys():
		acc += float(table[res_type])
		if roll <= acc:
			return res_type
	return &"ferrum"


func has_resources(requirements: Dictionary) -> bool:
	for res_type in requirements:
		if get_amount(res_type) < int(requirements[res_type]):
			return false
	return true


func remove_resource(resource_type: StringName, amount: int = 1) -> bool:
	if amount <= 0:
		return true
	if get_amount(resource_type) < amount:
		return false
	items[resource_type] -= amount
	inventory_changed.emit(resource_type, items[resource_type], -amount)
	return true
