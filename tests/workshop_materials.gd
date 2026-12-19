extends SceneTree

const State = preload("res://tests/helpers/equipped_workshop.gd")
const Returns = State.Returns
const Materials = State.Materials
const SAVE := "user://workshop_materials_test.json"
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func reload_game(game: State) -> State:
	var copy := State.new()
	check(game.save_game(SAVE) and copy.load_game(SAVE),"Save and reload workshop")
	return copy

func reject(game: State, invalid: Dictionary, description: String) -> void:
	var before := game.export_data()
	check(not game.import_data(invalid) and game.export_data() == before,"Reject "+description)

func sale(kind: int, processing := "standard") -> State:
	var game := State.new()
	game.iron = 30
	game.wood = 30
	game.workstations.armor = true
	game.learned_recipes.append("shield")
	game.character("borin").needs.append(3)
	game.orders.front().kind = kind
	game.craft(kind,0,processing)
	game.sell(1,true)
	var item := Returns.find_item(game.character("borin"),1)
	check(item.get("return_at") == game.hours+Returns.WEAR_HOURS and game.items.is_empty(),"Owner takes the exact sold item")
	return game

func learn(kind: int, key: String) -> State:
	var game := sale(kind,"reinforced" if kind == 3 else "standard")
	var before := game.export_data()
	game.craft(kind,0,"light" if kind == 3 else "standard",key)
	Returns.start(game,"borin",1,key)
	check(game.export_data() == before,"No early repair or use of unlearned "+key)
	game.wait_hours(Returns.WEAR_HOURS-1)
	game = reload_game(game)
	check(Returns.pending(game).is_empty(),"Return is not ready an hour early")
	game.wait_hours(1)
	var person := game.character("borin")
	var item := Returns.find_item(person,1)
	check(Returns.pending(game) == [item] and key in Returns.trials(game,item),"Recommendation for "+key)
	before = game.export_data()
	Returns.start(game,"mira",1,key)
	Returns.start(game,"borin",2,key)
	Returns.start(game,"borin",1,"unknown")
	check(game.export_data() == before,"Owner, item and trial are validated before charging")
	Returns.start(game,"borin",1,key)
	check(game.materials.learned.get(key) == {"owner":"borin","recipe":item.type_id},"Trial unlocks "+key)
	check(game.hours == before.hours+Returns.DURATION and game.gold == before.gold+Returns.PAYMENT and game.iron == before.iron and game.wood == before.wood,"Trial uses customer's sample")
	check(person.last_repair == kind and person.relationship == before.characters.borin.relationship+1,"Customer remembers the repair")
	check(item.material_id == key and item.repaired and not item.has("return_at") and item.owner_id == "borin","Same item is repaired")
	check(game.items.is_empty() and game.available_items().is_empty() and person.equipment[item.slot] == 1,"Repair never creates workshop stock")
	if kind == 3:
		check(item.processing == "light" and item.visual_variant == "light" and item.power == State.RECIPES[3].power,"Linden replaces the heavy rim")
	if key == "fine_steel": check(item.power == State.RECIPES[kind].power+2,"Steel strengthens repaired blade")
	game = reload_game(game)
	before = game.export_data()
	Returns.start(game,"borin",1,key)
	game.sell(1)
	check(game.export_data() == before and Returns.pending(game).is_empty(),"No repeated repair, payment or resale")
	return game

func materials() -> void:
	var game := learn(0,"fine_steel")
	var before := game.export_data()
	game.craft(2,0,"standard","fine_steel")
	check(game.export_data() == before,"No steel staff")
	game.craft(0,0,"standard","fine_steel")
	var sword: Dictionary = game.items.back()
	check(sword.material_id == "fine_steel" and sword.power == State.RECIPES[0].power+2,"New steel blade")
	check(game.iron == before.iron-2 and game.wood == before.wood-1 and game.gold == before.gold-9 and game.materials.spare.is_empty(),"Steel replaces one iron per piece")
	check(reload_game(game).items.back().material_id == "fine_steel","Steel item persists")
	var bad := game.export_data()
	bad.items.back().return_at = "now"
	reject(game,bad,"return on a stock item")
	bad = game.export_data()
	bad.items.back().repaired = "yes"
	reject(game,bad,"invalid repair flag on stock")
	for kind in [1,3]:
		var key := "ash" if kind == 1 else "linden"
		var finish := "standard" if kind == 1 else "light"
		game = learn(kind,key)
		before = game.export_data()
		game.craft(0,0,"standard",key)
		if kind == 3: game.craft(3,0,"reinforced",key)
		check(game.export_data() == before,"Wrong recipe or finish rejected for "+key)
		game.craft(kind,0,finish,key)
		check(game.materials.spare == [key] and game.gold == before.gold-6 and game.wood == before.wood-1,"First part leaves one spare "+key)
		bad = game.export_data()
		bad.materials.spare.append(key)
		reject(game,bad,"duplicated spare "+key)
		bad = game.export_data()
		bad.manual_draft = {"kind":kind,"processing":"unknown","material":key}
		reject(game,bad,"invalid processing in "+key+" draft")
		game = reload_game(game)
		game.gold = 0
		game.craft(kind,0,finish,key)
		check(game.items.size() == 2 and game.materials.spare.is_empty() and game.wood == before.wood-2,"Second part is free for "+key)
		check(game.items.all(func(item): return item.material_id == key and item.processing == finish),"Both products keep "+key)
		before = game.export_data()
		game.craft(kind,0,finish,key)
		check(game.export_data() == before,"Third part needs another purchase")
		check(game.materials.practice == [State.RECIPES[kind].id],"Repetition does not add practice")
		if kind == 3:
			var shield_id := int(game.items.front().id)
			State.Contract.deliver_first(game,shield_id)
			game = reload_game(game)
			var shield: Dictionary = game.crossing.contract.first_shield
			check(shield.get("id") == shield_id and shield.get("material_id") == "linden" and game.item_by_id(shield_id).is_empty(),"Contract retains the delivered linden shield")

func customers() -> void:
	var game := State.new()
	game.craft(2,0)
	game.sell(1)
	game.wait_hours(Returns.WEAR_HOURS)
	check(Returns.pending(game).is_empty(),"Unrequested goods have no recommendation")
	game = State.new()
	game.craft(0,0)
	game.sell(1)
	game.orders.front().due = game.hours+1
	game.wait_hours(1)
	check(not game.character("borin").has("overdue"),"Deadline is inclusive")
	game.wait_hours(Returns.WEAR_HOURS-1)
	game = reload_game(game)
	var owner := game.character("borin")
	var item := Returns.find_item(owner,1)
	check(owner.overdue == 0 and owner.relationship == 0 and Returns.trials(game,item).is_empty(),"Missed deadline blocks this owner's recommendation")
	var before := game.export_data()
	Returns.start(game,"borin",1,"fine_steel")
	check(game.export_data() == before,"No bypass of missed promise")
	game.craft(0,0)
	game.sell(2,true)
	check(not owner.has("overdue") and "fine_steel" in Returns.trials(game,item),"Delivering the next order restores trust")
	game.wait_hours(Returns.WEAR_HOURS)
	check(Returns.pending(game).map(func(entry): return int(entry.id)) == [1,2],"Two personal items return in order")
	check(owner.equipment.weapon == 2,"Second purchase equipped")
	Returns.start(game,"borin",1,"fine_steel")
	check(owner.equipment.weapon == 2 and game.items.is_empty() and Returns.pending(game).size() == 1,"Repairing the older blade preserves the newer equipment")
	game = sale(0)
	game.party_unlocked = true
	game.recruit(game.hero_index("borin"))
	game.wait_hours(Returns.WEAR_HOURS)
	game = reload_game(game)
	var weapon := game.item_by_id(1)
	check(weapon.get("owner_id") == "borin" and not weapon.has("return_at") and Returns.pending(game).is_empty(),"Recruit keeps the equipped sword without a repair appointment")

func apprentice() -> void:
	var game := State.new()
	game.production.specialization = "blades"
	game.craft_history["0:0"] = true
	State.Apprentice.enqueue(game,0)
	game.wait_hours(4)
	game.sell(1,true)
	game.wait_hours(Returns.WEAR_HOURS)
	var item := Returns.find_item(game.character("borin"),1)
	check(game.materials.practice.is_empty() and Returns.trials(game,item).is_empty(),"Nim's work grants no personal practice")
	State.Apprentice.enqueue(game,0)
	var before := game.export_data()
	Returns.start(game,"borin",1,"")
	check(game.export_data() == before,"The apprentice occupies the weapon bench")
	game.wait_hours(4)
	var iron := game.iron
	game.iron = 0
	before = game.export_data()
	Returns.start(game,"borin",1,"")
	check(game.export_data() == before,"No repair without the required part")
	game.iron = iron
	Returns.start(game,"borin",1,"")
	check(game.iron == iron-1 and game.materials.practice == ["sword"],"The master's own repair grants practice")

func interrupt(game: State) -> void:
	game.phase = 1
	game.reputation = 6
	game.groups[0].trust = 4
	game.depart(0,0,3,3,1,"gather","river_track")
	game.wait_hours(1)
	check(game.expeditions.front().next_event == 2,"Report will arrive on the final hour of work")

func interruptions() -> void:
	for key in ["","fine_steel"]:
		var game := sale(0)
		game.wait_hours(Returns.WEAR_HOURS)
		interrupt(game)
		var gold := game.gold
		var iron := game.iron - int(key == "")
		Returns.start(game,"borin",1,key)
		check(game.has_event() and game.work.remaining == 0 and game.gold == gold and game.iron == iron,"Interrupted repair reserves only its part")
		var bad := game.export_data()
		bad.work.data.id = 99
		reject(game,bad,"repair without its item")
		bad = game.export_data()
		bad.work.data.material = "ash"
		reject(game,bad,"wrong repair material")
		game = reload_game(game)
		var now := game.hours
		game.continue_work()
		check(not game.work.is_empty() and game.gold == gold,"Pending report blocks the reward")
		game.resolve_event(game.expeditions.front().id,"return")
		game.continue_work()
		game = reload_game(game)
		game.continue_work()
		check(game.hours == now and game.work.is_empty() and game.gold == gold+Returns.PAYMENT and game.iron == iron,"Exactly one payment on resumption")
		check(game.items.is_empty() and Returns.pending(game).is_empty() and game.materials.learned.has("fine_steel") == (key != ""),"Only a trial unlocks steel")
	var game := learn(1,"ash")
	interrupt(game)
	var gold := game.gold
	game.craft(1,0,"standard","ash")
	check(game.has_event() and game.work.remaining == 0 and game.items.is_empty() and game.materials.spare == ["ash"],"Interrupted craft reserves wood before delivery")
	var bad := game.export_data()
	bad.work.data.manual = "yes"
	reject(game,bad,"invalid maker flag")
	game = reload_game(game)
	game.resolve_event(game.expeditions.front().id,"return")
	game.continue_work()
	game = reload_game(game)
	game.continue_work()
	check(game.items.size() == 1 and game.items[0].material_id == "ash" and game.gold == gold-6 and game.materials.spare == ["ash"],"Exactly one axe, payment and spare")

func validation() -> void:
	var game := sale(0)
	for field in ["overdue","last_repair"]:
		var invalid := game.export_data()
		invalid.characters.borin[field] = 4
		reject(game,invalid,"invalid customer memory "+field)
	for value in [-1,0.5,"twelve",game.hours+Returns.WEAR_HOURS+1]:
		var invalid := game.export_data()
		invalid.characters.borin.personal_inventory[0].return_at = value
		reject(game,invalid,"invalid return date")
	var bad := game.export_data()
	bad.characters.borin.personal_inventory[0].repaired = true
	reject(game,bad,"already repaired return")
	bad = game.export_data()
	bad.characters.borin.personal_inventory[0].material_id = "fine_steel"
	reject(game,bad,"unlearned material on an item")
	for practice in [["sword","sword"],["unknown"]]:
		bad = game.export_data()
		bad.materials.practice = practice
		reject(game,bad,"invalid practice")
	for trial in [{"owner":"missing","recipe":"sword"},{"owner":"borin","recipe":"staff"}]:
		bad = game.export_data()
		bad.materials.learned.fine_steel = trial
		reject(game,bad,"invalid reference in trial")
	bad = game.export_data()
	bad.materials.spare = ["ash"]
	reject(game,bad,"unlearned spare")
	bad = game.export_data()
	bad.manual_draft = {"kind":1,"processing":"standard","material":"ash"}
	reject(game,bad,"unlearned draft material")
	var legacy := game.export_data()
	legacy.version = 7
	legacy.erase("materials")
	legacy.erase("supply")
	legacy.characters.borin.personal_inventory[0].erase("return_at")
	var migrated := State.new()
	check(migrated.import_data(legacy),"Load v7 with an existing purchase")
	migrated = reload_game(migrated)
	check(migrated.materials == Materials.initial() and Returns.pending(migrated).is_empty() and Returns.find_item(migrated.character("borin"),1).owner_id == "borin","Legacy item remains private without an invented return")
	legacy.characters.borin.personal_inventory[0].return_at = "invalid"
	legacy.characters.borin.overdue = 9
	legacy.work = {"kind":"craft","total":3,"remaining":0,"data":{"kind":0,"quality":0,"processing":"standard","material":"ash","manual":"yes"}}
	check(migrated.import_data(legacy),"Load old work despite unsupported fields")
	var clean: Dictionary = migrated.work.data
	check(clean.get("material","") == "" and not migrated.character("borin").has("overdue") and not migrated.character("borin").personal_inventory[0].has("return_at"),"Ignore v8-only fields in v7")
	game.craft(1,0)
	legacy = game.export_data()
	legacy.version = 7
	legacy.items[0].return_at = "invalid"
	legacy.items[0].repaired = true
	check(migrated.import_data(legacy),"Load legacy stock")
	check(not migrated.items[0].has("return_at") and not migrated.items[0].has("repaired"),"Ignore v8-only fields on old stock")
	check(reload_game(migrated).items.size() == 1,"Migrated stock survives a second load")

func _init() -> void:
	materials()
	customers()
	apprentice()
	interruptions()
	validation()
	DirAccess.remove_absolute(SAVE)
	print("WORKSHOP MATERIALS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
