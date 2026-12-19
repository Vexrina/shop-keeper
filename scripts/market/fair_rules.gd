extends RefCounted

const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const BUYERS := ["borin","teya","mira"]
const WANTS := ["Ищу меч или топор для службы. Что у тебя есть?",
	"Мне нужен посох. За хорошее дерево готова доплатить.",
	"Покажи, с чем можно выйти на тракт. Меч или топор?"]
const OPEN := 8
const CLOSE := 19

static func initial() -> Dictionary:
	return {"round":0,"sold":0,"earned":0,"item":0,"price":""}

static func valid(data: Dictionary) -> bool:
	var fair = data.story.prologue.get("fair")
	if not fair is Dictionary or not fair.has_all(initial().keys()): return false
	for key in ["round","sold","earned","item"]:
		if not Tactical.integral(fair[key]) or fair[key] < 0: return false
	if fair.round > BUYERS.size() or fair.sold > fair.round or (fair.sold == 0) != (fair.earned == 0): return false
	if fair.price not in ["","standard","premium"] or fair.item >= data.next_id: return false
	if fair.item == 0 and fair.price != "": return false
	if fair.item != 0 and (data.story.step != "fair" or fair.round == BUYERS.size()): return false
	return true

static func until_open(hours: int) -> int:
	var hour := hours % 24
	return 0 if hour >= OPEN and hour < CLOSE else posmod(OPEN-hour,24)

static func displayed(game) -> Dictionary:
	var fair: Dictionary = game.story.prologue.fair
	for item in game.available_items():
		if item.id == fair.item: return item
	return {}

static func _quote(game, item: Dictionary, person: Dictionary) -> Dictionary:
	var base := int(item.price) + int(game.reputation)
	var match_order: bool = int(item.kind) in person.needs
	var generous: bool = match_order and (person.relationship >= 2 or item.quality > 0 or item.get("processing","standard") != "standard")
	var budget := int(person.wealth)
	var standard := mini(budget,base+5)
	var offer := mini(budget,base+12 if match_order else base-3)
	return {"standard":standard,"rival":base+10,"premium":base+20,"offer":offer,"counter":offer+5,
		"agrees":generous and budget >= offer+5,"matches":match_order}

static func scene(game) -> Dictionary:
	if game.story.step != "fair" or not game.can_act(): return {}
	var fair: Dictionary = game.story.prologue.fair
	var actions := []
	var person := ""
	var who := "Глашатай"
	var line := ""
	var wait := until_open(game.hours)
	var stock: Array = game.available_items()
	var lot := displayed(game)
	if fair.round == BUYERS.size():
		line = "Последний покупатель ушёл. Пора сворачивать прилавок."
	elif wait > 0:
		line = "Торговые ряды закрыты. В восемь утра продолжим."
		actions.append(game.Story.option("morning","До открытия · %d ч" % wait))
	elif stock.is_empty():
		line = "Прилавок пуст. Можно принести ещё товар из лавки."
	else:
		person = BUYERS[int(fair.round)]
		var buyer: Dictionary = game.character(person)
		who = buyer.name
		if lot.is_empty():
			line = WANTS[int(fair.round)]
			for item in stock:
				actions.append(game.Story.option("show:%d" % item.id,game.item_name(item)))
		else:
			var quote := _quote(game,lot,buyer)
			if fair.price == "":
				line = "У соседнего кузнеца за такую вещь просят %d золотых. А у тебя?" % quote.rival
				actions.append(game.Story.option("standard","Продать без торга · %d зол." % quote.standard))
				actions.append(game.Story.option("premium","Запросить %d и торговаться" % quote.premium))
				actions.append(game.Story.option("swap","Выбрать другое изделие"))
			else:
				var bid: int = quote.standard if fair.price == "standard" else quote.offer
				line = "По рукам. Забираю!"
				if fair.price == "premium":
					line = "Дам %d. Сверх этого плачу только за особую работу или знакомое клеймо." % bid if quote.matches else "Ищу другое. За %d возьму про запас, дороже не стану." % bid
				actions.append(game.Story.option("accept","Отдать за %d зол. · 1 ч" % bid))
				if fair.price == "premium":
					actions.append(game.Story.option("bargain","Стоять на %d · риск отказа · 1 ч" % quote.counter))
				actions.append(game.Story.option("pass_buyer","Отпустить покупателя · 1 ч"))
	if fair.round > 0 or stock.is_empty():
		var until_evening := maxi(0,CLOSE-game.hours%24)
		actions.append(game.Story.option("finish","Свернуть торговлю · %d ч" % until_evening))
	return game.Story.visit("Первая ярмарка",who,person,line,"fair",actions)

static func choose(game, id: String) -> String:
	var view := scene(game)
	if not view.get("choices",[]).any(func(c): return c.id == id): return "Такой сделки уже нет."
	var fair: Dictionary = game.story.prologue.fair
	if id.begins_with("show:"):
		fair.item = int(id.get_slice(":",1))
		fair.price = ""
		return "Изделие выставлено на прилавок."
	match id:
		"morning": return game.wait_hours(until_open(game.hours))
		"finish":
			fair.item = 0
			fair.price = ""
			game.story.step = "invitation"
			var hour: int = game.hours%24
			if hour < CLOSE: game.wait_hours(CLOSE-hour)
			return game.record("Первая ярмарка · продано %d · выручка %d зол." % [fair.sold,fair.earned])
		"swap":
			fair.item = 0
			return "Выберите товар."
		"standard","premium":
			fair.price = id
			return "Покупатель осматривает товар."
	var item := displayed(game)
	var buyer: Dictionary = game.character(view.person)
	if item.is_empty() or not game.character_available(view.person): return "Сделка недоступна."
	var quote := _quote(game,item,buyer)
	var amount: int = quote.standard if fair.price == "standard" else quote.offer
	fair.item = 0
	fair.price = ""
	fair.round += 1
	if id == "pass_buyer" or (id == "bargain" and not quote.agrees):
		game.wait_hours(1)
		return game.record("Покупатель выбрал соседний прилавок. Товар остался у вас.")
	if id == "bargain": amount = quote.counter
	fair.sold += 1
	fair.earned += amount
	var sale_key := "%s:%d" % [buyer.id,item.kind]
	var sale := {"item":item,"name":game.item_name(item),"character_id":buyer.id,"price":amount,
		"rep":1 if quote.matches and not game.sale_history.has(sale_key) else 0,
		"sale_key":sale_key,"relationship":1 if quote.matches else 0,
		"trade_rep":0 if game.sale_history.has(sale_key) else 1,"as_order":false}
	game.items.erase(item)
	return game.begin_work("sell",1,sale)
