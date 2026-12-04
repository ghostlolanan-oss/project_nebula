extends CanvasLayer

@onready var ship = get_parent().get_node("PlayerShip")
@onready var speed_label = $Control/SpeedLabel

func _process(_delta: float) -> void:
	var speed = ship.velocity.length()
	speed_label.text = "SPEED: " + str(round(speed))
