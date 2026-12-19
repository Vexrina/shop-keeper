extends SceneTree
const Rules = preload("res://scripts/battle/tactical_rules.gd")

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var snapshot := {"encounter_id":"trip/1/1","control":"player","members":[{"id":"borin","name":"Борин","class_id":"guard","hp":12,"equipment_items":[{"id":11,"type_id":"sword","power":3}]}]}
	var battle := Rules.start(snapshot)
	assert(not Rules.act(battle,"attack",4))
	assert(Rules.act(battle,"move",1))
	assert(not Rules.act(battle,"move",7))
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(battle))
	assert(Rules.valid_state(loaded,"trip/1/1",["borin"]))
	assert(not Rules.valid_state(loaded,"trip/1/2",["borin"]))
	assert(not Rules.valid_state(loaded,"trip/1/1",["mira"]))
	assert(Rules.act(loaded,"wait"))
	assert(Rules.act(battle,"wait"))
	assert(JSON.parse_string(JSON.stringify(loaded)) == JSON.parse_string(JSON.stringify(battle)))
	for turn in 60:
		if battle.outcome != "": break
		var attacked := false
		for cell in Rules.width(battle)*Rules.rows(battle).size():
			if Rules.act(battle,"attack",cell):
				attacked = true
				break
		if not attacked: Rules.act(battle,"wait")
	assert(Rules.result(battle).outcome == "victory")
	assert(snapshot.members[0].hp == 12)
	battle = Rules.start(snapshot)
	for turn in 60:
		if not Rules.act(battle,"wait"): break
	assert(Rules.result(battle).losses == ["borin"])
	battle = Rules.start(snapshot)
	assert(Rules.act(battle,"retreat"))
	assert(Rules.result(battle).outcome == "retreat")
	assert(not Rules.act(battle,"move",1))
	var person: Dictionary = snapshot.members[0].duplicate(true)
	person.alive = true
	person.equipment = {"weapon":11,"offhand":-1}
	person.equipment_items[0].owner_id = "borin"
	person.equipment_items[0].slot = "weapon"
	var trip := {"id":1,"step":1,"event":{"kind":"battle","enemy":9},"roster_ids":["borin"]}
	var persisted := Rules.start({"encounter_id":"trip/1/1","control":"player","members":[person]})
	persisted.trip_id = 1
	var gear: Array = person.equipment_items
	assert(Rules.valid(persisted,trip,{"borin":person},gear))
	var disk: Dictionary = JSON.parse_string(JSON.stringify({"battle":persisted,"trip":trip,"characters":{"borin":person},"items":gear}))
	assert(Rules.valid(disk.battle,disk.trip,disk.characters,disk.items))
	var forged := persisted.duplicate(true)
	forged.units[0].equipment_items[0].owner_id = "mira"
	assert(not Rules.valid(forged,trip,{"borin":person},gear))
	forged = persisted.duplicate(true)
	forged.units[0].id = "mira"
	assert(not Rules.valid(forged,trip,{"borin":person},gear))
	forged = persisted.duplicate(true)
	forged.units[0].hp = INF
	assert(not Rules.valid(forged,trip,{"borin":person},gear))
	var legacy := persisted.duplicate(true)
	legacy.erase("layout")
	legacy.units[-2].merge({"cell":4,"id":"foe_4"},true)
	legacy.units[-1].merge({"cell":24,"id":"foe_24"},true)
	assert(Rules.valid(legacy,trip,{"borin":person},gear))
	assert(Rules.width(legacy) == 5 and not Rules.walkable(legacy,7))
	var field := Rules.start(snapshot)
	var fighter: Dictionary = field.units[0]
	fighter.cell = 19
	field.ap = 1
	assert(not Rules.legal(field,"move",20))
	field.ap = 2
	assert(Rules.act(field,"move",20))
	assert(not Rules.walkable(field,21) and not Rules.walkable(field,4))
	var foe: Dictionary = field.units[-1]
	fighter.cell = 2
	foe.cell = 1
	var downhill := Rules.damage(field,fighter,foe)
	fighter.cell = 0
	assert(Rules.damage(field,fighter,foe) == downhill-1)
	foe.cell = 10
	assert(Rules.damage(field,fighter,foe) == downhill-2)
	fighter.cell = 41
	var before := int(fighter.hp)
	assert(Rules.act(field,"move",42) and fighter.hp == before-2)
	var board := preload("res://scripts/battle/tactical_board.gd").new()
	battle = Rules.start(snapshot)
	board.bind(battle)
	root.add_child(board)
	await process_frame
	var person_found := false
	var weapon_found := false
	for node in board.pieces.find_children("*","Node3D",true,false):
		if node.get_meta("character_id","") == "borin": person_found = true
		if node.get_meta("item_id",-1) == 11: weapon_found = true
	assert(person_found)
	assert(weapon_found)
	assert(board.chart.targets.has(1))
	board.chart.targets[1].pressed.emit()
	assert(board.execute.visible and board.execute.text.begins_with("Шаг"))
	board.execute.pressed.emit()
	assert(battle.ap == 1)
	board.play("retreat",-1)
	assert(board.warning != null and battle.outcome == "")
	board.confirm_departure()
	assert(battle.outcome == "retreat")
	board.queue_free()
	await process_frame
	print("TACTICAL SLICE: PASS")
	quit()
