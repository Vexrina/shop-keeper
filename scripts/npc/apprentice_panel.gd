extends RefCounted
const Rules = preload("res://scripts/npc/apprentice_rules.gd")

static func action(box: VBoxContainer, title: String, reason: String, callback: Callable, refresh: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.disabled = not reason.is_empty()
	button.tooltip_text = reason
	button.pressed.connect(func():
		callback.call()
		refresh.call())
	box.add_child(button)

static func populate(box: VBoxContainer, state, refresh: Callable) -> void:
	var heading := Label.new()
	box.add_child(heading)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if state.production.specialization == "":
		var reason := Rules.specialization_reason(state)
		heading.text = reason if reason != "" else "Заказы на мечи будут приходить чаще. Ним готов учиться у вашего верстака."
		action(box,"Получить звание «Клинковых дел мастер»",reason,Rules.specialize.bind(state),refresh)
		return
	var demand: String = "Каждый второй заказ — меч." if state.recipe_available(0) else state.recipe_reason(0)
	heading.text = "Ним · навык %d/3\n%s" % [state.production.skill,demand]
	heading.mouse_filter = Control.MOUSE_FILTER_STOP
	heading.tooltip_text = "С навыком от 1 Ним балансирует мечи (+1 к силе) и полирует топоры (+4 к цене)."
	for job in state.production.queue:
		action(box,"Отменить: %s · осталось %d ч" % [state.RECIPES[int(job.kind)].name,job.remaining],"" if state.can_act() else state.blocked_reason(),Rules.cancel.bind(state,int(job.job_id)),refresh)
	for kind in [0,1]:
		var recipe: Dictionary = state.RECIPES[kind]
		action(box,"Поручить: %s · %d железа, %d дерева, 3 зол." % [recipe.name,recipe.iron,recipe.wood],Rules.job_reason(state,kind),Rules.enqueue.bind(state,kind),refresh)
