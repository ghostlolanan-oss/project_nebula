extends Node

signal quest_started(quest_id: StringName)
signal quest_updated(quest_id: StringName)
signal quest_completed(quest_id: StringName)

var active_quests: Dictionary = {}    # quest_id -> QuestData
var completed_quests: Dictionary = {} # quest_id -> true


func _ready() -> void:
	if Inventory != null:
		Inventory.inventory_changed.connect(_on_inventory_changed)


func start_quest(quest: QuestData) -> void:
	if quest == null:
		return
	if completed_quests.has(quest.quest_id) or active_quests.has(quest.quest_id):
		return
	active_quests[quest.quest_id] = quest
	quest_started.emit(quest.quest_id)


func is_active(quest_id: StringName) -> bool:
	return active_quests.has(quest_id)


func is_completed(quest_id: StringName) -> bool:
	return completed_quests.has(quest_id)


func get_quest(quest_id: StringName) -> QuestData:
	return active_quests.get(quest_id, null) as QuestData


func can_complete(quest_id: StringName) -> bool:
	if not active_quests.has(quest_id):
		return false
	var q: QuestData = active_quests[quest_id]
	return Inventory.has_resources(q.required_resources)


func try_complete_quest(quest_id: StringName) -> bool:
	if not can_complete(quest_id):
		return false
	var q: QuestData = active_quests[quest_id]
	for res_type in q.required_resources:
		Inventory.remove_resource(res_type, int(q.required_resources[res_type]))
	active_quests.erase(quest_id)
	completed_quests[quest_id] = true
	quest_completed.emit(quest_id)
	return true


func _on_inventory_changed(_resource_type: StringName, _new_amount: int, _delta: int) -> void:
	for q_id in active_quests.keys():
		quest_updated.emit(q_id)
