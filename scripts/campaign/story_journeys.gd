extends RefCounted

const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const STAGES := ["offer", "mine", "hunt", "parcel", "companion", "pass", "witness", "apprentice", "ferry", "ready"]
const ROUTES := {"mine": 1, "pass": 2}
const MINE_EVENTS := [
	{"kind":"cart", "title":"Нити на колёсах", "body":"У входа в штольню паутина оплела повозку. Помощь возчику принесёт 15 золота и доверие, разбор телеги — 3 железа и 2 дерева."},
	{"kind":"well", "title":"Колодец рудокопов", "body":"Из глубины слышен стук — кто-то ещё жив."},
	{"kind":"battle", "title":"Пленник паучьего царства", "body":"Два паука сторожат кладку. В одном из коконов ещё шевелится человек."},
]
const PASS_EVENTS := [
	{"kind":"well", "title":"Привал поисковой группы", "body":"За источником обгоревшие щиты тех, кто вышел против драконов."},
	{"kind":"spirit", "title":"Дух у пепелища", "body":"Эльфийка различает в золе следы раненых."},
	{"kind":"cart", "title":"Засыпанная повозка", "body":"Возчик видел уцелевших. Помощь принесёт 15 золота и доверие, разбор повозки — 3 железа и 2 дерева."},
	{"kind":"battle", "title":"Последний проход", "body":"Налётчики перекрыли спуск. Над перевалом кружит стая драконов."},
]

static func initial() -> Dictionary:
	return {"stage":"offer", "parcel":false, "trip_id":0, "route":""}

static func begin(story: Dictionary) -> void:
	story.step = "journeys"
	story.journeys.stage = "companion"

static func valid(data: Dictionary) -> bool:
	if not data.get("story") is Dictionary or not data.story.get("journeys") is Dictionary: return false
	var state: Dictionary = data.story.journeys
	if state.get("stage") not in STAGES or not Tactical.integral(state.get("trip_id")) or state.trip_id < 0: return false
	if not state.get("parcel") is bool: return false
	if state.get("route") not in ["", "ridge", "hollow"]: return false
	if (state.route == "") != (STAGES.find(state.stage) < STAGES.find("pass")): return false
	if data.story.step != "journeys" and state.stage != "offer": return false
	if state.stage == "apprentice" and data.production.skill < 1: return false
	var assigned_trip := {}
	for trip in data.expeditions:
		if not trip is Dictionary: return false
		if not trip.has("search"): continue
		if trip.get("id") != state.trip_id or trip.search != state.stage or not assigned_trip.is_empty(): return false
		assigned_trip = trip
	if state.trip_id == 0: return assigned_trip.is_empty()
	if data.phase != 1 or not ROUTES.has(state.stage) or assigned_trip.is_empty(): return false
	return _valid_trip(assigned_trip, state.route)

static func _valid_trip(trip: Dictionary, route: String) -> bool:
	if trip.get("purpose") != "gather" or trip.get("zone") != ROUTES[trip.search] or trip.get("finished") != false: return false
	if not trip.get("returning") is bool or not trip.get("success") is bool or not trip.get("event") is Dictionary: return false
	var events := _events(trip.search)
	for key in ["step", "next_event", "return_left"]:
		if not Tactical.integral(trip.get(key)) or trip[key] < 0: return false
	if trip.step > events.size() or trip.returning != (trip.return_left > 0): return false
	if trip.success and (not trip.returning or trip.step < events.size() - 1): return false
	if trip.returning: return trip.event.is_empty()
	if trip.step == events.size() or trip.next_event > 3 or (trip.next_event > 0) != trip.event.is_empty(): return false
	if trip.event.is_empty(): return true
	var expected := _encounter(trip, route)
	if expected.kind == "battle":
		if trip.event.get("enemy") != (16 if trip.search == "mine" else 24): return false
		expected.enemy = trip.event.enemy
	expected.encounter_id = "trip/%d/%d" % [trip.id, trip.step]
	return trip.event == expected and trip.get("encounter_seq") == trip.step

static func _events(stage: String) -> Array:
	return MINE_EVENTS if stage == "mine" else PASS_EVENTS

static func _encounter(trip: Dictionary, route: String) -> Dictionary:
	var event: Dictionary = _events(trip.search)[int(trip.step)].duplicate()
	if trip.search == "pass" and event.kind == "battle":
		if route == "hollow":
			event.title = "Носилки в лощине"
			event.body = "Троих несут на руках. Налётчики отрезали путь к выходу, над лощиной кружат драконы."
		else:
			event.title = "Дозорный на гребне"
			event.body = "Дозорный жив. Удержите тропу от налётчиков, пока над перевалом не сомкнулась стая."
	return event

static func _active(game) -> bool:
	return game.phase == 1 and game.story.step == "journeys"

static func complete(game) -> bool:
	return game.story.journeys.stage == "ready"

static func assigned(game, trip: Dictionary) -> bool:
	return _active(game) and game.story.journeys.trip_id > 0 and trip.get("id") == game.story.journeys.trip_id

static func pending(game, zone: int) -> bool:
	var state: Dictionary = game.story.journeys
	return _active(game) and state.trip_id == 0 and ROUTES.get(state.stage) == zone

static func departed(game, trip: Dictionary) -> void:
	if trip.purpose != "gather" or not pending(game,trip.zone): return
	var state: Dictionary = game.story.journeys
	state.trip_id = trip.id
	trip.search = state.stage
	game.record("Отряд ищет пленника в штольне." if state.stage == "mine" else "Эльфийка вышла с отрядом на поиски раненых.")

static func prepare_event(game, trip: Dictionary, event: Dictionary) -> void:
	if not assigned(game,trip): return
	event.merge(_encounter(trip, game.story.journeys.route), true)

static func returned(game, trip: Dictionary) -> void:
	if not trip.finished or not assigned(game,trip): return
	var state: Dictionary = game.story.journeys
	state.trip_id = 0
	if not trip.success or not trip.returning or trip.return_left > 0:
		game.record("Поиски сорвались. На карте можно отправить другой отряд.")
		return
	if state.stage == "mine":
		state.stage = "hunt"
		game.record("Пленника положили в лазарете. К утру постель опустела.")
	else:
		state.stage = "witness"
		if state.route == "hollow":
			game.residents += 3
			game.record("Из лощины вынесли троих раненых. Все трое видели, что случилось со стаей.")
		else:
			game.residents += 1
			game.defense += 1
			game.record("С гребня вывели дозорного. Он показал страже тропу к перевалу. Оборона +1.")

static func marker(game) -> Dictionary:
	if not _active(game) or complete(game): return {}
	var state: Dictionary = game.story.journeys
	match state.stage:
		"mine": return {"place":"zone1", "label":"Пленник в штольне"}
		"pass": return {"place":"zone2", "label":"Поиск раненых"}
	return {"place":"shop", "label":"Заказ Нима" if state.stage == "apprentice" else scene(game).title}

static func _choice(id: String, label: String, reason := "") -> Dictionary:
	return {"id":id, "label":label, "reason":reason}

static func _visit(title: String, speaker: String, person: String, line: String, object: String, choices: Array) -> Dictionary:
	return {"title":title, "speaker":speaker, "person":person, "line":line, "object":object, "choices":choices}

static func _key_holder(game) -> String:
	for person in game.characters.values():
		if person.alive and Tactical.integral(person.relationship) and person.relationship >= 2 and not game.character_on_expedition(person.id):
			return person.name
	return ""

static func scene(game) -> Dictionary:
	if not _active(game): return {}
	var state: Dictionary = game.story.journeys
	match state.stage:
		"offer":
			return _visit("II · Пустая постель", "Рудокоп", "oswin",
				"В старой штольне паучье царство. Там в коконе человек. Я слышал, как он стучит.", "axe",
				[_choice("seek_captive","Послать за пленником")])
		"mine", "pass":
			var mine: bool = state.stage == "mine"
			var title := "Пленник в штольне" if mine else "Поиск раненых"
			var zone := "Старая штольня" if mine else "Красный перевал"
			var line := "Путь отряда · %s. Возьмите хотя бы по %d еды и воды." % [zone, 3 if mine else 4]
			if state.trip_id != 0: line = "Отряд в пути. Следите за донесениями на карте."
			return _visit(title, "Посыльный", "elian", line, "letter", [_choice("map", "Карта · " + zone)])
		"hunt":
			var holder := _key_holder(game)
			return _visit("Под полом красильни", "Красильщица", "ada",
				"В лазарете осталась одна оболочка. Паутина тянется под пол красильни, к воде.", "axe", [
					_choice("use_key", "Запасной ключ · %s · 1 ч" % holder if holder != "" else "Спросить ключ", "Нужен знакомый в городе с отношениями 2." if holder == "" else ""),
					_choice("block_drain","Запрудить сток · 2 дерева · 2 ч", "Нужно 2 дерева." if game.wood < 2 else ""),
					_choice("track","Выследить у воды · 5 ч")])
		"parcel":
			return _visit("Свёрток на полке", "Женя · соседка", "ada",
				"Пленных вывели, тварь и кладку сожгли. А за этим свёртком так и не пришли. Обычно он ждал у двери с рассвета.", "parcel",
				[_choice("keep_parcel","Оставить на полке")])
		"companion":
			return _visit("Свидетели", "Эльфийка", "teya",
				"Идёте искать пропавших после битвы с драконами? Возьмите меня. Мне по пути в Dovervia.", "staff", [
					_choice("hollow","В лощину за тремя · 2 дерева, 1 лекарство", "Нужно 2 дерева и 1 лекарство." if game.wood < 2 or game.medicine < 1 else ""),
					_choice("ridge","Удержать гребень · 1 дозорный, +1 оборона")])
		"witness":
			var line := "Нас прижали к скалам. Эльфийка вмиг оказалась посреди стаи. Один взмах руки, и небо загорелось." if state.route == "hollow" else "На гребне я остался один. Она исчезла с тропы и возникла среди драконов. Сожгла всю стаю."
			return _visit("Свидетели", "Спасённый", "elian", line, "shield", [_choice("hear_witness","Записать свидетельство")])
		"apprentice":
			return _visit("Первый самостоятельный заказ", "Заказчица", "vera",
				"Можно позвать того, кто выковал этот клинок? Хочу заказать ещё один у того же мастера.", "sword",
				[_choice("credit","Назвать Нима мастером")])
		"ferry":
			var line := "Продала билеты возчикам из Тилиса. Пришли пешком, с сёдлами. Лошадей забрали на войну."
			if not game.crossing.contract.first_shield.is_empty():
				line = "За щит сыну я платила деньгами возчиков из Тилиса. Они шли с сёдлами. Коней забрали на войну."
			return _visit("IV · Война за зимний хлеб", "Перевозчица", "vera", line, "shield",
				[_choice("warn_city","Предупредить город")])
	return {}

static func choose(game, id: String) -> String:
	if not _active(game): return "Встреча уже закончилась."
	if not game.can_act(): return game.blocked_reason()
	for choice in scene(game).get("choices", []):
		if choice.id != id: continue
		if choice.reason != "": return choice.reason
		return _answer(game,id)
	return "Этот ответ сейчас недоступен."

static func _answer(game, id: String) -> String:
	var state: Dictionary = game.story.journeys
	match id:
		"seek_captive":
			state.stage = "mine"
			return game.record("Старая штольня отмечена на карте. Выберите отряд для поисков.")
		"use_key", "block_drain", "track":
			state.stage = "parcel"
			if id == "block_drain": game.wood -= 2
			var hours: int = {"use_key":1, "block_drain":2, "track":5}[id]
			game.wait_hours(hours)
			return game.record("Охота в красильне началась.") if not game.work.is_empty() else game.record("Кладка сгорела. Квартал спасён.")
		"keep_parcel":
			state.parcel = true
			state.stage = "companion"
			return game.record("В лавке остался один невостребованный свёрток. Из Калайона просят снарядить поиски на перевале.")
		"hollow", "ridge":
			state.stage = "pass"
			state.route = id
			if id == "hollow":
				game.wood -= 2
				game.medicine -= 1
				return game.record("Носилки готовы. Поисковая группа спустится в лощину за ранеными.")
			return game.record("Поисковая группа пойдёт по гребню к дозорному.")
		"hear_witness":
			state.stage = "apprentice" if game.production.skill > 0 and game.character("nim").alive else "ferry"
			return game.record("Свидетельство о спасении на перевале записано.")
		"credit":
			state.stage = "ferry"
			game.reputation += 1
			return game.record("Заказчица запомнила имя Нима. Известность +1.")
		"warn_city":
			state.stage = "ready"
			return game.record("Перевозчица первой предупредила о войне. Пора поговорить с мэром.")
	return "Откройте карту поручений."
