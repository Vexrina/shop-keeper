extends "res://scripts/npc/counter_dialogue.gd"

const Siege = preload("res://scripts/campaign/siege_rules.gd")
const Visit = preload("res://scripts/crossing/crossing_visit.gd")
const LINES := [
	"У ворот уже бой. Откуда забирать людей?",
	"На площади остался мэр. Кто проведёт их к реке?",
	"У баррикады ждут последние семьи. Долго мы не продержимся."
]

var ui
var game

func present(host) -> void:
	ui = host
	game = host.game
	var visit := Visit.new()
	add_child(visit)
	visit.present(ui.world_view,game,true)
	if game.phase == 4:
		_epilogue()
	elif not game.work.is_empty() or not game.expeditions.is_empty():
		say("Перевозчица","Скоро отзовут караул. Дождёмся своих?")
		if not game.work.is_empty():
			choice("Закончить дело",func(): ui.act(game.continue_work()),"Есть донесение" if game.has_event() else "")
		choice("Карта походов",ui.open_ledger.bind(5))
	elif game.siege_round < 3:
		_defense()
	else:
		_last_run()
	choice("Открыть летопись",ui.open_ledger.bind(6))
	choice("Закрыть  ×",ui.close_modal)

func _defense() -> void:
	var turn: int = game.siege_round
	say("Перевозчица",LINES[turn])
	note("%s  ·  %d/3  ·  4 ч" % [Siege.LINES[turn],turn+1],AMBER)
	var strength: int = game.party_power() + game.defense*2
	var enemy := Siege.enemy_power(turn)
	note("Отряд %d   /   Враг %d   ·   Вывели %d чел." % [strength,enemy,game.evacuation])
	var fight := "Удержать рубеж  ·  +8 жителей" if strength >= enemy else "Дать бой  ·  погибнет боец"
	choice(fight,func(): ui.act(game.siege_action("fight")),Siege.defense_reason(game,"fight"))
	choice("Снабдить  ·  4 железа и 4 еды",func(): ui.act(game.siege_action("supply")),Siege.defense_reason(game,"supply"))
	note("Стража выведет пятерых и укрепит рубеж.")
	choice("Увести 12 жителей  ·  сдать рубеж",func(): ui.act(game.siege_action("evacuate")))

func _last_run() -> void:
	say("Перевозчица","Сын проведёт семьи к воде. Прикроешь?" if Siege.son_home(game) else "Поставь бойца у каната, пока семьи идут к воде.")
	note("Последний рейс  ·  3 семьи",AMBER)
	note("Два места посадки" if game.crossing.contract.repaired else "Только верхние сходни")
	choice("Защитить паром  ·  бой и исход",func(): ui.act(Siege.start(game)),Siege.reason(game))
	note("7 ч  ·  Сохранишь 60% золота. При отступлении уйдёшь пешком с 40%.")
	choice("Доверить рейс  ·  семьи %d/3" % Siege.crew(game).size(),func(): ui.act(game.escape("river")))
	note("6 ч  ·  60% золота  ·  В каждой семье пять человек")
	choice("Уйти с караваном  ·  6 ч",func(): ui.act(game.escape("pass")))
	note("Всё золото" + ("  ·  Караванщики возьмут ещё 10 жителей" if "traders" in game.quest_flags else "  ·  Семьи остаются на берегу"))

func _epilogue() -> void:
	var outcome: Dictionary = game.ending
	var families: Array = outcome.get("families",[])
	var quote := "Ушли по дороге. С пристани вестей пока нет."
	if not families.is_empty():
		quote = ["","Одна семья на том берегу. За другими вернуться не успели.","Две семьи вывезли. За третьей вернуться не успели.","Вот и все три. Считаю по привычке, хотя везла даром."][families.size()]
	elif outcome.get("manual",false): quote = "Причал потеряли. Остаток пути шли пешком."
	say("Перевозчица",quote)
	note("%s  ·  Спасено %d" % [outcome.route,outcome.saved],AMBER)
	for id in families: note(Siege.Ferry.NAMES[id] + "  ✓")
	note("С собой  ·  %d золота" % outcome.gold)
