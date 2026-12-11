class_name QuestData
extends Resource

@export var quest_id: StringName = &"restore_homeworld_defenses"
@export var title: String = "ORBITAL DEFENSE REPAIR"
@export_multiline var description: String = "Deliver ore to repair the orbital guns and shield generator."
@export var required_resources: Dictionary = {
	&"gray": 5,
	&"gold": 5,
}
@export var completed_text: String = "DEFENSES ONLINE — THANK YOU, PILOT"
