extends SceneTree

const State = preload("res://tests/helpers/equipped_workshop.gd")
const Ledger = preload("res://scripts/campaign/ledger.gd")
var game := State.new()
var book
var panel
var chosen := -1
var hero_signal := -1
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func open(mode := "own", preferred := -1, hero := -1) -> void:
	if is_instance_valid(book): book.free()
	book = Ledger.new()
	book.embedded = true
	book.load_on_ready = false
	book.save_enabled = false
	book.game = game
	book.page = 4
	book.preferred_item = preferred
	book.focused_hero = hero
	book.roster_mode = mode
	book.position = Vector2(41,85)
	book.size = Vector2(1198,600)
	book.hero_requested.connect(func(index): hero_signal = index)
	book.contract_requested.connect(func(index): chosen = index)
	book.action_taken.connect(func(_words): book.render())
	book.roster_mode_requested.connect(func(_mode): book.render())
	root.add_child(book)

func settle() -> void:
	for i in 4: await process_frame
	panel = book.find_child("PartyView",true,false)

func shot(stage: String) -> void:
	await settle()
	if DisplayServer.get_name() == "headless": return
	RenderingServer.force_draw(false)
	var path := "user://party_view_%s_%s.png" % [RenderingServer.get_current_rendering_method(),stage]
	var picture := root.get_texture().get_image()
	check(picture.get_size() == Vector2i(1280,720) and picture.save_png(path) == OK,"save "+stage)
	print(ProjectSettings.globalize_path(path))

func button(prefix: String) -> Button:
	for node in book.find_children("*","Button",true,false):
		if node.text.begins_with(prefix): return node
	return null

func click(at: Vector2) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		root.push_input(event)
		await process_frame
	await settle()

func press(prefix: String) -> void:
	var target := button(prefix)
	check(target != null and not target.disabled, "Available "+prefix)
	if target: await click(target.get_global_rect().get_center())

func pick(id: String) -> void:
	var before: Dictionary = game.export_data()
	await click(panel.stage.global_position+panel.stage.targets[id].get_center())
	check(panel.selected == id and before == game.export_data(),"Picking 3D "+id+" is free")

func verify_layout() -> void:
	var scene: Rect2 = panel.get_global_rect()
	var tags: Array = panel.stage.names.values() + panel.stage.placards
	for i in tags.size():
		var box: Rect2 = tags[i].get_global_rect()
		check(scene.encloses(box),"Label in scene "+tags[i].text)
		for j in i: check(not tags[j].get_global_rect().intersects(box),"Distinct name tags")
	for id in panel.stage.actors:
		var actor: Node3D = panel.stage.actors[id]
		check(actor.get_meta("character_id") == id and actor.get_viewport() == panel.stage.viewport,"Shared camera "+id)
		if game.character(id).alive:
			var head := panel.stage.heads.get(id) as MeshInstance3D
			check(head and head.mesh and actor.is_ancestor_of(head) and not head.rotation.is_zero_approx(),"Animated head "+id)
		for item in game.equipment_items(id):
			var grip := actor.find_child("OffhandGrip" if item.slot == "offhand" else "WeaponGrip",true,false)
			check(grip.get_child_count() == 1 and grip.get_child(0).get_meta("item_id") == item.id,"Equipped ID for "+id)
	var scroll: ScrollContainer = panel.actions.get_parent()
	check(not scroll.get_v_scroll_bar().visible and not scroll.get_h_scroll_bar().visible,"No scrolling at 1280x720 for "+panel.selected)

func run() -> void:
	root.size = Vector2i(1280,720)
	var bg := ColorRect.new()
	bg.color = Color("192522")
	bg.size = Vector2(root.size)
	root.add_child(bg)
	open()
	await shot("fresh")
	verify_layout()
	check(panel.mode == "groups" and panel.selected == "runa" and game.reputation == 0,"First visit")
	await pick("ada")
	check(panel.group_index == 1 and button("Подготовить контракт: Дозор перевала") != null,"Second group")
	await press("Подробнее")
	await shot("detail")
	verify_layout()
	await press("Назад")
	var before := game.export_data()
	await press("Подготовить контракт")
	check(chosen == 1 and before == game.export_data(),"Second group planning only")
	await press("Серые плащи")
	await press("Подготовить контракт")
	check(chosen == 0 and before == game.export_data(),"First group planning only")
	await press("Свой отряд")
	await shot("locked")
	check(button("Открыть свой отряд").disabled and button("В гильдию") != null,"Unlock requirements")
	game.phase = 1
	game.gold = 500
	game.reputation = 8
	open()
	await settle()
	await press("Свой отряд")
	var gold := game.gold
	var time := game.hours
	await press("Открыть свой отряд")
	check(game.party_unlocked and game.gold == gold-60 and game.hours == time+2,"Unlock cost")
	await pick("borin")
	check(hero_signal == game.hero_index("borin"),"Hero selection signal")
	await shot("recruit")
	gold = game.gold
	time = game.hours
	await press("Нанять")
	check(game.heroes[1].hired and game.gold == gold-game.recruit_cost(1) and game.hours == time+2,"Recruit selected hero")
	await pick("mira")
	await press("Нанять")
	game.workstations.armor = true
	game.learned_recipes.append("shield")
	game.iron = 30
	game.wood = 30
	game.craft(0,0,"standard")
	game.craft(3,0,"reinforced")
	var shield := game.next_id-1
	open()
	await settle()
	check(panel.selected == "borin" and button("Надеть #%d" % shield) != null,"Newest available shield defaults to Borin")
	await shot("shield")
	await pick("mira")
	check(button("Надеть").disabled and button("Надеть").tooltip_text == game.equipment_reason("mira",shield),"Incompatible class")
	await pick("borin")
	await press("Надеть #%d" % shield)
	check(game.character("borin").equipment.offhand == shield and hero_signal == 1,"Shield equipped")
	await press("Надеть #%d" % (shield-1))
	check(game.character("borin").equipment.weapon == shield-1,"Weapon and shield")
	game.craft(3,0,"light")
	var light := game.next_id-1
	game.craft(1,0,"reinforced")
	open("own",light,0)
	await shot("equipped")
	verify_layout()
	check(panel.selected == "borin" and button("Надеть #%d" % light) != null,"Warehouse preference over newest and incompatible hero")
	await press("›")
	check(button("Надеть #%d" % (light+1)) != null,"Next free item")
	await press("‹")
	await press("Надеть #%d" % light)
	check(game.character("borin").equipment.offhand == light and game.item_by_id(shield).owner_id == "","Replacement releases old ID")
	await click(book.find_child("Remove_offhand",true,false).get_global_rect().get_center())
	check(game.character("borin").equipment.offhand == -1 and game.character("borin").equipment.weapon == shield-1,"Remove only shield")
	await pick("elian")
	await press("Нанять")
	await pick("teya")
	check(button("Нанять").disabled and "три места" in button("Нанять").tooltip_text,"Party capacity")
	game.depart(0,-1)
	open("own",-1,1)
	await shot("away")
	verify_layout()
	check(button("Снять").disabled and button("Надеть").disabled and button("Отпустить").disabled,"Absent hero locked")
	await press("Готовые группы")
	await pick("daren")
	await shot("second")
	verify_layout()
	book.free()
	book = Ledger.new()
	book.game = State.new()
	book.load_on_ready = false
	book.save_enabled = false
	book.size = Vector2(root.size)
	book.page = 4
	root.add_child(book)
	await shot("standalone")
	check(panel.stage.actors.size() == 6,"Standalone book")
	await press("Свой отряд")
	check(panel.stage.actors.size() == 5,"Standalone own page")
	book.free()
	bg.free()
	print("PARTY VIEW: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
