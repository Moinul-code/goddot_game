extends Node3D
## Main ERANGEL-3D game controller: builds terrain/world from godot/data/*.json, spawns Player + 23 Bots + Blue Zone

const BulletScript := preload("res://scripts/Bullet.gd")
const BotScript := preload("res://scripts/Bot.gd")
const PlayerScript := preload("res://scripts/Player.gd")
const HUDScript := preload("res://scripts/HUD.gd")

var _player: CharacterBody3D
var _hud: CanvasLayer
var _bots: Array[CharacterBody3D] = []
var _loot_nodes: Array[Dictionary] = []
var _zone_wall: MeshInstance3D

var _zone_x: float = 0.0
var _zone_z: float = 0.0
var _zone_r: float = 148.0
var _zone_phase: int = 1
var _zone_timer: float = 22.0
var _zone_dps: float = 1.6
var _game_over: bool = false

func _ready() -> void:
	_build_terrain()
	_build_water()
	_build_world_geometry()
	_build_loot()
	_build_blue_zone()

	_hud = HUDScript.new()
	_hud.restart_requested.connect(func(): get_tree().reload_current_scene())
	add_child(_hud)

	# Spawn player near Pochinki center
	var py := DataLoader.sample_height(0.0, 14.0) + 1.2
	_player = PlayerScript.new()
	add_child(_player)
	_player.setup(self, Vector3(0.0, py, 14.0))
	_player.stats_changed.connect(func(s): _hud.update_stats(s, _get_alive_count(), get_zone_info()))
	_player.hit_confirmed.connect(func(is_hs): _hud.flash_hitmarker(is_hs))
	_player.died.connect(func(killer, w_name):
		_game_over = true
		_hud.push_kill("%s eliminated you (%s)" % [killer, w_name])
		_hud.show_end("ELIMINATED (#%d / 24)" % (_get_alive_count() + 1))
	)

	# Spawn 23 autonomous bots across Erangel
	var rng := RandomNumberGenerator.new()
	rng.seed = 2027
	for i in 23:
		var ang := (float(i) / 23.0) * TAU + rng.randf_range(-0.15, 0.15)
		var rad := rng.randf_range(28.0, 118.0)
		var bx := cos(ang) * rad
		var bz := sin(ang) * rad
		var by := DataLoader.sample_height(bx, bz) + 0.6
		var bot := BotScript.new()
		add_child(bot)
		bot.setup(self, "Bot_%02d" % (i + 1), Vector3(bx, by, bz), 1000 + i)
		bot.eliminated.connect(_on_bot_eliminated)
		_bots.append(bot)

func _build_terrain() -> void:
	var hm: Dictionary = DataLoader.heightmap
	var seg := int(hm.get("segments", 128))
	var wsize := float(hm.get("worldSize", 320.0))
	var whalf := float(hm.get("worldHalf", 160.0))
	var water_y := float(hm.get("waterLevel", -1.35))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for iz in seg:
		for ix in seg:
			var x0 := -whalf + (float(ix) / seg) * wsize
			var z0 := -whalf + (float(iz) / seg) * wsize
			var x1 := -whalf + (float(ix + 1) / seg) * wsize
			var z1 := -whalf + (float(iz + 1) / seg) * wsize
			var pts := [
				Vector3(x0, DataLoader.sample_height(x0, z0), z0),
				Vector3(x1, DataLoader.sample_height(x1, z0), z0),
				Vector3(x0, DataLoader.sample_height(x0, z1), z1),
				Vector3(x1, DataLoader.sample_height(x1, z1), z1)
			]
			for p in [pts[0], pts[2], pts[1], pts[1], pts[2], pts[3]]:
				st.set_color(_biome_color(p, water_y))
				st.add_vertex(p)

	st.generate_normals()
	var arr_mesh := st.commit()

	var mi := MeshInstance3D.new()
	mi.mesh = arr_mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mi.material_override = mat
	add_child(mi)

	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(arr_mesh.get_faces())
	col.shape = shape
	body.add_child(col)
	add_child(body)

func _biome_color(p: Vector3, water_y: float) -> Color:
	var road := DataLoader.sample_road(p.x, p.z)
	if road > 0.16 and p.y > water_y + 0.35:
		return Color(0.54, 0.49, 0.41).lerp(Color(0.42, 0.39, 0.34), road * 0.5)
	if p.y < water_y + 0.85:
		return Color(0.76, 0.70, 0.51) # coastal sand
	if p.y > 8.2:
		return Color(0.42, 0.44, 0.40) # rocky ridge
	var n := sin(p.x * 0.07) * cos(p.z * 0.07) * 0.5 + 0.5
	return Color(0.30, 0.39, 0.19).lerp(Color(0.43, 0.49, 0.25), n)

func _build_water() -> void:
	var w := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(700, 700)
	w.mesh = pm
	w.position.y = float(DataLoader.heightmap.get("waterLevel", -1.35))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.36, 0.50, 0.78)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.22
	mat.metallic = 0.15
	w.material_override = mat
	add_child(w)

func _build_world_geometry() -> void:
	var world: Dictionary = DataLoader.world
	var mat_map := {
		"wallPlaster": _std_mat(Color(0.84, 0.79, 0.70), 0.92),
		"wallBrick": _std_mat(Color(0.61, 0.35, 0.27), 0.90),
		"wallConcrete": _std_mat(Color(0.56, 0.58, 0.60), 0.88),
		"wallWood": _std_mat(Color(0.52, 0.38, 0.24), 0.92),
		"foundation": _std_mat(Color(0.36, 0.35, 0.34), 0.96),
		"floorWood": _std_mat(Color(0.43, 0.31, 0.20), 0.88),
		"roofRed": _std_mat(Color(0.48, 0.20, 0.16), 0.82),
		"roofSlate": _std_mat(Color(0.25, 0.28, 0.31), 0.80),
		"roofFlat": _std_mat(Color(0.41, 0.44, 0.46), 0.88),
		"crateWood": _std_mat(Color(0.55, 0.40, 0.26), 0.86),
		"sandbag": _std_mat(Color(0.66, 0.58, 0.43), 0.96),
		"concrete": _std_mat(Color(0.53, 0.55, 0.57), 0.88),
	}

	# Optional map.glb overlay
	var map_glb := DataLoader.try_load_glb("map")
	if map_glb != null:
		add_child(map_glb)

	# 1. Buildings + StaticBody3D colliders
	var env_body := StaticBody3D.new()
	add_child(env_body)
	for b in world.get("buildings", []):
		for v in b.get("visuals", []):
			if v.get("type") == "box":
				var pos := Vector3(float(v["x"]), float(v["y"]), float(v["z"]))
				var sz := Vector3(float(v["w"]), float(v["h"]), float(v["d"]))
				_add_box_mesh(pos, sz, mat_map.get(v.get("mat", "wallPlaster"), mat_map["wallPlaster"]), env_body)
			elif v.get("type") == "roof":
				var rpos := Vector3(float(v["x"]), float(v["y"]) + float(v["h"]) * 0.5, float(v["z"]))
				var rsz := Vector3(float(v["w"]), float(v["h"]), float(v["d"]))
				_add_box_mesh(rpos, rsz, mat_map.get(v.get("mat", "roofFlat"), mat_map["roofFlat"]), env_body)

	# 2. Shipping containers
	var cont_colors := {"blue": Color(0.15, 0.35, 0.54), "red": Color(0.55, 0.18, 0.16), "green": Color(0.18, 0.41, 0.27)}
	for c in world.get("containers", []):
		var sz := Vector3(float(c["w"]), float(c["h"]), float(c["d"]))
		var pos := Vector3(float(c["x"]), float(c["y"]) + sz.y * 0.5, float(c["z"]))
		_add_box_mesh(pos, sz, _std_mat(cont_colors.get(c.get("color", "blue"), cont_colors["blue"]), 0.55, 0.35), env_body)

	# 3. Cover props
	for p in world.get("props", []):
		var sz := Vector3(float(p["w"]), float(p["h"]), float(p["d"]))
		var pos := Vector3(float(p["x"]), float(p["y"]) + sz.y * 0.5, float(p["z"]))
		_add_box_mesh(pos, sz, mat_map.get(p.get("mat", "concrete"), mat_map["concrete"]), env_body)

	# 4. Rocks (MultiMeshInstance3D — 1 draw call!)
	var rocks: Array = world.get("rocks", [])
	if not rocks.is_empty():
		var r_mm := MultiMesh.new()
		r_mm.transform_format = MultiMesh.TRANSFORM_3D
		r_mm.instance_count = rocks.size()
		var r_mesh := SphereMesh.new()
		r_mesh.radial_segments = 7
		r_mesh.rings = 4
		r_mm.mesh = r_mesh
		for i in rocks.size():
			var r: Dictionary = rocks[i]
			var b := Basis().rotated(Vector3.UP, float(r["rot"])).scaled(Vector3(float(r["r"]), float(r["h"]) * 0.72, float(r["r"]) * 0.9))
			r_mm.set_instance_transform(i, Transform3D(b, Vector3(float(r["x"]), float(r["y"]) + float(r["h"]) * 0.32, float(r["z"]))))
		var r_inst := MultiMeshInstance3D.new()
		r_inst.multimesh = r_mm
		r_inst.material_override = _std_mat(Color(0.44, 0.45, 0.46), 0.95)
		add_child(r_inst)

	# 5. Trees (MultiMeshInstance3D — 2 draw calls total!)
	var trees: Array = world.get("trees", [])
	if not trees.is_empty():
		var trunk_mm := MultiMesh.new()
		trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
		trunk_mm.instance_count = trees.size()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.18; tm.bottom_radius = 0.30; tm.height = 3.6; tm.radial_segments = 6
		trunk_mm.mesh = tm

		var crown_mm := MultiMesh.new()
		crown_mm.transform_format = MultiMesh.TRANSFORM_3D
		crown_mm.instance_count = trees.size()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0; cm.bottom_radius = 2.0; cm.height = 4.6; cm.radial_segments = 7
		crown_mm.mesh = cm

		for i in trees.size():
			var t: Dictionary = trees[i]
			var sc := float(t.get("scale", 1.0))
			var pos := Vector3(float(t["x"]), float(t["y"]), float(t["z"]))
			var tb := Basis().rotated(Vector3.UP, float(t["rot"])).scaled(Vector3.ONE * sc)
			trunk_mm.set_instance_transform(i, Transform3D(tb, pos + Vector3(0, 1.8 * sc, 0)))
			crown_mm.set_instance_transform(i, Transform3D(tb, pos + Vector3(0, 4.6 * sc, 0)))

		var t_inst := MultiMeshInstance3D.new()
		t_inst.multimesh = trunk_mm
		t_inst.material_override = _std_mat(Color(0.35, 0.25, 0.16), 0.96)
		add_child(t_inst)

		var c_inst := MultiMeshInstance3D.new()
		c_inst.multimesh = crown_mm
		c_inst.material_override = _std_mat(Color(0.18, 0.31, 0.18), 0.90)
		add_child(c_inst)

func _add_box_mesh(pos: Vector3, sz: Vector3, mat: Material, parent_body: StaticBody3D) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)

	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	col.shape = sh
	col.position = pos
	parent_body.add_child(col)

func _std_mat(col: Color, rough: float = 0.85, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _build_loot() -> void:
	var spawns: Array = DataLoader.world.get("lootSpawns", [])
	var pool := ["m416", "akm", "kar98k", "awm", "ump45", "medkit", "vest3"]
	for i in spawns.size():
		var sp: Dictionary = spawns[i]
		var kind: String = pool[i % pool.size()]
		var node := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.45, 0.25, 0.45)
		node.mesh = b
		node.material_override = _std_mat(Color(0.95, 0.68, 0.1) if kind == "awm" else Color(0.2, 0.82, 0.45), 0.4, 0.3)
		node.position = Vector3(float(sp["x"]), float(sp["y"]) + 0.3, float(sp["z"]))
		add_child(node)
		_loot_nodes.append({"node": node, "kind": kind})

func _build_blue_zone() -> void:
	_zone_wall = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0; cyl.bottom_radius = 1.0; cyl.height = 90.0; cyl.radial_segments = 48
	_zone_wall.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.55, 1.0, 0.22)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_zone_wall.material_override = mat
	_zone_wall.position = Vector3(0, 40, 0)
	_zone_wall.scale = Vector3(_zone_r, 1.0, _zone_r)
	add_child(_zone_wall)

func _process(delta: float) -> void:
	if _game_over:
		return
	var phases: Array = DataLoader.weapons_data.get("zonePhases", [])
	if _zone_phase <= phases.size():
		var ph: Dictionary = phases[_zone_phase - 1]
		_zone_dps = float(ph.get("dps", 2.0))
		var target_r := float(ph.get("targetR", 2.0))
		_zone_timer -= delta
		if _zone_timer <= 0.0:
			_zone_r = move_toward(_zone_r, target_r, float(ph.get("speed", 3.5)) * delta)
			if absf(_zone_r - target_r) < 0.2 and _zone_phase < phases.size():
				_zone_phase += 1
				_zone_timer = float(phases[_zone_phase - 1].get("wait", 16.0))
		_zone_wall.scale = Vector3(_zone_r, 1.0, _zone_r)

func get_zone_info() -> Dictionary:
	return {"x": _zone_x, "z": _zone_z, "r": _zone_r, "phase": _zone_phase, "dps": _zone_dps}

func _get_alive_count() -> int:
	var c := 1 if (_player != null and _player.alive) else 0
	for b in _bots:
		if is_instance_valid(b) and b.alive:
			c += 1
	return c

func _on_bot_eliminated(b_name: String, killer: String, w_name: String, is_hs: bool) -> void:
	_hud.push_kill("%s [%s%s] %s" % [killer, "HS " if is_hs else "", w_name, b_name])
	if killer == "Survivor" and _player != null:
		_player.kills += 1
		if is_hs:
			_player.headshots += 1
	if _get_alive_count() == 1 and _player != null and _player.alive:
		_game_over = true
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_hud.show_end("WINNER WINNER CHICKEN DINNER!")

func find_closest_enemy(seeker: Node3D, max_dist: float) -> Node3D:
	var best: Node3D = null
	var best_d := max_dist
	if _player != null and _player.alive and seeker != _player:
		var pd := seeker.global_position.distance_to(_player.global_position)
		if pd < best_d:
			best_d = pd
			best = _player
	for b in _bots:
		if not is_instance_valid(b) or not b.alive or b == seeker:
			continue
		var d := seeker.global_position.distance_to(b.global_position)
		if d < best_d:
			best_d = d
			best = b
	return best

func spawn_bullet(origin: Vector3, dir: Vector3, w_data: Dictionary, owner_node: Node, owner_label: String, on_hit: Callable = Callable()) -> void:
	var bullet := BulletScript.new()
	add_child(bullet)
	bullet.setup(
		origin, dir,
		float(w_data.get("speed", 180.0)),
		float(w_data.get("drop", 5.0)),
		float(w_data.get("dmg", 40.0)),
		float(w_data.get("hsMult", 2.0)),
		float(w_data.get("range", 200.0)),
		str(w_data.get("name", "M416")),
		owner_node, owner_label, on_hit
	)

func get_loot_prompt(p: Node3D) -> String:
	for it in _loot_nodes:
		var n: Node3D = it["node"]
		if is_instance_valid(n) and p.global_position.distance_to(n.global_position) < 3.0:
			return "[F] Pick up %s" % str(it["kind"]).to_upper()
	return ""

func try_pickup_loot(p: CharacterBody3D) -> void:
	for i in range(_loot_nodes.size() - 1, -1, -1):
		var it: Dictionary = _loot_nodes[i]
		var n: Node3D = it["node"]
		if is_instance_valid(n) and p.global_position.distance_to(n.global_position) < 3.0:
			var k: String = it["kind"]
			if k == "medkit":
				p.meds_firstaid += 2
			elif k == "vest3":
				p.vest_lv = 3
				p.helm_lv = 3
			else:
				var w := DataLoader.get_weapon(k)
				p.slots[0] = {"id": k, "mag": int(w.get("mag", 30)), "reserve": int(w.get("mag", 30)) * 3}
				p._switch_slot(0)
				p._refresh_weapon_model()
			n.queue_free()
			_loot_nodes.remove_at(i)
			return
