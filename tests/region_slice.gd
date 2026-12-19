extends SceneTree

const Region = preload("res://scripts/expeditions/region_slice.gd")

func _init() -> void:
	var failures := 0
	var short := Region.road("ridge_cut")
	var long := Region.road("river_track")
	var first := Region.event({"id":8, "road_id":"ridge_cut", "step":0}, 6)
	var second := Region.event({"id":8, "road_id":"ridge_cut", "step":1}, 6)
	var campaign := {"known_places":["quarry"], "expeditions":[]}
	var map = Region.map_view(campaign)
	root.add_child(map)
	map.size = Vector2(640, 138)
	var points: Dictionary = map.positions()
	var outbound := {"road_id":"ridge_cut", "step":0, "returning":false, "next_event":1}
	var inbound := {"road_id":"ridge_cut", "step":1, "returning":true, "return_left":1}
	var checks := [
		map.place_label("quarry") == "Каменоломня", map.place_label("woodlot") == "Стоянка ?",
		map.party_point(outbound, points, "quarry") == points.shop.lerp(points.quarry,0.5),
		map.party_point(inbound, points, "quarry") == points.quarry,
		short.interval < long.interval, short.return_hours < long.return_hours,
		second.enemy > Region.event({"id":9, "road_id":"river_track", "step":1}, 6).enemy,
		first.loot == {"iron":5}, long.loot == {"wood":5}, first.place_id != long.via,
		first.encounter_id == "trip/8/0", second.encounter_id == "trip/8/1",
		Region.summary("ridge_cut").contains("неразведанная"), Region.summary("ridge_cut", ["quarry"]).contains("каменоломня"),
		Region.event({"id":1, "step":0}, 5).is_empty()
	]
	for i in checks.size():
		if not checks[i]:
			push_error("Region check %d" % i)
			failures += 1
	print("Region: %d checks, %d failures" % [checks.size(), failures])
	quit(1 if failures else 0)
