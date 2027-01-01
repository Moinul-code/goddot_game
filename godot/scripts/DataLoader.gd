extends Node
## Autoload singleton that loads exported JSON data from res://data/

var heightmap: Dictionary = {}
var world: Dictionary = {}
var weapons_data: Dictionary = {}

var _seg: int = 128
var _world_size: float = 320.0
var _world_half: float = 160.0
var _heights: PackedFloat32Array = PackedFloat32Array()
var _roads: PackedFloat32Array = PackedFloat32Array()

func _ready() -> void:
	heightmap = _load_json("res://data/heightmap.json")
	world = _load_json("res://data/world.json")
	weapons_data = _load_json("res://data/weapons.json")

	_seg = int(heightmap.get("segments", 128))
	_world_size = float(heightmap.get("worldSize", 320.0))
	_world_half = float(heightmap.get("worldHalf", 160.0))

	var raw_h: Array = heightmap.get("heights", [])
	_heights.resize(raw_h.size())
	for i in raw_h.size():
		_heights[i] = float(raw_h[i])

	var raw_r: Array = heightmap.get("roads", [])
	_roads.resize(raw_r.size())
	for i in raw_r.size():
		_roads[i] = float(raw_r[i])

func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("DataLoader: Failed to open %s" % path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}

func sample_height(x: float, z: float) -> float:
	if _heights.is_empty():
		return 0.0
	var fx := clampf(((x + _world_half) / _world_size) * _seg, 0.0, float(_seg - 1))
	var fz := clampf(((z + _world_half) / _world_size) * _seg, 0.0, float(_seg - 1))
	var ix := int(floor(fx))
	var iz := int(floor(fz))
	var tx := fx - ix
	var tz := fz - iz
	var row := _seg + 1
	var h00 := _heights[iz * row + ix]
	var h10 := _heights[iz * row + ix + 1]
	var h01 := _heights[(iz + 1) * row + ix]
	var h11 := _heights[(iz + 1) * row + ix + 1]
	var hx0 := lerpf(h00, h10, tx)
	var hx1 := lerpf(h01, h11, tx)
	return lerpf(hx0, hx1, tz)

func sample_road(x: float, z: float) -> float:
	if _roads.is_empty():
		return 0.0
	var ix := clampi(int(round(((x + _world_half) / _world_size) * _seg)), 0, _seg)
	var iz := clampi(int(round(((z + _world_half) / _world_size) * _seg)), 0, _seg)
	return _roads[iz * (_seg + 1) + ix]

func get_weapon(weapon_id: String) -> Dictionary:
	var w_map: Dictionary = weapons_data.get("weapons", {})
	return w_map.get(weapon_id, w_map.get("p92", {}))

func get_armor_reduce(level: int) -> float:
	var arr: Array = weapons_data.get("armorReduce", [0.0, 0.30, 0.40, 0.55])
	return float(arr[clampi(level, 0, arr.size() - 1)])

func try_load_glb(slot_name: String) -> Node3D:
	var p := "res://assets/%s.glb" % slot_name
	if ResourceLoader.exists(p):
		var res := ResourceLoader.load(p)
		if res is PackedScene:
			return res.instantiate() as Node3D
	return null
