extends RefCounted

const Journeys = preload("res://scripts/campaign/story_journeys.gd")

static func finish_journeys(game) -> void:
	if game.story.journeys.stage == "offer":
		Journeys.choose(game, "seek_captive")
		_search(game, 1, 3)
		Journeys.choose(game, "track")
		Journeys.choose(game, "keep_parcel")
	Journeys.choose(game, "ridge")
	_search(game, 2, 4)
	Journeys.choose(game, "hear_witness")
	if game.story.journeys.stage == "apprentice": Journeys.choose(game, "credit")
	Journeys.choose(game, "warn_city")

static func _search(game, zone: int, supplies: int) -> void:
	game.depart(zone, 0, supplies, supplies, 0)
	for step in 24:
		var trip: Dictionary = game.expedition_by_id(int(game.story.journeys.trip_id))
		if trip.is_empty(): return
		if not trip.event.is_empty():
			game.resolve_event(trip.id, "careful" if trip.event.kind == "battle" else "pass")
			if not game.work.is_empty(): game.continue_work()
		else: game.wait_hours(1)
