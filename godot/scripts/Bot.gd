extends CharacterBody3D
## Autonomous AI combatant with safe-zone rotation, patrolling, cover awareness & ballistic combat

signal eliminated(bot_name: String, killer_name: String, weapon_name: String, is_headshot: bool)

var bot_name: String = "Bot"
var hp: float = 100.0
var helm_lv: int = 1
var vest_lv: int = 1
var alive: bool = true
var weapon_id: String = "m416"
var weapon_data: Dictionary = {}

var _main: Node = null
var _goal: Vector3 = Vector3.ZERO
var _repath_t: float = 0.0
var _shot_t: float = 1.5
var _skill: float = 0.45
var _rng := RandomNumberGenerator.new()

func setup(main_ref: Node, label: String, spawn_pos: Vector3, seed_val: int) -> void:
	_main = main_ref
	bot_name = label
	global_position = spawn_pos
	_rng.seed = seed_val
	_skill = _rng.randf_range(0.28, 0.68)
	helm_lv = _rng.randi_range(0, 2)
	vest_lv = _rng.randi_range(0, 2)
	var pool := ["p92", "ump45", "vector", "m416", "akm", "scarl"]
	weapon_id = pool[_rng.randi() % pool.size()]
	weapon_data = DataLoader.get_weapon(weapon_id)
	_build_visual()
	_pick_new_goal()

func _build_visual() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)

	var glb := DataLoader.try_load_glb("soldier")
	if glb != null:
		add_child(glb)
		return

	# Clean tactical silhouette fallback
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.28, 0.34, 0.26).lerp(Color(0.36, 0.29, 0.24), _rng.randf())
	body_mat.roughness = 0.85

	var torso := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(0.56, 0.72, 0.32)
	torso.mesh = tb
	torso.material_override = body_mat
	torso.position.y = 1.12
	add_child(torso)

	var legs := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.46, 0.76, 0.28)
	legs.mesh = lb
	legs.material_override = body_mat
	legs.position.y = 0.38
	add_child(legs)

	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.2
	hs.height = 0.4
	head.mesh = hs
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.78, 0.64, 0.52)
	head.material_override = hmat
	head.position.y = 1.66
	add_child(head)

	if helm_lv > 0:
		var helm := MeshInstance3D.new()
		var hm := SphereMesh.new()
		hm.radius = 0.22
		hm.height = 0.26
		helm.mesh = hm
		var hm_mat := StandardMaterial3D.new()
		hm_mat.albedo_color = Color(0.18, 0.21, 0.19) if helm_lv == 1 else Color(0.32, 0.36, 0.29)
		helm.material_override = hm_mat
		helm.position.y = 1.72
		add_child(helm)

func _pick_new_goal() -> void:
	var z_info: Dictionary = _main.get_zone_info()
	var zx: float = z_info.get("x", 0.0)
	var zz: float = z_info.get("z", 0.0)
	var zr: float = maxf(8.0, float(z_info.get("r", 90.0)) * 0.8)
	var ang := _rng.randf() * TAU
	var rad := _rng.randf() * zr
	var gx := clampf(zx + cos(ang) * rad, -145.0, 145.0)
	var gz := clampf(zz + sin(ang) * rad, -145.0, 145.0)
	_goal = Vector3(gx, DataLoader.sample_height(gx, gz), gz)
	_repath_t = _rng.randf_range(4.0, 9.0)

func _physics_process(delta: float) -> void:
	if not alive or _main == null:
		return

	# Blue zone damage
	var z_info: Dictionary = _main.get_zone_info()
	var dist_zone := Vector2(global_position.x - z_info["x"], global_position.z - z_info["z"]).length()
	if dist_zone > z_info["r"]:
		hp -= float(z_info["dps"]) * delta
		if hp <= 0.0:
			_die("Blue Zone", "ZONE", false)
			return

	_repath_t -= delta
	if _repath_t <= 0.0 or global_position.distance_to(_goal) < 4.0:
		_pick_new_goal()

	# Find nearest visible enemy within 65m
	var target: Node3D = _main.find_closest_enemy(self, 65.0)
	var move_dir := Vector3(_goal.x - global_position.x, 0.0, _goal.z - global_position.z)

	if target != null:
		var to_t := target.global_position - global_position
		var dist := to_t.length()
		var yaw := atan2(-to_t.x, -to_t.z)
		rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, delta * 8.0))
		if dist < 24.0:
			move_dir = Vector3(-to_t.z, 0.0, to_t.x) # strafe

		_shot_t -= delta
		if _shot_t <= 0.0:
			_shot_t = maxf(0.28, float(weapon_data.get("rate", 0.14)) * _rng.randf_range(2.6, 4.8))
			var spread := (1.0 - _skill) * 0.14
			var aim_dir := (target.global_position + Vector3(0, 1.25, 0) - (global_position + Vector3(0, 1.45, 0))).normalized()
			aim_dir += Vector3(_rng.randf_range(-spread, spread), _rng.randf_range(-spread * 0.6, spread * 0.6), _rng.randf_range(-spread, spread))
			_main.spawn_bullet(global_position + Vector3(0, 1.45, 0), aim_dir.normalized(), weapon_data, self, bot_name)
	elif move_dir.length_squared() > 0.25:
		rotation.y = lerp_angle(rotation.y, atan2(-move_dir.x, -move_dir.z), minf(1.0, delta * 6.0))

	if move_dir.length_squared() > 0.1:
		var n := move_dir.normalized()
		var speed := 4.4 if dist_zone > z_info["r"] else 3.4
		velocity.x = n.x * speed
		velocity.z = n.z * speed
	else:
		velocity.x = 0.0
		velocity.z = 0.0

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0

	move_and_slide()
	var gy := DataLoader.sample_height(global_position.x, global_position.z)
	if global_position.y < gy:
		global_position.y = gy

func take_damage(base_dmg: float, is_headshot: bool, attacker: String, weapon_name: String, dist: float, max_range: float, hs_mult: float) -> void:
	if not alive:
		return
	var raw := base_dmg * hs_mult if is_headshot else base_dmg
	var falloff := 1.0 if dist <= max_range * 0.45 else maxf(0.58, 1.0 - ((dist - max_range * 0.45) / (max_range * 1.4)))
	var armor_lv := helm_lv if is_headshot else vest_lv
	var final_dmg := raw * falloff * (1.0 - DataLoader.get_armor_reduce(armor_lv))
	hp -= final_dmg
	if hp <= 0.0:
		_die(attacker, weapon_name, is_headshot)

func _die(killer: String, weapon_name: String, is_headshot: bool) -> void:
	alive = false
	eliminated.emit(bot_name, killer, weapon_name, is_headshot)
	queue_free()
