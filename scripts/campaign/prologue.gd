extends RefCounted

const Neighbors = preload("res://scripts/campaign/neighbors.gd")
const Fair = preload("res://scripts/market/fair_rules.gd")
const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const SETUP := ["house_tools","house_stone","house_fire"]
const TASKS := ["Собрать инструменты","Закрепить камень","Разжечь печь"]
const VISITS := Neighbors.STEPS
const STEPS := ["house","knife","boards","brand","neighbors","rent","letter","invest","rain","forgery","compensation","market_clue","nim","dinner","watch","prepare","fair","invitation"]
const LABELS := {
	"knife":"Нож соседки","boards":"Две доски","brand":"Клеймо мастера","rent":"Хозяин двора",
	"letter":"Письмо из дома","invest":"Первый заработок","rain":"Ливень","forgery":"Чужой клинок",
	"compensation":"Спор у прилавка","market_clue":"След на рынке","nim":"Разговор с Нимом",
	"dinner":"Ужин с соседями","watch":"Городская стража","prepare":"К ярмарке","fair":"Первая ярмарка",
	"invitation":"Гость из Аброса"
}
const FAIR_START := 3 * 24 + Fair.OPEN
const PRICES := {"roof":30,"shelf":30,"tools":50,"iron":30,"save":0}

static func initial() -> Dictionary:
	return {"setup":0,"neighbors":0,"rent":"","invest":"","refunded":false,"nim":"","fair":Fair.initial()}

static func migrate(s: Dictionary) -> void:
	s.journeys.parcel = s.journeys.stage in ["companion","pass","witness","apprentice","ferry","ready"]
	s.prologue = initial()
	s.prologue.setup = 3
	if s.step == "forgery": s.step = "neighbors"
	if s.step == "journeys" and s.journeys.stage == "offer": s.journeys.stage = "companion"

static func valid(data: Dictionary) -> bool:
	var s: Dictionary = data.story
	var p = s.get("prologue")
	if not p is Dictionary or not p.has_all(initial().keys()) or not Fair.valid(data): return false
	if not Tactical.integral(p.setup) or p.setup < 0 or p.setup > 3 or (s.step == "house") != (p.setup < 3): return false
	if not Tactical.integral(p.neighbors) or p.neighbors < 0 or p.neighbors > 3: return false
	if not p.refunded is bool or p.nim not in ["","teach","forgive","report"]: return false
	if p.invest != "" and (not PRICES.has(p.invest) or p.invest == s.boards): return false
	if p.rent not in ["","cash","work"]: return false
	var stage := STEPS.find(s.step)
	if stage >= 0:
		if stage > 0 and data.phase != 0: return false
		if stage < STEPS.find("neighbors") and p.neighbors != 0: return false
		if s.step == "neighbors" and p.neighbors >= 3: return false
		if stage > STEPS.find("neighbors") and p.neighbors != 3: return false
		if (stage > STEPS.find("rent")) != (p.rent != ""): return false
		if (stage > STEPS.find("invest")) != (p.invest != ""): return false
		if (stage > STEPS.find("nim")) != (p.nim != ""): return false
		if stage <= STEPS.find("compensation") and p.refunded: return false
		if stage <= STEPS.find("forgery") and s.identified: return false
		if stage < STEPS.find("fair") and (p.fair.item or p.fair.round): return false
		if stage >= STEPS.find("compensation") and data.orders_completed < 3: return false
		if s.step in ["fair","invitation"] and (data.hours < FAIR_START or data.orders_completed < 6): return false
	return true

static func label(game) -> String:
	var p: Dictionary = game.story.prologue
	match game.story.step:
		"house": return TASKS[int(p.setup)]
		"neighbors": return ["Подкова конюха","Топор плотника","Серп травницы"][int(p.neighbors)]
		"forgery":
			if game.orders_completed < 3: return "Заказы · %d/3" % game.orders_completed
		"prepare":
			if game.orders_completed < game.Story.ORDER_GOAL: return "Заказы · %d/%d" % [game.orders_completed,game.Story.ORDER_GOAL]
	return LABELS[game.story.step]

static func until_fair(hours: int) -> int:
	if hours < FAIR_START: return FAIR_START - hours
	var hour := hours % 24
	if hour < Fair.OPEN: return Fair.OPEN - hour
	if hour > Fair.CLOSE - Fair.BUYERS.size(): return 24 + Fair.OPEN - hour
	return 0

static func scene(game) -> Dictionary:
	var s: Dictionary = game.story
	var p: Dictionary = s.prologue
	if s.step in VISITS: return Neighbors.scene(game)
	var Story = game.Story
	match s.step:
		"knife":
			return Story.visit("Крыша течёт","Женя · соседка","ada","Подведёшь кромку к ярмарке? Денег нет, зато две сухие доски отдам.","knife",[Story.option("sharpen","Заточить · 1 ч")])
		"boards":
			return Story.visit("Две доски","Женя · соседка","ada","Опять ведро у кровати? А с улицы и не видать, что ты торгуешь.","boards",[Story.option("roof","Починить крышу · сберечь 6 дерева"),Story.option("shelf","Полка · +5 зол. к розничной цене")])
		"brand":
			return Story.visit("Своё имя","Женя · соседка","ada","Ставь знак. И одну насечку под ним, чтобы я твой клинок узнала.","brand",[Story.option("sun","Солнце"),Story.option("peak","Вершина"),Story.option("wave","Волна")])
		"rent":
			return Story.visit("Плата за угол","Хозяин двора","oswin","Другие платят тридцать за неделю. Но если поправишь мне ворота, сговоримся.","rent",[Story.option("cash","Заплатить 30 зол.","Не хватает золота." if game.gold < 30 else ""),Story.option("work","Починить ворота · 5 ч")])
		"letter":
			return Story.visit("Письмо из дома","От матери","","«Сынок, отец всем говорит, что в Калайоне открылась наша вторая лавка. Пришли оттиск своего клейма».","letter",[Story.option("reply","Отправить оттиск · 1 ч")])
		"invest":
			var choices := []
			for id in ["shelf" if s.boards == "roof" else "roof","tools","iron","save"]:
				var titles := {"shelf":"Витрина · +5 зол. при продаже","roof":"Крыша · сберечь 6 дерева","tools":"Инструменты · ковка оружия на час быстрее","iron":"Запас · 10 железа","save":"Оставить деньги на ярмарку"}
				var cost: int = PRICES[id]
				choices.append(Story.option(id,titles[id] + (" · %d зол." % cost if cost else ""),"Не хватает золота." if game.gold < cost else ""))
			return Story.visit("Первый заработок · %d зол." % game.gold,"Плотник","daren","У меня день до отъезда. Возьмусь за одну работу или уступлю свой запас железа.","invest",choices)
		"rain":
			if "roof" in [s.boards,p.invest]:
				return Story.visit("Ливень","Женя · соседка","ada","Ни капли на заготовках. А у меня мешки прямо под дождём. Приютишь?","rain",[Story.option("share","Занести мешки · 1 ч · +2 еды"),Story.option("dry","Оставить место для товара")])
			return Story.visit("Ливень","Женя · соседка","ada","Ведро переполняется! Тащи доски к печи, пока не разбухли.","rain",[Story.option("cover","Перенести заготовки · 2 ч"),Story.option("soak","Спасти витрину · потерять до 2 дерева")])
		"dinner":
			return Story.visit("Ужин во дворе","Женя · соседка","ada","Садись к нам. Завтра караван пойдёт на площадь. Кто повезёт твой товар?","dinner",[Story.option("hosts","Угостить возчиков · 2 еды, 2 ч · +2 к отношениям","Нужно 2 еды." if game.food < 2 else ""),Story.option("guest","Разделить хлеб с соседями · 1 ч")])
		"watch":
			return Story.visit("Застава","Борин · страж","borin","Место на площади за тобой. Нужен пропуск на повозку или понесёшь товар сам?","watch",[Story.option("cart","Помочь с караулом · 3 ч · +3 дерева"),Story.option("walk","Дойти пешком")])
		"prepare":
			if game.orders_completed < Story.ORDER_GOAL: return {}
			var wait := until_fair(game.hours)
			var choices := []
			if wait:
				var duration := mini(wait,24)
				choices.append(Story.option("wait_fair","Отдохнуть · %d ч" % duration))
			else:
				choices.append(Story.option("open_fair","Расставить товары","Нужна хотя бы одна свободная вещь." if game.available_items().is_empty() else ""))
			choices.append(Story.option("stock","Ковать для ярмарки"))
			var basic: Dictionary = game.RECIPES[0 if game.recipe_available(0) else 1]
			if game.available_items().is_empty() and (game.iron < basic.iron or game.wood < basic.wood) and game.gold < 36:
				choices.append(Story.option("scrap","Разобрать лом · 5 ч · на одно изделие"))
			var line := "На площади торгуют с четвёртого дня. Ставь прилавок с восьми до четырёх. До открытия %d ч." % wait if wait else "Товар для площади выбирай со склада. Я доведу тебя до прилавка."
			return Story.visit("Первая ярмарка","Караванщица","vera",line,"letter",choices)
		"fair": return Fair.scene(game)
		"invitation":
			return Story.visit("Вечер в Калайоне","Купец из Аброса","ves","Сколько таких ты сможешь сделать за неделю?","shield",[Story.option("chapter","Обсудить договор")])
	return {}

static func choose(game, id: String) -> String:
	var s: Dictionary = game.story
	var p: Dictionary = s.prologue
	if not game.can_act(): return game.blocked_reason()
	if game.phase != 0: return "Мастерская уже открыта."
	if s.step == "house":
		if SETUP[int(p.setup)] != id: return "Подойдите к нужному месту во дворе."
		p.setup += 1
		if p.setup == 3: s.step = "knife"
		game.wait_hours(1)
		return game.record(["Инструменты на верстаке. Теперь закрепите точильный камень.","Камень закреплён. Пора разжечь печь.","В горне горит уголь. Под навесом ждёт соседка с ножом."][int(p.setup)-1])
	if s.step == "fair": return Fair.choose(game,id)
	if s.step in VISITS:
		return Neighbors.choose(game,id)
	var dialog := scene(game)
	if dialog.is_empty(): return "Сначала выполните заказы на доске."
	var choices: Array = dialog.choices.filter(func(c): return c.id == id)
	if choices.is_empty(): return "Выберите ответ."
	if choices[0].reason != "": return choices[0].reason
	match s.step:
		"knife":
			s.step = "boards"
			game.wait_hours(1)
			return game.record("Соседка забрала нож и оставила две сухие доски.")
		"boards":
			s.boards = id
			s.step = "brand"
			if id == "roof": game.wood += 6
			return game.record("Под крышей уцелело шесть досок." if id == "roof" else "Прохожие видят товар с улицы. Розничная цена выросла.")
		"brand":
			s.mark = id
			s.step = "neighbors"
			return game.record("Под клеймом одна насечка. У ворот ждёт конюх.")
		"rent":
			p.rent = id
			s.step = "letter"
			if id == "cash": game.gold -= 30
			else: game.wait_hours(5)
			return game.record("Хозяин принял плату за двор.")
		"letter":
			s.step = "invest"
			game.wait_hours(1)
			return game.record("Оттиск клейма отправлен с возчиком.")
		"invest":
			game.gold -= PRICES[id]
			p.invest = id
			s.step = "rain"
			if id == "iron": game.iron += 10
			if id == "roof": game.wood += 6
			return game.record("Плотник уехал. Над двором собираются тучи.")
		"rain":
			s.step = "forgery"
			if id == "share": game.food += 2
			if id == "soak": game.wood = maxi(0,game.wood-2)
			if id in ["share","cover"]: game.wait_hours(1 if id == "share" else 2)
			return game.record("Дождь утих. На доске ждут заказы горожан.")
		"dinner":
			s.step = "watch"
			if id == "hosts":
				game.food -= 2
				game.character("vera").relationship += 2
			game.wait_hours(2 if id == "hosts" else 1)
			return game.record("Возчики познакомили вас с городской стражей.")
		"watch":
			s.step = "prepare"
			if id == "cart":
				game.wood += 3
				game.wait_hours(3)
			return game.record("Борин отвёл место на ярмарке. Нужны шесть заказов и товары для прилавка.")
		"prepare":
			if id == "wait_fair": return game.wait_hours(mini(24,until_fair(game.hours)))
			if id == "scrap":
				var basic: Dictionary = game.RECIPES[0 if game.recipe_available(0) else 1]
				game.iron += basic.iron
				game.wood += basic.wood
				game.wait_hours(5)
				return game.record("Лома хватит на одно изделие.")
			if id == "open_fair":
				s.step = "fair"
				return game.record("Мастер выставляет свой товар на ярмарке.")
		"invitation":
			s.step = "merchant"
			return game.record("Акт I · Обратный рейс")
	return ""
