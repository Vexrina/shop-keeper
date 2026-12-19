extends SceneTree

const Rules = preload("res://scripts/battle/tactical_rules.gd")
const Field = preload("res://scripts/battle/crossing_battle.gd")
const Crossing = preload("res://scripts/crossing/crossing_state.gd")
const People = preload("res://scripts/npc/character_catalog.gd")

var checks := 0
var failures := 0

func _init() -> void:
	test_recon()
	test_light_shield()
	test_cover()
	test_paths()
	test_outcomes()
	test_losses()
	test_invalid_saves()
	test_pier()
	test_landing()
	print("CROSSING BATTLE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func snapshot(entry := "pier", shield := "reinforced", roster := ["borin","mira","elian"]) -> Dictionary:
	var people := People.create()
	var intel: Dictionary = Crossing.initial().intel
	intel.landing = entry == "landing"
	var members := []
	for id in roster:
		var person: Dictionary = people[id]
		person.hp = 12
		person.equipment_items = []
		if id == "borin" and shield != "":
			person.equipment.offhand = 11
			person.equipment_items.append({"id":11,"owner_id":id,"slot":"offhand","type_id":"shield","processing":shield})
		members.append(person)
	return {"encounter_id":"trip/7/1","purpose":"crossing_rescue","control":"player","members":members,
		"enemy":9,"entry":entry,"intel":intel}

func start(data: Dictionary) -> Dictionary:
	var b := Rules.start(data)
	b.trip_id = 7
	return b

func disk(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))

func fixture(data: Dictionary) -> Dictionary:
	var trip := {"purpose":data.purpose,"id":7,"step":1,"event":{"kind":"battle","encounter_id":data.encounter_id},
		"roster_ids":[],"entry":data.entry,"intel":data.intel}
	var characters := {}
	var items := []
	for member in data.members:
		trip.roster_ids.append(member.id)
		characters[member.id] = member.duplicate(true)
		characters[member.id].erase("equipment_items")
		items.append_array(member.equipment_items)
	return {"trip":trip, "characters":characters, "items":items}

func valid(b: Dictionary, data: Dictionary) -> bool:
	return Rules.valid(b,data.trip,data.characters,data.items)

func command(b: Dictionary, action: String, cell := -1) -> void:
	var unit: Dictionary = b.units[b.active]
	var context := "%d %s at %d, %d AP, %s %d" % [b.round,unit.id,unit.cell,b.ap,action,cell]
	var option := Rules.preview(b,action,cell)
	check(not option.is_empty() and option in Rules.actions(b), "Missing command " + context)
	check(Rules.act(b,action,cell), "Rejected " + context)

func finish_round(b: Dictionary) -> void:
	var before := b.duplicate(true)
	var forecast := Rules.forecast(b)
	check(before == b, "Forecast must be pure")
	for i in b.units.size():
		if b.outcome != "" or b.round != before.round: break
		command(b,"wait")
	for id in Crossing.TRAVELLERS:
		var plan: Dictionary = forecast.travellers[id]
		var person: Dictionary = b.travellers[id]
		check(int(person.cell) == int(plan.next) and int(person.hp) == int(plan.hp), "Predicted movement and hp for " + id)
		if plan.next != plan.cell:
			check(Rules.distance(b, plan.cell, plan.next) == 1 and plan.path.back() == Field.FERRY, "One step towards the ferry")

func test_recon() -> void:
	var data := snapshot()
	var pier := start(data)
	var info := Field.preview(data.intel)
	check(info.patrol_positions.is_empty() and info.entries == ["pier"] and info.ferry == Field.FERRY, "Unscouted approach")
	data.entry = "landing"
	check(Rules.start(data).is_empty(), "Reject unexplored landing")
	data.intel.landing = true
	data.intel.patrol = true
	var landing := start(data)
	info = Field.preview(data.intel)
	check(info.entries == ["pier","landing"] and info.patrol_positions == [landing.units[-2].cell, landing.units[-1].cell], "Patrol positions match")
	for i in data.members.size():
		check(Rules.terrain(pier,pier.units[i].cell) == "p" and Rules.terrain(landing,landing.units[i].cell) == "l", "Entry changes formation")
	check(not pier.intel.landing and not pier.intel.patrol, "Intel snapshot stays fixed")
	var orders: Array = Rules.forecast(pier).enemies
	check(orders[0].goal == 32 and orders[1].goal == 30 and orders[0].cell != orders[1].cell, "Different patrol intentions")
	check(not Rules.legal(pier,"depart",Field.ROPE), "Cannot depart from starting pier")
	check(not Rules.legal(pier,"take_tools",Field.TOOLS), "Cannot recover distant tools")

func test_light_shield() -> void:
	for processing in ["standard","reinforced","light"]:
		var data := snapshot("pier",processing)
		var b := start(data)
		check(b.units[0].armor == 1, "Shield armor " + processing)
		check(Rules.legal(b,"move",21) == (processing == "light"), "Extra tile " + processing)
		check(Rules.legal(b,"cover",18) == (processing == "reinforced"), "Cover " + processing)
	var data := snapshot("pier","light")
	var b := start(data)
	var move := Rules.preview(b,"move",21)
	check(move.cost == 1 and move.path == [20,21], "Light shield move costs one AP")
	command(b,"move",21)
	check(b.ap == 1 and b.units[0].cell == 21 and not Rules.legal(b,"move",19), "No second bonus")
	finish_round(b)
	check(valid(disk(b),disk(fixture(data))) and not Rules.legal(disk(b),"move",19), "No refresh on round or reload")
	b = start(data)
	command(b,"move",20)
	check(not Rules.legal(b,"move",10), "A short first move consumes the bonus")
	b = start(data)
	b.units[1].cell = 20
	check(not Rules.act(b,"move",21) and not b.units[0].has("moved"), "No jump over ally")
	b.units[0].cell = 28
	b.travellers.son.cell = 31
	check(not Rules.legal(b,"move",30), "No jump over passenger")
	b.units[0].cell = 24
	b.units[1].cell = 33
	check(not Rules.legal(b,"move",34) and not Rules.legal(b,"move",25), "No crossing water")
	b = start(data)
	b.units[0].cell = 21
	b.ap = 1
	check(not Rules.legal(b,"move",23), "Mud keeps its surcharge during the extra step")
	b.ap = 2
	check(Rules.preview(b,"move",23).cost == 2, "Two AP to cross mud")
	b = start(data)
	b.units[0].cell = 46
	check(Rules.preview(b,"move",48).damage == 2, "Fire on intermediate cell in forecast")
	command(b,"move",48)
	check(b.units[0].hp == 10 and b.units[0].cell == 48, "Light shield does not skip hazards")

func test_cover() -> void:
	var b := start(snapshot())
	b.ap = 0
	check(not Rules.act(b,"cover",18), "Cover needs AP")
	b.ap = 2
	b.units[0].class_id = "scout"
	check(not Rules.legal(b,"cover",18), "Reinforced shield requires a guard")
	b.units[0].class_id = "guard"
	check(not Rules.legal(b,"cover",19) and not Rules.legal(b,"cover",9), "Cover only a neighbour")
	command(b,"cover",18)
	check(b.ap == 1, "Cover costs one AP")
	var guard: Dictionary = b.units[0]
	var ally: Dictionary = b.units[1]
	var foe: Dictionary = b.units[-1]
	foe.cell = 27
	var first := Rules.hit_preview(b,foe,ally)
	check(first.receiver_id == guard.id and first.target_id == ally.id and first.damage == 1, "Guard armor in preview")
	check(Rules.strike(b,foe,ally) == first and guard.hp == 11 and ally.hp == 12, "Guard intercepts first hit")
	var second := Rules.hit_preview(b,foe,ally)
	check(second.guard_id == "" and second.receiver_id == ally.id and second.damage == 2, "Consumed cover")
	check(Rules.strike(b,foe,ally) == second and guard.hp == 11 and ally.hp == 10, "Second blow reaches ally")
	b = start(snapshot())
	command(b,"cover",18)
	command(b,"move",20)
	check(not b.units[0].has("covering"), "Guard leaving removes cover")
	b = start(snapshot())
	command(b,"cover",18)
	command(b,"wait")
	command(b,"move",27)
	command(b,"move",18)
	check(not b.units[0].has("covering"), "Ward returning does not restore cover")
	b = start(snapshot())
	command(b,"cover",18)
	finish_round(b)
	check(not b.units[0].has("covering") and b.units[0].hp == 12, "Cover expires before guard acts")
	b = start(snapshot("pier","reinforced",["mira","borin","elian"]))
	command(b,"wait")
	command(b,"cover",19)
	finish_round(b)
	check(b.units[1].get("covering") == "mira", "Cover still active when another fighter starts the round")
	command(b,"wait")
	check(not b.units[1].has("covering"), "Expiry belongs to the guard's turn")
	b = start(snapshot())
	b.units[0].cell = 37
	b.units[1].cell = 46
	command(b,"cover",46)
	command(b,"wait")
	var fire := Rules.preview(b,"move",47)
	check(fire.receiver_id == "mira" and fire.damage == 2 and fire.breaks_cover == ["borin"], "Fire and broken cover forecast")
	command(b,"move",47)
	check(b.units[1].hp == 10 and b.units[0].hp == 12 and b.shield_events.is_empty(), "Fire bypasses cover")

func test_paths() -> void:
	for blocker in [0,-1]:
		var b := start(snapshot())
		b.travellers.son.cell = 32
		b.units[blocker].cell = 33
		b.units[-2].hp = 0
		if blocker == -1: b.units[0].cell = 24
		check(not Rules.legal(b,"move",Field.FERRY), "Fighters cannot board as passengers")
		finish_round(b)
		check(b.travellers.son.cell == 32, "Blocked by fighter or patrol")
		if blocker == 0: command(b,"move",24)
		else: command(b,"attack",33)
		finish_round(b)
		check(b.travellers.son.cell == 33, "Step resumes once clear")
		finish_round(b)
		check(b.travellers.son.cell == Field.GANGWAY, "Step onto the gangway")
		finish_round(b)
		check("son" in Field.aboard(b), "Boarding takes one step")
	var b := start(snapshot())
	b.units[0].cell = 31
	check(Rules.forecast(b).travellers.son.next != 31, "Find a detour")
	check(not Rules.legal(b,"attack",30) and not Rules.legal(b,"move",30), "No control or attack on travellers")

func test_outcomes() -> void:
	for mask in 8:
		for with_tools in [false,true]:
			var b := start(snapshot())
			b.units[0].cell = Field.ROPE
			var expected := []
			for i in 3:
				if mask & (4 >> i):
					var id: String = Crossing.TRAVELLERS[i]
					expected.append(id)
					b.travellers[id].cell = Field.FERRY
			if with_tools: b.tools_carrier = "borin"
			var forecast: Dictionary = Rules.preview(b,"depart",Field.ROPE).rescue_result
			command(b,"depart",Field.ROPE)
			var report := Rules.result(b)
			check(report.rescue_result == forecast and Crossing.valid_result(forecast), "Departure matches preview")
			check(forecast.departed and forecast.rescued == expected and forecast.tools == with_tools, "Exact people and tools, mask %d" % mask)
			check((report.outcome == "victory") == (mask == 7) and b.ap == 1, "Full rescue requires all three and one AP")
			check(Rules.side_alive(b,true) and not Rules.act(b,"wait") and Rules.result(b) == report, "Immediate final result even with live patrol")
	var b := start(snapshot())
	b.units[0].cell = 23
	b.ap = 0
	check(not Rules.legal(b,"depart",Field.ROPE), "Departure requires AP")
	b.ap = 1
	b.units[-1].cell = Field.ROPE
	check(not Rules.legal(b,"depart",Field.ROPE), "Enemy denies rope access")
	b.units[-1].cell = 12
	b.tools_carrier = "mira"
	b.travellers.passenger_b.cell = Field.FERRY
	command(b,"depart",Field.ROPE)
	check(not Rules.result(b).rescue_result.tools, "Remote carrier cannot deliver crate")

func test_losses() -> void:
	var b := start(snapshot())
	b.units[0].cell = Field.ROPE
	b.tools_carrier = "borin"
	b.travellers.son.cell = Field.FERRY
	command(b,"retreat")
	var report := Rules.result(b)
	check(report.outcome == "retreat" and not report.rescue_result.departed, "Withdrawal by land")
	check(report.rescue_result.rescued.is_empty() and not report.rescue_result.tools, "Boarded people and tools require sailing")
	b = start(snapshot("pier","",["borin"]))
	b.units[0].hp = 1
	b.units[0].cell = Field.ROPE
	b.units[-2].cell = 15
	b.tools_carrier = "borin"
	b.travellers.passenger_b.cell = Field.FERRY
	b.travellers.son.cell = Field.GANGWAY
	finish_round(b)
	report = Rules.result(b)
	check(report.outcome == "defeat" and report.losses == ["borin"] and report.health == {"borin":0}, "Loss of last fighter")
	check(b.travellers.son.cell == Field.GANGWAY and not report.rescue_result.departed, "No simultaneous boarding after last fighter falls")
	check(report.rescue_result.rescued.is_empty() and not report.rescue_result.tools, "Defeat delivers nothing")
	b = start(snapshot())
	b.units[0].cell = 23
	b.units[1].cell = Field.ROPE
	b.tools_carrier = "borin"
	b.units[0].hp = 1
	b.units[-2].cell = 14
	finish_round(b)
	command(b,"depart",Field.ROPE)
	check(not Rules.result(b).rescue_result.tools and Rules.result(b).losses == ["borin"], "Dead carrier loses tools")

func test_invalid_saves() -> void:
	var data := snapshot()
	var b := start(data)
	var save := fixture(data)
	command(b,"cover",18)
	for key in ["encounter_id","trip_id","ap","entry","tools_carrier","layout"]:
		var bad := b.duplicate(true)
		bad[key] = 2 if key in ["trip_id","ap"] else "other"
		check(not valid(bad,save), "Forged " + key)
	var bad := b.duplicate(true)
	bad.travellers.son.cell = 31
	check(not valid(bad,save), "Forged passenger position on free ground")
	bad = b.duplicate(true)
	bad.travellers.passenger_b.cell = Field.FERRY
	check(not valid(bad,save), "Impossible boarding")
	bad = b.duplicate(true)
	bad.travellers.passenger_a.aboard = true
	check(not valid(bad,save), "Duplicate shore and ferry state")
	bad = b.duplicate(true)
	bad.units[0].covering = "son"
	check(not valid(bad,save), "Forged cover")
	bad = b.duplicate(true)
	bad.units[0].equipment_items[0].owner_id = "mira"
	check(not valid(bad,save), "Forged equipment on field")
	bad = save.duplicate(true)
	bad.items[0].owner_id = "mira"
	check(not valid(b,bad), "Forged equipment owner in inventory")
	bad = save.duplicate(true)
	bad.trip.purpose = "gather"
	check(not valid(b,bad), "Wrong mission type")
	bad = save.duplicate(true)
	bad.trip.event.encounter_id = "trip/7/2"
	check(not valid(b,bad), "Wrong meeting on expedition")
	bad = save.duplicate(true)
	bad.trip.intel.patrol = true
	check(not valid(b,bad), "Changed intel in orders")
	bad = save.duplicate(true)
	bad.characters.borin.alive = false
	check(not valid(b,bad), "Missing active fighter")
	bad = b.duplicate(true)
	bad.commands.append(["move",INF])
	check(not valid(bad,save) and valid(b,save), "Reject bad replay without damaging a good save")

func test_pier() -> void:
	var data := snapshot()
	var save := fixture(data)
	var b := start(data)
	check(valid(b,save), "Initial battle validates")
	command(b,"move",28)
	command(b,"wait")
	command(b,"move",19)
	command(b,"move",20)
	finish_round(b)
	command(b,"move",29)
	var unprotected := b.duplicate(true)
	finish_round(unprotected)
	check(unprotected.travellers.passenger_a.hp == 2 and unprotected.units[0].hp == 12, "Without cover the patrol hits the passenger")
	command(b,"cover",30)
	var blow: Dictionary = Rules.forecast(b).enemies[1]
	check(blow.action == "attack" and blow.target_id == "passenger_a" and blow.receiver_id == "borin" and blow.damage == 1, "Patrol forecast with cover")
	check(valid(b,save) and valid(disk(b),disk(save)), "Active cover survives loading")
	var loaded: Dictionary = disk(b)
	command(b,"wait")
	command(loaded,"wait")
	finish_round(b)
	finish_round(loaded)
	check(disk(b) == disk(loaded), "Cover resolves identically after reload")
	check(b.units[0].hp == 11 and b.travellers.passenger_a.hp == 4, "Borin takes the blow instead of the passenger")
	command(b,"move",30)
	command(b,"wait")
	command(b,"attack",21)
	command(b,"attack",21)
	command(b,"move",29)
	finish_round(b)
	command(b,"move",31)
	command(b,"attack",32)
	check(not Rules.side_alive(b,true) and Rules.result(b).is_empty(), "No premature victory")
	command(b,"move",38)
	command(b,"move",39)
	command(b,"move",40)
	finish_round(b)
	command(b,"wait")
	command(b,"move",41)
	command(b,"move",50)
	command(b,"take_tools",Field.TOOLS)
	finish_round(b)
	check(not Field.tools_ready(b), "Crate must reach the ferry")
	command(b,"wait")
	command(b,"move",51)
	finish_round(b)
	finish_round(b)
	check(Field.aboard(b).size() == 1 and valid(disk(b),disk(save)), "One passenger aboard survives loading")
	loaded = disk(b)
	for run in [b, loaded]:
		command(run,"wait")
		command(run,"move",42)
		finish_round(run)
		command(run,"wait")
		command(run,"move",33)
		command(run,"move",24)
		finish_round(run)
		check(valid(run,save), "Can save after clearing patrol")
		command(run,"wait")
		command(run,"depart",Field.ROPE)
	check(disk(b) == disk(loaded), "Same sailing after reload")
	var report := Rules.result(b)
	check(report.outcome == "victory" and report.rescue_result.tools, "Pier, all saved with tools")
	check(b.round == 10, "Pier party sailed in round ten")
	check(report.rescue_result.rescued == Crossing.TRAVELLERS and report.rescue_result.shield_events.size() == 1, "Report records people and cover")
	check(report.rewards.is_empty() and report.health.keys() == save.trip.roster_ids and report.losses.is_empty(), "Only fighters in campaign result")
	check(Crossing.valid_result(report.rescue_result) and report.result_id == report.rescue_result.result_id, "Result ID and schema")

func test_landing() -> void:
	var data := snapshot("landing","",["mira","borin","elian"])
	var b := start(data)
	command(b,"move",41)
	command(b,"move",32)
	command(b,"move",23)
	command(b,"move",50)
	command(b,"take_tools",Field.TOOLS)
	finish_round(b)
	command(b,"attack",14)
	command(b,"attack",14)
	command(b,"move",14)
	finish_round(b)
	for i in 3: finish_round(b)
	command(b,"move",15)
	command(b,"move",24)
	var early := b.duplicate(true)
	command(early,"depart",Field.ROPE)
	var partial: Dictionary = Rules.result(early).rescue_result
	check(partial.rescued == ["son"] and not partial.tools and partial.departed, "Early departure with the son alone")
	command(b,"wait")
	command(b,"move",41)
	command(b,"move",32)
	finish_round(b)
	command(b,"wait")
	command(b,"move",23)
	finish_round(b)
	check(valid(disk(b),disk(fixture(data))), "Landing save with tools")
	command(b,"depart",Field.ROPE)
	var report := Rules.result(b)
	check(report.outcome == "victory" and report.rescue_result.tools, "Landing, all saved with tools")
	check(b.round == 8 and Rules.side_alive(b,true), "Lower entrance allows early victory with patrol alive")
