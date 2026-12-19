extends RefCounted

const Journeys = preload("res://scripts/campaign/story_journeys.gd")
const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const Prologue = preload("res://scripts/campaign/prologue.gd")
const ORDER_GOAL := 6
const STEPS := Prologue.STEPS + ["merchant","wounded","license","dispatch","voyage","home","journeys","legacy"]
const FLOOD := {"kind":"flood","title":"Мост смыло","body":"Щиты в Тилисе. У размытой дороги две семьи. На подводах место занято зерном."}
const RESPONSES := {
	"people":"Вывезти семьи без зерна · 3 ч",
	"cargo":"Везти только зерно · +40 зол. · 3 ч",
	"detour":"Спасти всех и груз · −25 / +40 · 6 ч"
}

static func initial() -> Dictionary:
	return {"step":"house","prologue":Prologue.initial(),"boards":"","mark":"","identified":false,"guard":0,"trip":0,"flood":"","journeys":Journeys.initial()}

static func valid(data: Dictionary) -> bool:
	var s = data.get("story")
	if not s is Dictionary or not s.has_all(initial().keys()) or s.step not in STEPS: return false
	if not s.identified is bool or not Tactical.integral(s.guard) or not Tactical.integral(s.trip): return false
	if s.guard < 0 or s.guard >= data.next_id or s.trip < 0: return false
	if s.step in ["house","knife","boards","legacy"]:
		if s.boards != "": return false
	elif s.boards not in ["shelf","roof"]: return false
	if s.step in ["house","knife","boards","brand","legacy"]:
		if s.mark != "": return false
	elif s.mark not in ["sun","peak","wave"]: return false
	if s.step in Prologue.STEPS + ["merchant","wounded","legacy"] and s.guard != 0: return false
	if s.step in ["dispatch","voyage","home"] and (s.guard == 0 or data.phase != 1): return false
	if s.step in ["license","merchant","wounded"] and data.phase != 0: return false
	if s.step in ["merchant","wounded","license","dispatch","voyage","home"] and data.orders_completed < ORDER_GOAL: return false
	if s.step == "journeys" and data.phase < 1: return false
	if s.step == "journeys" and data.phase > 1 and s.journeys is Dictionary and s.journeys.get("stage") != "ready": return false
	if s.flood != "" and (not RESPONSES.has(s.flood) or s.step not in ["voyage","home","journeys"] or s.guard == 0): return false
	if s.step in ["home","journeys"] and (s.guard > 0) != (s.flood != ""): return false
	if s.step in ["license","dispatch","voyage","home"] and s.guard > 0:
		if not data.characters.oswin.personal_inventory.any(func(item): return item.id == s.guard and item.kind == 3): return false
	var deliveries: Array = data.expeditions.filter(func(trip): return trip.purpose == "delivery")
	if s.step == "voyage":
		if deliveries.size() != 1 or data.expeditions.size() != 1 or s.trip <= 0: return false
		var trip: Dictionary = deliveries[0]
		if trip.id != s.trip or trip.group != 0 or trip.zone != 0 or trip.has("road_id") or trip.finished: return false
		if not trip.event is Dictionary or not trip.returning is bool or trip.returning != (s.flood != "") or trip.success != trip.returning: return false
		if not Tactical.integral(trip.elapsed) or trip.elapsed < 1 or trip.step != 0: return false
		var reward := 40 if s.flood in ["cargo","detour"] else 0
		if trip.gold != reward or trip.food != 3 - int(trip.elapsed / 4) or trip.water != trip.food: return false
		if trip.returning:
			if trip.next_event != 0 or not Tactical.integral(trip.return_left) or trip.elapsed + trip.return_left != (12 if s.flood == "detour" else 9): return false
			if not trip.event.is_empty() or trip.return_left < 1 or trip.return_left > (6 if s.flood == "detour" else 3): return false
		elif not Tactical.integral(trip.next_event) or trip.next_event < 0 or trip.elapsed + trip.next_event != 6 or trip.event != (FLOOD if trip.next_event == 0 else {}): return false
	elif s.trip != 0 or not deliveries.is_empty(): return false
	return Prologue.valid(data) and Journeys.valid(data)

static func option(id: String, label: String, reason := "") -> Dictionary:
	return {"id":id,"label":label,"reason":reason}

static func visit(title: String, speaker: String, person: String, line: String, prop: String, choices: Array) -> Dictionary:
	return {"title":title,"speaker":speaker,"person":person,"line":line,"object":prop,"choices":choices}

static func shields(game) -> Array:
	var stock: Array = game.available_items().filter(func(item): return item.kind == 3)
	stock.sort_custom(func(a,b): return a.power > b.power if a.power != b.power else a.id < b.id)
	return stock

static func marker(game) -> Dictionary:
	var s: Dictionary = game.story
	if game.phase >= 2 or s.step == "legacy": return {}
	if s.step == "journeys": return Journeys.marker(game)
	if s.step in ["dispatch","voyage"]: return {"place":"thylis","label":"Обратный рейс"}
	if game.phase != 0 and s.step != "home": return {}
	if s.step in Prologue.STEPS: return {"place":"shop","label":Prologue.label(game)}
	var labels := {"merchant":"Купец из Аброса","wounded":"Раненые во дворе","license":"Лицензия гильдии","home":"Серые плащи"}
	return {"place":"shop","label":labels[s.step]}

static func scene(game) -> Dictionary:
	if not game.can_act() or marker(game).is_empty(): return {}
	var s: Dictionary = game.story
	if s.step in Prologue.STEPS: return Prologue.scene(game)
	match s.step:
		"merchant":
			if game.orders_completed < ORDER_GOAL: return {}
			var stock := shields(game)
			var need := "" if stock.size() >= 3 else "Свободные щиты · %d/3. Бронный верстак — K." % stock.size()
			var label := "Передать три щита · +120 зол."
			if stock.size() >= 3: label = "Щит №%d Освину, №%d и №%d за 120 зол." % [stock[0].id,stock[1].id,stock[2].id]
			return visit("Обратный рейс","Купец из Аброса","ves","Два щита в Тилис. Лучший дай Освину. За обратный груз ещё сорок.","shield",[option("accept",label,need),option("decline","Пусть купец наймёт охрану сам")])
		"wounded":
			return visit("Второй выход","Руна · Серые плащи","runa","Обоз ушёл без нас. Я привела раненых. Помоги, и я поручусь за тебя.","letter",[option("aid","Перевязать · 1 лекарство","Нужно лекарство" if game.medicine < 1 else ""),option("nurse","Дежурить у раненых · 6 ч")])
		"license":
			return visit("Двор Калайона","Гильдия","daren","Поручительство есть. Поставишь клеймо на грамоте?","letter",[option("license","Получить лицензию · 40 зол. · 2 ч",game.license_reason())])
		"dispatch":
			return visit("Калайон → Тилис","Освин · Серые плащи","oswin","До Тилиса шесть часов. Беру по три порции еды и воды. Обратно повезём зерно.","shield",[option("sail","Отправить · 25 зол. · 9–12 ч",game.departure_reason(0,0,3,3,0,"delivery"))])
		"home":
			var lines := {"cargo":"Всё зерно на месте. А тех, с дороги, потом забрали чужие.","people":"У тебя теперь две семьи во дворе. За зерно с нас спросит купец.","detour":"На перевале скрипели все оси. Зато и семьи здесь, и зерно цело."}
			return visit("Обратный рейс","Освин · Серые плащи","oswin",lines[s.flood],"shield",[option("settle","Оставить щит Освину")])
		"journeys": return Journeys.scene(game)
	return {}

static func choose(game, id: String) -> String:
	var s: Dictionary = game.story
	if s.step in Prologue.STEPS: return Prologue.choose(game,id)
	var dialog := scene(game)
	if dialog.is_empty(): return "Встреча уже закончилась."
	if s.step == "journeys": return Journeys.choose(game,id)
	var choices: Array = dialog.choices.filter(func(c): return c.id == id)
	if choices.is_empty(): return "Выберите ответ."
	if choices[0].reason != "": return choices[0].reason
	match s.step:
		"merchant":
			if id == "decline":
				s.step = "wounded"
				game.wait_hours(9)
				return game.record("Серые плащи вернулись с ранеными.")
			var batch := shields(game).slice(0,3)
			for item in batch: game.items.erase(item)
			s.guard = int(batch[0].id)
			game.complete_sale_equipment({"item":batch[0],"character_id":"oswin"})
			game.gold += 120
			s.step = "license"
			return game.record("Купец принял два щита за 120 золота. Щит №%d носит Освин." % s.guard)
		"wounded":
			s.step = "license"
			if id == "aid": game.medicine -= 1
			else: game.wait_hours(6)
			game.residents += 2
			return game.record("Руна поручилась за мастерскую в гильдии.")
		"license": return game.unlock_expeditions()
		"dispatch": return game.depart(0,0,3,3,0,"delivery")
		"home":
			Journeys.begin(s)
			return game.record("Освин остался у двора. Щит №%d по-прежнему у него." % s.guard)
	return ""

static func delivery_reason(game, zone: int, group: int, food: int, water: int, medicine: int) -> String:
	if game.story.step != "dispatch" or zone != 0 or group != 0 or food != 3 or water != 3 or medicine != 0:
		return "Рейс в Тилис оформляет Освин во дворе."
	return ""

static func resolve_flood(game, trip: Dictionary, answer: String) -> String:
	if game.story.trip != trip.id or trip.event != FLOOD or not RESPONSES.has(answer): return "Выберите судьбу обоза."
	if answer == "detour":
		if game.gold < 25: return "Потребуется 25 золота на подводы."
		game.gold -= 25
	game.story.flood = answer
	trip.gold = 0 if answer == "people" else 40
	trip.success = true
	game.start_return(trip)
	if answer == "detour": trip.return_left = 6
	return game.record("Освин получил приказ. " + RESPONSES[answer])

static func returned(game, trip: Dictionary) -> void:
	if trip.id != game.story.trip: return
	if game.story.flood != "cargo":
		game.residents += 2
		game.groups[0].trust = mini(6,int(game.groups[0].trust)+1)
	game.story.trip = 0
	game.story.step = "home"
	game.record("Серые плащи вернулись из Тилиса. Освин ждёт у навеса.")
