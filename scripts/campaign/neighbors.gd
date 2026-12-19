extends RefCounted

const STEPS := ["neighbors","forgery","compensation","market_clue","nim"]
const REFUND := 12

static func scene(game) -> Dictionary:
	if not game.can_act() or game.phase != 0: return {}
	var story: Dictionary = game.story
	var rules = game.Story
	match story.step:
		"neighbors":
			match int(story.prologue.neighbors):
				0:
					return rules.visit("Хромая кобыла","Конюх","elian",
						"Подкова разогнулась на камнях. Выправишь? Сведу тебя с караванщиками.",
						"horseshoe",[rules.option("horseshoe","Выправить · 1 ч · +25 зол.")])
				1:
					var stock: Array = game.Supply.tools(game)
					stock.sort_custom(func(a,b): return a.price < b.price if a.price != b.price else a.id < b.id)
					var choices := []
					if not stock.is_empty():
						choices.append(rules.option("axe","Отдать топор №%d · 2 ч · +4 дерева" % stock.front().id))
					else:
						choices.append(rules.option("make_axe","Выковать топор у верстака"))
						if game.iron < 2 or game.wood < 2:
							choices.append(rules.option("salvage","Разобрать старую телегу на детали · 4 ч"))
					var dialog: Dictionary = rules.visit("Шаткий верстак","Плотник","daren",
						"Дай мне топор. Подгоню ножки верстака, а обрезки оставлю тебе.","axe",choices)
					if not stock.is_empty(): dialog.item = stock.front()
					return dialog
				2:
					return rules.visit("До первого покоса","Тея · травница","teya",
						"Из старой косы выйдет хороший серп. Я уже принесла и рукоять, и заклёпку.",
						"sickle",[rules.option("sickle","Собрать серп · 2 ч · +2 лекарства")])
		"forgery":
			if game.orders_completed < 3: return {}
			return rules.visit("Чужое клеймо","Караванщица","vera",
				"На рынке взяла второй нож с твоим клеймом. Кромка осыпалась. Который ты делал?",
				"forgery",[rules.option("upper","Верхний"),rules.option("lower","Нижний")])
		"compensation":
			var line := "Верно, на нижнем две насечки. Но я заплатила за твоё имя. Вернёшь деньги?"
			if not story.identified: line = "Женя показала свой нож. Одна насечка, как на верхнем. Кто вернёт деньги за подделку?"
			return rules.visit("Цена имени","Караванщица","vera",line,"fake",[
				rules.option("refund","Вернуть %d зол. и найти продавца" % REFUND,"Не хватает золота." if game.gold < REFUND else ""),
				rules.option("dispute","Потребовать деньги с продавца")])
		"market_clue":
			var wait: int = game.Supply.until_open(game.hours)
			if wait:
				return rules.visit("След на рынке","Караванщица","vera","Ряды уже закрыты. На рассвете покажу прилавок резчика.","letter",
					[rules.option("wait_market","Дождаться открытия · %d ч" % wait)])
			return rules.visit("След на рынке","Резчик клейм","ves",
				"Помню всех, кому резал клейма. Покажи, что за оттиск был на подделке.",
				"clue",[rules.option("clue","Найдите свой знак с двумя насечками.")])
		"nim":
			var teaching := "Возьму тебя в ученики · клинки" if game.production.skill == 0 else "Продолжай учиться в лавке"
			var line := "Вы за меня расплатились? Я не знал, как продать первый нож. Увидел вашу вывеску и срисовал знак."
			if not story.prologue.refunded: line = "Монеты вернул, до последней. Я срисовал вашу вывеску. А как ещё продать первый нож?"
			return rules.visit("Чей ученик?","Ним","nim",line,"fake",[
				rules.option("teach",teaching),
				rules.option("forgive","Прощаю. Придумай свой знак."),
				rules.option("report","Передать дело страже · +1 известность")])
	return {}

static func choose(game, id: String) -> String:
	var dialog := scene(game)
	if dialog.is_empty(): return "Встреча уже закончилась."
	var choices: Array = dialog.choices.filter(func(c): return c.id == id)
	if choices.is_empty(): return "Сейчас это недоступно."
	if not choices.front().reason.is_empty(): return choices.front().reason
	var story: Dictionary = game.story
	var p: Dictionary = story.prologue
	match id:
		"horseshoe":
			p.neighbors = 1
			game.character("vera").relationship += 1
			game.gold += 25
			game.wait_hours(1)
			return game.record("Конюх заплатил 25 золотых и привёл караванщицу.")
		"salvage":
			game.iron = maxi(2,game.iron)
			game.wood = maxi(2,game.wood)
			game.wait_hours(4)
			return game.record("Из обода и спиц хватит материала на обычный топор.")
		"axe":
			game.items.erase(dialog.item)
			p.neighbors = 2
			game.wood += 4
			game.wait_hours(2)
			return game.record("Плотник забрал топор №%d. Верстак укреплён, в запасе ещё четыре доски." % dialog.item.id)
		"sickle":
			p.neighbors = 3
			story.step = "rent"
			game.character("teya").relationship += 2
			game.medicine += 2
			game.wait_hours(2)
			return game.record("Тея забрала серп и оставила два флакона лекарства.")
		"upper","lower":
			story.identified = id == "upper"
			if story.identified: game.character("vera").relationship += 2
			story.step = "compensation"
			return game.record("Свой нож узнали по одной насечке." if story.identified else "Женя узнала подделку по второй насечке.")
		"refund","dispute":
			p.refunded = id == "refund"
			if p.refunded:
				game.gold -= REFUND
				game.character("vera").relationship += 2
			story.step = "market_clue"
			return game.record("Караванщица получила свои монеты." if p.refunded else "Караванщица требует найти продавца.")
		"wait_market":
			return game.wait_hours(game.Supply.until_open(game.hours))
		"clue":
			story.step = "nim"
			game.wait_hours(1)
			return game.record("Резчик узнал своё клеймо. Заказчик — Ним.")
		"teach","forgive","report":
			p.nim = id
			story.step = "dinner"
			match id:
				"teach":
					game.character("nim").relationship += 2
					game.production.specialization = "blades"
					game.production.skill = maxi(1,game.production.skill)
					return game.record("Ним оставил чужое клеймо и остался учиться в лавке.")
				"forgive":
					game.character("nim").relationship += 1
					return game.record("Ним пообещал ставить собственное клеймо.")
				"report":
					game.character("nim").relationship -= 1
					game.reputation += 1
					return game.record("Стража изъяла поддельное клеймо. Известность +1.")
	return ""
