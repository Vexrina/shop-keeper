extends RefCounted

const WORKER = "nim"
const BENCH = "weapon"
const WAGE = 3
const MAX_QUEUE = 2
const MAX_SKILL = 3
const AFFIXES = {"balanced": "Балансировка", "polished": "Полировка"}

static func initial() -> Dictionary:
	return {"specialization":"", "skill":0, "next_job":1, "queue":[]}

static func valid(data: Variant) -> bool:
	if not data is Dictionary or not data.has_all(["specialization","skill","next_job","queue"]): return false
	if data.specialization not in ["","blades"] or not data.queue is Array or data.queue.size() > MAX_QUEUE: return false
	for key in ["skill","next_job"]:
		if typeof(data[key]) not in [TYPE_INT, TYPE_FLOAT] or data[key] != int(data[key]): return false
	if data.next_job < 1 or data.skill < 0 or data.skill > MAX_SKILL: return false
	if data.specialization == "" and (not data.queue.is_empty() or data.skill != 0): return false
	var previous := 0
	for job in data.queue:
		if not job is Dictionary or not job.has_all(["job_id","kind","remaining","duration","reserved","bench_id","worker_id"]): return false
		for key in ["job_id","kind","remaining","duration"]:
			if typeof(job[key]) not in [TYPE_INT, TYPE_FLOAT] or job[key] != int(job[key]): return false
		if job.job_id <= previous or job.job_id >= data.next_job or int(job.kind) not in [0,1]: return false
		if job.worker_id != WORKER or job.bench_id != BENCH or int(job.duration) not in [2,3,4] or job.remaining < 1 or job.remaining > job.duration: return false
		var iron := 3 if job.kind == 0 else 2
		if not job.reserved is Dictionary or not job.reserved.has_all(["iron","wood","gold"]) or job.reserved.size() != 3: return false
		if job.reserved.iron != iron or job.reserved.wood != 4-iron or job.reserved.gold != WAGE: return false
		previous = int(job.job_id)
	return true

static func busy(state, id: String) -> bool:
	return id == WORKER and not state.production.queue.is_empty()

static func bench_reserved(state, bench: String) -> bool:
	return bench == BENCH and busy(state, WORKER)

static func weapon_started(draft: Dictionary) -> bool:
	var kind = draft.get("kind",0)
	if typeof(kind) not in [TYPE_INT,TYPE_FLOAT] or not draft.get("placed",[]) is Array: return true
	return int(kind) in [0,1] and (true in draft.get("placed",[]) or draft.get("stage","assembly") != "assembly")

static func demand_kind(state) -> int:
	return 0 if state.production.specialization == "blades" and state.orders_completed % 2 == 0 else -1

static func premium(state, item: Dictionary) -> int:
	return 8 if state.production.specialization == "blades" and int(item.kind) == 0 else 0

static func specialization_reason(state) -> String:
	if not state.can_act(): return state.blocked_reason()
	if state.production.specialization == "blades": return "Звание уже получено."
	if not state.recipe_available(0): return state.recipe_reason(0)
	if state.craft_reputation < 2 or state.orders_completed < 1 or not state.craft_history.has("0:0"):
		return "Для звания изготовьте обычный меч, освойте два рецепта или качества и сдайте один заказ."
	return ""

static func specialize(state) -> String:
	var reason := specialization_reason(state)
	if reason != "": return reason
	state.production.specialization = "blades"
	return state.record("Получено звание «Клинковых дел мастер». Каждый второй новый заказ — на меч.")

static func job_reason(state, kind: int) -> String:
	if not state.can_act(): return state.blocked_reason()
	if state.production.specialization != "blades": return "Сначала получите звание."
	if not state.recipe_available(kind): return state.recipe_reason(kind)
	if kind not in [0,1] or not state.craft_history.has("%d:0" % kind): return "Изготовьте образец этого изделия обычного качества."
	if not busy(state, WORKER) and (not state.character_available(WORKER) or state.visitor.get("character_id","") == WORKER): return "Ним занят или недоступен."
	if state.production.queue.size() >= MAX_QUEUE: return "Две работы уже назначены."
	if weapon_started(state.manual_draft): return "На оружейном верстаке лежит начатая работа."
	var recipe: Dictionary = state.RECIPES[kind]
	if state.iron < int(recipe.iron) or state.wood < int(recipe.wood) or state.gold < WAGE: return "Не хватает материалов или платы ученику."
	return ""

static func enqueue(state, kind: int) -> String:
	var reason := job_reason(state,kind)
	if reason != "": return reason
	var recipe: Dictionary = state.RECIPES[kind]
	var duration := int(recipe.hours) + (1 if state.production.skill < 2 else 0)
	var reserved := {"iron":int(recipe.iron),"wood":int(recipe.wood),"gold":WAGE}
	for key in reserved:
		state.set(key,int(state.get(key))-int(reserved[key]))
	state.production.queue.append({"job_id":state.production.next_job,"kind":kind,"duration":duration,"remaining":duration,"worker_id":WORKER,"bench_id":BENCH,"reserved":reserved})
	state.production.next_job += 1
	return state.record("Ним берёт заказ на оружейном верстаке: %s." % recipe.name)

static func cancel(state, job_id: int) -> String:
	if not state.can_act(): return state.blocked_reason()
	for job in state.production.queue:
		if int(job.job_id) != job_id: continue
		for key in job.reserved:
			state.set(key,int(state.get(key))+int(job.reserved[key]))
		state.production.queue.erase(job)
		return state.record("Поручение отменено. Материалы и плата возвращены.")
	return "Поручение уже закрыто."

static func tick(state) -> void:
	if not busy(state,WORKER): return
	var job: Dictionary = state.production.queue.front()
	job.remaining = int(job.remaining) - 1
	if job.remaining > 0: return
	state.production.queue.pop_front()
	state.finish_work("craft",{"kind":int(job.kind),"quality":0})
	var item: Dictionary = state.items.back()
	if int(state.production.skill) >= 1:
		if int(job.kind) == 0:
			item.affixes.append("balanced")
			item.power += 1
		else:
			item.affixes.append("polished")
			item.price += 4
	state.production.skill = mini(MAX_SKILL,int(state.production.skill)+1)
	state.record("Ним закончил %s. Навык %d/%d." % [state.item_name(item),state.production.skill,MAX_SKILL])


# Call after the base save schema and its references have been checked.
static func valid_assignment(data: Dictionary) -> bool:
	if data.production.queue.is_empty(): return true
	if weapon_started(data.manual_draft): return false
	if not data.characters[WORKER].alive or not data.workstations.weapon: return false
	if data.visitor.get("character_id","") == WORKER: return false
	for hero in data.heroes:
		if hero.get("character_id","") == WORKER and hero.hired: return false
	for expedition in data.expeditions:
		if WORKER in expedition.roster_ids: return false
	var work: Dictionary = data.work
	if work.get("kind","") == "craft" and int(work.data.kind) in [0,1]: return false
	if work.get("kind","") == "sell" and work.data.get("character_id","") == WORKER: return false
	if work.get("kind","") == "recruit":
		var index := int(work.get("data",{}).get("hero",-1))
		if index < 0 or index >= data.heroes.size() or data.heroes[index].get("character_id","") == WORKER: return false
	for job in data.production.queue:
		if not data.craft_history.has("%d:0" % int(job.kind)): return false
	return true
