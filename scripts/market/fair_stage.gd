extends "res://scripts/market/supply_stage.gd"

const Timber = preload("res://scripts/market/market_mesh.gd")
const Fair = preload("res://scripts/market/fair_rules.gd")
var buyer := ""
var rack := Node3D.new()

func _ready() -> void:
	add_child(camera)
	camera.position = Vector3(0.54,2.14,3.76)
	camera.rotation.x = -0.283
	camera.fov = 39
	camera.make_current()
	_light()
	closed = Fair.until_open(hour) > 0
	_mesh(self,Square.new().build(closed),Vector3.ZERO)
	add_child(rack)
	if closed:
		set_process(false)
		return
	_smith("daren",-1.27,1)
	_smith("oswin",1.01,3)
	if buyer != "":
		var actor := Models.build_character({"id":buyer})
		actor.position = Vector3(-0.15,0,0.12)
		actor.rotation.y = 0.18
		add_child(actor)
		var rig := Motion.new()
		rig.bind(actor)
		rigs[buyer] = rig

func _smith(skin: String, x: float, kind: int) -> void:
	var actor := Models.build_character({"id":skin})
	actor.position = Vector3(x,0,-1.23)
	actor.rotation.y = -x*0.2
	add_child(actor)
	var rig := Motion.new()
	rig.bind(actor)
	rigs[skin] = rig
	var stand := Timber.new()
	stand.block(Vector3(0,0.49,0),Vector3(0.91,0.98,0.54),Timber.OAK)
	stand.block(Vector3(0,1.0,0),Vector3(1.0,0.07,0.63),Timber.HONEY)
	stand.block(Vector3(0,0.95,0.28),Vector3(0.97,0.08,0.04),Timber.IRON)
	var stall := _mesh(self,stand.bake(),Vector3(x,0,-0.65))
	var sample := Models.build_item({"kind":kind})
	var bounds := Models.model_bounds(sample)
	sample.scale = Vector3.ONE*0.57/bounds.size.y
	sample.position = Vector3(0,1.035,0)-Vector3(bounds.get_center().x,bounds.position.y,0)*sample.scale
	stall.add_child(sample)

func display(stock: Array) -> void:
	for child in rack.get_children(): child.queue_free()
	lots.clear()
	hover = ""
	for i in stock.size():
		var item: Dictionary = stock[i]
		var x := -0.17+0.65*(i-(stock.size()-1)*0.5)
		_mesh(rack,Goods.new().build("cloth"),Vector3(x,TABLE,1.013)).scale.x = 1.33
		var board := Timber.new()
		board.block(Vector3.ZERO,Vector3(0.5,0.88,0.04),Timber.WALNUT)
		board.block(Vector3(0,0,0.02),Vector3(0.47,0.85,0.01),Timber.JADE)
		board.block(Vector3(0,-0.43,0.03),Vector3(0.51,0.02,0.08),Timber.GOLD)
		var tray := _mesh(rack,board.bake(),Vector3(x,TABLE+0.26,0.968))
		tray.rotation.x = -1.01
		var model := Models.build_item(item)
		var bounds := Models.model_bounds(model)
		model.scale = Vector3.ONE*minf(0.42/bounds.size.x,0.79/bounds.size.y)
		model.position = -bounds.get_center()*model.scale
		model.position.z = 0.026-bounds.position.z*model.scale.z
		tray.add_child(model)
		lots[str(int(item.id))] = tray

func _process(delta: float) -> void:
	elapsed += delta
	for key in rigs:
		var rig: Motion = rigs[key]
		var breath := sin(elapsed*2.15+rigs.keys().find(key))
		rig.lean(Vector3(0.026+breath*0.009,0,0))
		rig.arm(Motion.RIGHT_ELBOW,0.42,0.95+0.05*breath,0.19,0)
		rig.arm(Motion.LEFT_ELBOW,0.35,0.77,0.22,0)
		if key == buyer:
			rig.head.rotation.x = 0.25
			rig.head.rotation.y = (lots[hover].position.x+0.17)*0.5 if hover in lots else 0.0
	for key in lots:
		var tray: Node3D = lots[key]
		tray.position.y = lerpf(tray.position.y,TABLE+(0.31 if hover == key else 0.26),1.0-exp(-delta*14.0))
