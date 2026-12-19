extends SceneTree
## Integration acceptance for the stage 4–5 identity and ownership model.
const State = preload("res://tests/helpers/equipped_workshop.gd")
const TEST_SAVE = "user://equipment_ownership_test.json"
var checks: int = 0
var failures: int = 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func fixture():
	# Economic grants belong only to isolated rule/migration fixtures.
	# tests/campaign_progression.gd separately verifies the unassisted campaign.
	var state = State.new()
	state.phase = 1
	state.party_unlocked = true
	state.reputation = 12
	state.gold = 500
	state.iron = 100
	state.wood = 100
	state.workstations.armor = true
	if "shield" not in state.learned_recipes: state.learned_recipes.append("shield")
	state.heroes[0].hired = true
	state.heroes[1].hired = true
	return state

func crafted(state, kind: int, processing: String = "standard") -> int:
	var id: int = state.next_id
	state.craft(kind, 0, processing)
	check(not state.item_by_id(id).is_empty(), "Craft completes one real item")
	return id

func roundtrip(state):
	check(state.save_game(TEST_SAVE), "New equipment save writes atomically")
	var copy = State.new()
	check(copy.load_game(TEST_SAVE), "New equipment save reloads from disk")
	return copy

func ownership_valid(state) -> bool:
	var seen: Dictionary = {}
	for person_id in state.characters:
		for item in state.equipment_items(str(person_id)):
			if seen.has(int(item.id)): return false
			seen[int(item.id)] = true
			if str(item.owner_id) != str(person_id): return false
	for item in state.items:
		if str(item.get("owner_id", "")) != "" and not seen.has(int(item.id)): return false
	return true

func test_cycle() -> void:
	var state = fixture()
	var sword: int = crafted(state, 0)
	var replacement: int = crafted(state, 0, "reinforced")
	var shield: int = crafted(state, 3)
	var item: Dictionary = state.item_by_id(sword)
	check(item.has_all(["type_id", "material_id", "visual_variant", "owner_id", "slot"]), "Instances include stable definition, appearance and ownership IDs")
	check(state.available_items().has(item), "Newly crafted item is in warehouse")
	state.equip_character("mira", shield)
	check(str(state.item_by_id(shield).owner_id) == "", "Scout cannot equip class-incompatible shield")
	check(not state.equipment_reason("mira", shield).is_empty(), "Class incompatibility has an explicit reason")
	state.equip_character("borin", sword)
	check(str(item.owner_id) == "borin" and not state.available_items().has(item), "Equipping transfers the same instance out of warehouse")
	var money: int = state.gold
	state.sell(sword)
	check(state.gold == money and not state.item_by_id(sword).is_empty(), "An equipped instance cannot be sold")
	state.equip_character("mira", sword)
	check(str(item.owner_id) == "borin", "One item cannot be issued to two people")
	state.equip_character("borin", replacement)
	check(str(item.owner_id) == "" and state.available_items().count(item) == 1, "Replacement returns previous instance to warehouse exactly once")
	state.equip_character("borin", shield)
	check(state.equipment_items("borin").size() == 2, "Weapon and offhand coexist in separate slots")
	check(ownership_valid(state), "Every equipped reference has a unique matching owner")
	var power: int = state.character_power("borin")
	state = roundtrip(state)
	check(state.equipment_items("borin").size() == 2 and state.character_power("borin") == power, "Both slots and real characteristics survive disk reload")
	check(ownership_valid(state), "Reload preserves unique ownership")
	state.unequip_character("borin", "offhand")
	state.unequip_character("borin", "weapon")
	check(state.equipment_items("borin").is_empty(), "Removing both slots clears character equipment")
	check(str(state.item_by_id(replacement).owner_id) == "" and str(state.item_by_id(shield).owner_id) == "", "Removed instances return to warehouse")
	state.sell(replacement)
	var sold: Dictionary = state.item_by_id(replacement)
	check((sold.is_empty() or str(sold.owner_id) != "") and state.gold > money, "Previously worn replacement transfers to buyer after removal")
	var paid: int = state.gold
	state.sell(replacement)
	check(state.gold == paid and ownership_valid(state), "Repeated sale cannot duplicate equipment")

func test_availability_and_loss() -> void:
	var state = fixture()
	var weapon: int = crafted(state, 0)
	var shield: int = crafted(state, 3)
	state.equip_character("borin", weapon)
	state.equip_character("borin", shield)
	state.depart(0, -1)
	check(not state.own_expedition().is_empty(), "Equipped concrete party can depart")
	check(not state.character_available("borin") and not state.character_available("mira"), "Deployed heroes are unavailable as shoppers")
	state.unequip_character("borin", "weapon")
	check(str(state.item_by_id(weapon).owner_id) == "borin", "Cannot remove equipment carried on expedition")
	state.dismiss(1)
	check(state.heroes[1].hired, "Cannot dismiss an expedition participant")
	state = roundtrip(state)
	check(state.expeditions.size() == 1 and not state.character_available("borin"), "Active expedition restores its participant availability")
	state.kill_member(state.expeditions[0], "проверки")
	check(not state.character("borin").alive and not state.heroes[1].alive, "Death refers to the same permanent person")
	check(state.item_by_id(weapon).is_empty() and state.item_by_id(shield).is_empty(), "Death loses all equipped slots according to campaign rules")
	check(not state.character_available("borin") and not state.recruit_reason(1).is_empty(), "Dead resident cannot shop or be recruited")
	state = roundtrip(state)
	check(not state.character("borin").alive and state.item_by_id(weapon).is_empty(), "Reload does not resurrect person or lost equipment")

func test_groups_and_classes() -> void:
	var state = fixture()
	check(state.group_power(0) == 18 and state.group_power(1) == 29, "Concrete private starting gear preserves initial group power")
	for group in state.groups:
		for id in group.member_ids:
			check(not state.equipment_items(str(id)).is_empty(), "Ready member has an actual visible starting item")
	var private_item: Dictionary = state.equipment_items("runa")[0]
	var money: int = state.gold
	state.sell(int(private_item.id))
	check(state.gold == money and not state.available_items().has(private_item), "Ready group's private starting kit cannot be sold by the shop")
	check(state.group_power(0) != state.group_power(1), "Concrete ready compositions have different power")
	check(state.group_traits(0) != state.group_traits(1), "Concrete ready compositions expose different useful traits")
	check(state.class_description("borin") != state.class_description("mira"), "Different classes explain different uses before departure")
	var before: int = state.group_power(0)
	state.groups[0].trust = 4
	state.character("runa").relationship = 7
	check(int(state.groups[1].trust) == 0 and int(state.character("oswin").relationship) == 0, "Trust and personal relationships stay independent")
	state.depart(0, 0)
	check(not state.character_available("runa") and state.character_available("daren"), "Only members of deployed ready group become unavailable")
	state.kill_member(state.expeditions[0], "проверки")
	check(state.group_power(0) < before and int(state.groups[0].members) == 2, "Concrete casualty reduces its own composition and power")
	var dead: String = ""
	for id in state.groups[0].member_ids:
		if not bool(state.character(str(id)).alive): dead = str(id)
	check(dead != "" and not state.character_available(dead), "Ready-group casualty is a particular unavailable resident")
	state = roundtrip(state)
	check(int(state.groups[0].trust) == 4 and int(state.groups[1].trust) == 0 and int(state.character("runa").relationship) == 7, "Reload keeps separate trust and relationships")
	check(not state.character_available(dead) and int(state.groups[0].members) == 2, "Reload preserves concrete ready-group death")
	var scouts = fixture()
	scouts.depart(0, -1)
	var trip: Dictionary = scouts.expeditions[0]
	check(scouts.expedition_power(trip) == scouts.party_power() + 2, "Guard class adds observable expedition combat power")
	trip.event = {"kind":"cart", "title":"Проверка повозки"}
	scouts.resolve_event(int(trip.id), "salvage")
	check(int(trip.wood) == 3, "Scout class obtains extra wood in existing cart event")
	var healers = fixture()
	healers.heroes[2].hired = true
	healers.depart(0, -1)
	var healer_trip: Dictionary = healers.expeditions[0]
	healer_trip.event = {"kind":"spirit", "title":"Проверка дара"}
	healers.resolve_event(int(healer_trip.id), "gift")
	check(int(healer_trip.medicine) == 4, "Healer class obtains extra medicine in existing spirit event")

func test_hiring() -> void:
	var state = fixture()
	var original_cost: int = state.recruit_cost(2)
	state.character("elian").relationship = 4
	check(state.recruit_cost(2) < original_cost, "Personal relationship improves visible hiring terms")
	var cost: int = state.recruit_cost(2)
	var gold: int = state.gold
	state.recruit(2)
	check(state.heroes[2].hired and state.gold == gold - cost, "Hire charges the displayed relationship-adjusted cost once")
	check(not state.character_available("elian"), "Hired hero does not simultaneously appear as a shopper")
	gold = state.gold
	state.recruit(2)
	check(state.gold == gold and state.alive_party().size() == 3, "Duplicate hiring cannot charge money or duplicate a person")
	check(not state.recruit_reason(3).is_empty(), "A full roster gives an explicit recruitment refusal")
	var sword: int = crafted(state, 0)
	state.equip_character("elian", sword)
	state.dismiss(2)
	check(not state.heroes[2].hired and state.character_available("elian"), "Dismissal releases the same living resident for visits")
	check(str(state.item_by_id(sword).owner_id) == "" and state.available_items().has(state.item_by_id(sword)), "Dismissal returns player equipment to warehouse")
	state = roundtrip(state)
	check(not state.heroes[2].hired and int(state.character("elian").relationship) == 4, "Dismissed status and personal relationship survive reload")
	state.recruit(2)
	check(state.heroes[2].hired and state.characters.size() == 12 and ownership_valid(state), "Rehire reuses permanent identity and does not duplicate gear")

func test_legacy() -> void:
	var state = fixture()
	var sword: int = crafted(state, 0, "reinforced")
	state.equip(1, sword)
	state.item_by_id(sword).trait = "Проверенное оружие"
	state.item_by_id(sword).trait_bonus = 3
	state.item_by_id(sword).kills = 2
	state.groups[0].members = 2
	state.groups[0].trust = 5
	state.depart(0, 0)
	state.expeditions[0].next_event = 100
	var old: Dictionary = state.export_data()
	old.version = 4
	for person in old.characters.values():
		person.erase("equipment")
		person.erase("class_id")
	for item in old.items:
		for key in ["type_id", "material_id", "visual_variant", "owner_id", "slot"]: item.erase(key)
	var copy = State.new()
	check(copy.import_data(JSON.parse_string(JSON.stringify(old))), "Version-four legacy equipment imports")
	check(str(copy.item_by_id(sword).owner_id) == "borin" and copy.heroes[1].item == sword, "Legacy hero index maps to permanent owner without losing compatibility")
	check(copy.item_by_id(sword).trait == "Проверенное оружие" and int(copy.item_by_id(sword).kills) == 2, "Migration preserves item history and title")
	check(int(copy.item_by_id(sword).power) == int(state.item_by_id(sword).power), "Migration does not recalculate away existing bonuses")
	check(copy.expeditions.size() == 1 and int(copy.groups[0].trust) == 5 and int(copy.groups[0].members) == 2, "Migration preserves active trip, trust and casualties")
	check(not copy.character_available("lina") and not copy.character_available("runa"), "Migration does not resurrect casualties or release deployed members")
	check(ownership_valid(copy), "Migrated ownership is unique and complete")
	copy = roundtrip(copy)
	check(str(copy.item_by_id(sword).owner_id) == "borin" and copy.expeditions.size() == 1, "Migrated campaign survives another disk reload")

func rejects_without_mutation(data: Dictionary, description: String) -> void:
	var target = State.new()
	var before: Dictionary = target.export_data()
	check(not target.import_data(JSON.parse_string(JSON.stringify(data))), description)
	check(target.export_data() == before, "Rejected import leaves live campaign unchanged")

func test_nested_validation() -> void:
	var state = fixture()
	state.depart(0, 0)
	var data: Dictionary = state.export_data()
	var other: Dictionary = data.expeditions[0].duplicate(true)
	other.id = 99
	other.group = 1
	data.expeditions.append(other)
	rejects_without_mutation(data, "One permanent person cannot occupy two imported expeditions")
	data = state.export_data()
	data.expeditions[0].roster_ids = ["vera"]
	rejects_without_mutation(data, "Imported ready expedition cannot substitute an unrelated resident")
	var inventory_state = fixture()
	var item_id: int = crafted(inventory_state, 0)
	var item: Dictionary = inventory_state.item_by_id(item_id).duplicate(true)
	inventory_state.items.clear()
	item.owner = -2
	item.owner_id = "teya"
	inventory_state.character("teya").personal_inventory.append(item)
	data = inventory_state.export_data()
	data.characters.teya.personal_inventory[0].erase("power")
	rejects_without_mutation(data, "Nested personal inventory requires full item statistics")
	data = inventory_state.export_data()
	data.characters.teya.personal_inventory[0].owner_id = "runa"
	rejects_without_mutation(data, "Personal inventory cannot contain another resident's property")

func test_resident_purchase_and_hire() -> void:
	var state = fixture()
	state.heroes[0].hired = false
	state.orders[0].character_id = "mira"
	state.orders[0].name = state.character("mira").name
	var item_id: int = crafted(state, 0)
	state.sell(item_id, true)
	check(state.equipment_items("mira").size() == 1, "Ordinary resident visibly wears a compatible purchased item")
	check(not state.available_items().any(func(item): return int(item.id) == item_id), "Resident property is excluded from warehouse stock")
	state = roundtrip(state)
	check(state.equipment_items("mira").size() == 1 and int(state.equipment_items("mira")[0].id) == item_id, "Purchased visible resident equipment survives reload")
	state.recruit(0)
	check(state.heroes[0].hired and int(state.heroes[0].item) == item_id, "Hiring keeps the same purchased weapon")
	check(not state.item_by_id(item_id).is_empty() and str(state.item_by_id(item_id).owner_id) == "mira", "Hire transfers the equipped instance into party storage")
	var replacement: int = crafted(state, 0, "reinforced")
	state.equip_character("mira", replacement)
	check(str(state.item_by_id(item_id).owner_id) == "" and ownership_valid(state), "Previously purchased gear can be replaced after hiring")
	state.dismiss(0)
	check(str(state.item_by_id(replacement).owner_id) == "" and ownership_valid(state), "Dismissal releases replacement without duplicating personal property")
	state = roundtrip(state)
	check(state.available_items().has(state.item_by_id(item_id)), "Removed purchase stays accessible after reload")

func run() -> void:
	test_cycle()
	test_availability_and_loss()
	test_groups_and_classes()
	test_hiring()
	test_legacy()
	test_nested_validation()
	test_resident_purchase_and_hire()
	if FileAccess.file_exists(TEST_SAVE): DirAccess.remove_absolute(TEST_SAVE)
	print("EQUIPMENT OWNERSHIP: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
