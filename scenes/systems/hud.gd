extends CanvasLayer

@onready var ship = get_parent().get_node("PlayerShip")
@onready var speed_label = $Control/SpeedLabel

@onready var gray_label: Label = $GrayLabel
@onready var gold_label: Label = $GoldLabel

func _process(_delta: float) -> void:
	var speed = ship.velocity.length()
	speed_label.text = "SPEED: " + str(round(speed))

func _ready() -> void:
	Inventory.inventory_changed.connect(_on_inventory_changed)
	_refresh_inventory_ui()

func _on_inventory_changed(_resource_type: StringName, _new_amount: int, _delta: int) -> void:
	_refresh_inventory_ui()

func _refresh_inventory_ui() -> void:
	gray_label.text = "Gray Ore: %d" % Inventory.get_amount(&"gray")
	gold_label.text = "Gold Ore: %d" % Inventory.get_amount(&"gold")
