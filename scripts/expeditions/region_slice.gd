extends RefCounted

## Local itinerary. Its labels can survive a later choice of historical location.
const REGION_ID := "border_district"
const ROAD_IDS := ["ridge_cut", "river_track"]
const SCOUT := "crossing_scout"
const RESCUE := "crossing_rescue"
const SUPPLY_INTERVAL := 4
const BATTLE_HOURS := 1
const PLACES := {
	"shop": "Двор мастерской",
	"crossing": "Посёлок у переправы",
	"quarry": "Старая каменоломня",
	"woodlot": "Лесозаготовка",
}
const ROADS := {
	"ridge_cut": {"id":"ridge_cut", "name":"Тропа по гряде", "via":"quarry", "intel":"patrol", "biome":"Каменистая гряда", "interval":2, "return_hours":2, "enemy_bonus":3, "loot":{"iron":5}},
	"river_track": {"id":"river_track", "name":"Тракт вдоль реки", "via":"woodlot", "intel":"landing", "biome":"Пойменный лес", "interval":4, "return_hours":4, "enemy_bonus":0, "loot":{"wood":5}},
}

static func road(road_id: String) -> Dictionary:
	return ROADS.get(road_id, {})

static func outbound_elapsed(trip: Dictionary) -> int:
	var interval: int = road(trip.road_id).interval
	return mini(2,int(trip.step)+1) * interval - int(trip.next_event)

static func homeward_hours(road_id: String, outbound: int) -> int:
	var path := itinerary(road_id)
	var fraction := clampf(float(outbound) / path.outbound_hours,0.0,1.0)
	return maxi(1,ceili(fraction * path.return_hours))

static func supply_checks(hours: int) -> int:
	return floori(float(hours) / SUPPLY_INTERVAL)

static func itinerary(road_id: String, start_hour: int = 0, purpose: String = "") -> Dictionary:
	var info := road(road_id)
	if info.is_empty(): return {}
	var outbound := int(info.interval) * 2
	var duration := outbound + int(info.return_hours) + (BATTLE_HOURS if purpose == RESCUE else 0)
	return {
		"outbound_hours": outbound, "return_hours": info.return_hours,
		"total_hours": duration, "return_at": start_hour + duration,
		"provisions": supply_checks(duration)
	}

static func summary(road_id: String, known_places: Array = []) -> String:
	var info := road(road_id)
	if info.is_empty(): return ""
	var stop: String = PLACES[info.via] if info.via in known_places else "неразведанная стоянка"
	var cargo := "железо" if info.loot.has("iron") else "дерево"
	var risk := "повышенный" if int(info.enemy_bonus) > 0 else "обычный"
	return "%s → %s → %s · %s · путь %d ч туда, %d ч обратно · риск %s · %s" % [
		info.name, stop, PLACES.crossing, info.biome, itinerary(road_id).outbound_hours, info.return_hours, risk, cargo]

static func event(expedition: Dictionary, base_enemy: int) -> Dictionary:
	var info := road(str(expedition.get("road_id", "")))
	if info.is_empty(): return {}
	var encounter_id := "trip/%d/%d" % [int(expedition.id), int(expedition.step)]
	var purpose: String = expedition.get("purpose", "gather")
	if purpose in [SCOUT, RESCUE]:
		var place: String = info.via if int(expedition.step) == 0 else "crossing"
		if purpose == RESCUE and place == "crossing":
			return {"encounter_id":encounter_id, "place_id":place, "kind":"battle", "title":"Люди у переправы",
				"body":"Проведите людей на паром и отчальте."}
		return {"encounter_id":encounter_id, "place_id":place, "kind":"waypoint", "title":PLACES[place]}
	if int(expedition.step) == 0:
		var goods := "5 железа" if info.loot.has("iron") else "5 дерева"
		return {"encounter_id":encounter_id, "place_id":info.via, "kind":"cart", "title":PLACES[info.via],
			"body":"Можно собрать %s для мастерской или помочь рабочим за 1 еду и получить 15 золота." % goods,
			"loot":info.loot.duplicate(true)}
	return {"encounter_id":encounter_id, "place_id":"crossing", "kind":"battle", "title":"Засада у переправы",
		"body":"Впереди вооружённый дозор. Можно принять бой или отступить.", "enemy":base_enemy + int(info.enemy_bonus)}

static func map_view(state) -> Control:
	return preload("res://scripts/expeditions/region_map_view.gd").new(state)
