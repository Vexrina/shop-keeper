extends "res://scripts/campaign/campaign_state.gd"

func _init() -> void:
	for id in Workshop.FITTINGS:
		workstations[id] = true
		learned_recipes.append(Workshop.FITTINGS[id].recipe)
	super()
