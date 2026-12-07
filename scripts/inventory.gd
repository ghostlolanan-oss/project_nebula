extends Node

signal inventory_changed(resource_type: StringName, new_amount: int, delta: int)

const RESOURCE_DATA := {
	&"gray": {
		"name": "Gray Ore",
		"drop_weight": 0.72,
	},
	&"gold": {
		"name": "Gold Ore",
		"drop_weight": 0.28,
	},
}

var items: Dictionary = {
	&"gray": 0,
	&"gold": 0,
}


func add_resource(resource_type: StringName, amount: int = 1) -> void:
	if not items.has(resource_type):
		items[resource_type] = 0
	items[resource_type] += amount
	inventory_changed.emit(resource_type, items[resource_type], amount)


func get_amount(resource_type: StringName) -> int:
	return items.get(resource_type, 0)


func pick_random_resource(rng: RandomNumberGenerator) -> StringName:
	return &"gold" if rng.randf() < RESOURCE_DATA[&"gold"]["drop_weight"] else &"gray"
