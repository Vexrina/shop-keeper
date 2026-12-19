extends "res://scripts/common/model_preview.gd"
## The ledger shares the same actual 3D locations as the management view.
var location: int = 0
var zones: Array = []
var phase: int = 0

func _ready() -> void:
 custom_minimum_size = Vector2(0,210)
 scene_path = "res://assets/models3d/%s.glb" % ("map" if location == 4 else "lavka")
 super._ready()
