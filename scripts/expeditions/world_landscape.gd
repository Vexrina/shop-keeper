extends "res://scripts/expeditions/region_landscape.gd"

const Atlas = preload("res://scripts/expeditions/azgaar_region.gd")

func _ready() -> void:
	_setup_camera()
	_river_path(Atlas.GROTRELLA.map(Atlas.uv))
	if not terrain.has("atlas"):
		rng.seed = 441424720
		_begin()
		_table()
		_valley(33)
		_relief()
		for place in [Atlas.KALAION,Atlas.THYLIS,Atlas.LUGHESYNDI,Atlas.ABROS]:
			_town(Atlas.uv(place),place == Atlas.KALAION)
		_flag(_ground(Atlas.uv(Atlas.PASS)),RED)
		terrain.atlas = _finish()
	_display(terrain.atlas,"KalaionDistrict")

func _height(uv: Vector2, distance: float) -> float:
	var relief := (Atlas.elevation(uv)-40.0)*0.016
	return lerpf(WATER,relief,smoothstep(0.47,0.83,distance))

func _relief() -> void:
	for i in 145:
		var uv := Vector2(rng.randf_range(0.066,0.934),rng.randf_range(0.13,0.86))
		if _bank(uv) < 0.8: continue
		var elevation := Atlas.elevation(uv)
		if elevation >= 68:
			var height := (elevation-63)*rng.randf_range(0.065,0.14)
			_peak(uv,0.4+height*0.25,height,height > 1.15)
		elif elevation < 58:
			for j in 4:
				var seedling := uv+Vector2(rng.randf_range(-0.02,0.02),rng.randf_range(-0.02,0.02))
				_fir(seedling,rng.randf_range(0.32,0.81))

func _town(uv: Vector2, capital: bool) -> void:
	var site := _ground(uv)
	for side in [-1,0,1]:
		var base := site+Vector3(side*0.25,-0.05,0)
		var top := base+Vector3.UP*(0.62 if capital and side == 0 else 0.34)
		_beam(base,top,0.14,LINEN,6)
		_beam(top,top+Vector3.UP*0.25,0.19,RED,6,0.05)
	if capital: _flag(site+Vector3.UP*0.56,GOLD)
