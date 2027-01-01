extends CharacterBody3D
## PUBG-style Player Controller: WASD, Sprint, Jump, Crouch, Prone, Lean (Q/E), FPP/TPP (V), ADS (RMB), Ballistics

signal died(killer_name: String, weapon_name: String)
signal stats_changed(info: Dictionary)
signal hit_confirmed(is_headshot: bool)

const BASE_SPEED := 5.8
const SPRINT_SPEED := 8.6
const CROUCH_SPEED := 3.4
const PRONE_SPEED := 1.8
const JUMP_VEL := 6.8
const GRAVITY := 18.0
const MOUSE_SENS := 0.0024

var alive: bool = true
var hp: float = 100.0
var boost: float = 0.0
var helm_lv: int = 1
var vest_lv: int = 1
var kills: int = 0
var headshots: int = 0
var damage_dealt: float = 0.0

var stance: String = "stand" # stand / crouch / prone
var tpp_mode: bool = true
var is_ads: bool = false
var lean: float = 0.0

var slots: Array[Dictionary] = []
var active_slot: int = 0
var fire_cd: float = 0.0
var reload_t: float = 0.0
var recoil_pitch: float = 0.0
var meds_firstaid: int = 2
var meds_drink: int = 2

var _main: Node = null
var _head_pivot: Node3D
var _spring_arm: SpringArm3D
var _cam: Camera3D
var _gun_mount: Node3D
var _yaw: float = 0.0
var _pitch: float = 0.0
var _col_shape: CapsuleShape3D
var _col_node: CollisionShape3D

func setup(main_ref: Node, spawn_pos: Vector3) -> void:
	_main = main_ref
	global_position = spawn_pos
	slots = [
		{"id": "m416", "mag": 30, "reserve": 120},
		{"id": "kar98k", "mag": 5, "reserve": 30},
		{"id": "p92", "mag": 15, "reserve": 45}
	]
	_build_rig()
	_refresh_weapon_model()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _build_rig() -> void:
	_col_node = CollisionShape3D.new()
	_col_shape = CapsuleShape3D.new()
	_col_shape.radius = 0.42
	_col_shape.height = 1.8
	_col_node.shape = _col_shape
	_col_node.position.y = 0.9
	add_child(_col_node)

	# Body visual (hidden in FPP)
	var body := MeshInstance3D.new()
	body.name = "BodyMesh"
	var bm := CapsuleMesh.new()
	bm.radius = 0.36
	bm.height = 1.68
	body.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.32, 0.24)
	mat.roughness = 0.8
	body.material_override = mat
	body.position.y = 0.88
	add_child(body)

	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 1.56, 0.0)
	add_child(_head_pivot)

	_spring_arm = SpringArm3D.new()
	_spring_arm.spring_length = 4.2
	_spring_arm.position = Vector3(0.55, 0.25, 0.0)
	_head_pivot.add_child(_spring_arm)

	_cam = Camera3D.new()
	_cam.fov = 74.0
	_cam.far = 420.0
	_cam.current = true
	_spring_arm.add_child(_cam)

	_gun_mount = Node3D.new()
	_gun_mount.position = Vector3(0.24, -0.22, -0.45)
	_cam.add_child(_gun_mount)

func _refresh_weapon_model() -> void:
	for c in _gun_mount.get_children():
		c.queue_free()
	var wid: String = slots[active_slot]["id"]
	var glb := DataLoader.try_load_glb(wid)
	if glb != null:
		_gun_mount.add_child(glb)
		return
	var gun := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.08, 0.11, 0.62 if wid != "p92" else 0.24)
	gun.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.16, 0.19)
	mat.metallic = 0.55
	mat.roughness = 0.42
	gun.material_override = mat
	_gun_mount.add_child(gun)

func _input(event: InputEvent) -> void:
	if not alive:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * MOUSE_SENS
		_pitch = clampf(_pitch - event.relative.y * MOUSE_SENS, -1.35, 1.35)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				var locked := Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if locked else Input.MOUSE_MODE_CAPTURED)
			KEY_V:
				tpp_mode = not tpp_mode
				var b := get_node_or_null("BodyMesh")
				if b: b.visible = tpp_mode
			KEY_C:
				stance = "stand" if stance == "crouch" else "crouch"
			KEY_Z:
				stance = "stand" if stance == "prone" else "prone"
			KEY_R:
				_start_reload()
			KEY_1:
				_switch_slot(0)
			KEY_2:
				_switch_slot(1)
			KEY_3:
				_switch_slot(2)
			KEY_H:
				_quick_heal()
			KEY_F:
				_main.try_pickup_loot(self)

func _switch_slot(idx: int) -> void:
	if idx >= 0 and idx < slots.size() and idx != active_slot:
		active_slot = idx
		reload_t = 0.0
		_refresh_weapon_model()

func _start_reload() -> void:
	var s := slots[active_slot]
	var w := DataLoader.get_weapon(s["id"])
	if reload_t > 0.0 or int(s["mag"]) >= int(w.get("mag", 30)) or int(s["reserve"]) <= 0:
		return
	reload_t = float(w.get("reload", 2.0))

func _quick_heal() -> void:
	if hp < 75.0 and meds_firstaid > 0:
		meds_firstaid -= 1
		hp = minf(100.0, maxf(hp, 75.0))
	elif meds_drink > 0:
		meds_drink -= 1
		boost = minf(100.0, boost + 40.0)

func _physics_process(delta: float) -> void:
	if not alive:
		return

	# Passive boost healing
	if boost > 0.0:
		hp = minf(100.0, hp + delta * 1.4)
		boost = maxf(0.0, boost - delta * 1.8)

	# Blue zone DPS
	var z_info: Dictionary = _main.get_zone_info()
	var dist_zone := Vector2(global_position.x - z_info["x"], global_position.z - z_info["z"]).length()
	if dist_zone > z_info["r"]:
		hp -= float(z_info["dps"]) * delta
		if hp <= 0.0:
			_die("Blue Zone", "ZONE")
			return

	# Lean peeking (Q / E)
	var tgt_lean := (1.0 if Input.is_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_key_pressed(KEY_Q) else 0.0)
	lean = lerpf(lean, tgt_lean, minf(1.0, delta * 10.0))

	# Smooth recoil recovery
	recoil_pitch = lerpf(recoil_pitch, 0.0, minf(1.0, delta * 9.0))
	rotation.y = _yaw
	_head_pivot.rotation.x = clampf(_pitch + recoil_pitch, -1.4, 1.4)
	_head_pivot.rotation.z = -lean * 0.14
	var target_h := 1.56 if stance == "stand" else (1.08 if stance == "crouch" else 0.56)
	_head_pivot.position.y = lerpf(_head_pivot.position.y, target_h, minf(1.0, delta * 10.0))
	_head_pivot.position.x = lerpf(_head_pivot.position.x, lean * 0.42, minf(1.0, delta * 10.0))

	# ADS & FPP/TPP camera
	is_ads = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
	var cur_w := DataLoader.get_weapon(slots[active_slot]["id"])
	var tgt_fov := float(cur_w.get("adsFov", 52.0)) if is_ads else 74.0
	_cam.fov = lerpf(_cam.fov, tgt_fov, minf(1.0, delta * 14.0))
	var want_len := 0.0 if (not tpp_mode or is_ads) else 4.2
	_spring_arm.spring_length = lerpf(_spring_arm.spring_length, want_len, minf(1.0, delta * 12.0))
	_spring_arm.position.x = lerpf(_spring_arm.position.x, 0.0 if (not tpp_mode or is_ads) else 0.55, minf(1.0, delta * 12.0))
	_gun_mount.visible = (not tpp_mode) or is_ads

	# Movement
	var inp := Vector2.ZERO
	if Input.is_key_pressed(KEY_W): inp.y -= 1.0
	if Input.is_key_pressed(KEY_S): inp.y += 1.0
	if Input.is_key_pressed(KEY_A): inp.x -= 1.0
	if Input.is_key_pressed(KEY_D): inp.x += 1.0
	if inp.length_squared() > 0.0:
		inp = inp.normalized()

	var spd := BASE_SPEED
	if stance == "crouch": spd = CROUCH_SPEED
	elif stance == "prone": spd = PRONE_SPEED
	elif Input.is_key_pressed(KEY_SHIFT) and inp.y < 0.0 and not is_ads: spd = SPRINT_SPEED

	var move_vec := (global_transform.basis * Vector3(inp.x, 0.0, inp.y)) * spd
	velocity.x = lerpf(velocity.x, move_vec.x, minf(1.0, delta * 14.0))
	velocity.z = lerpf(velocity.z, move_vec.z, minf(1.0, delta * 14.0))

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_key_pressed(KEY_SPACE) and stance == "stand":
		velocity.y = JUMP_VEL
	else:
		velocity.y = 0.0

	move_and_slide()
	var gy := DataLoader.sample_height(global_position.x, global_position.z)
	if global_position.y < gy:
		global_position.y = gy

	# Reload & firing
	fire_cd = maxf(0.0, fire_cd - delta)
	if reload_t > 0.0:
		reload_t -= delta
		if reload_t <= 0.0:
			var s := slots[active_slot]
			var need := int(cur_w.get("mag", 30)) - int(s["mag"])
			var take := mini(need, int(s["reserve"]))
			s["mag"] = int(s["mag"]) + take
			s["reserve"] = int(s["reserve"]) - take

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if fire_cd <= 0.0 and reload_t <= 0.0:
			_try_fire(cur_w)

	stats_changed.emit({
		"hp": hp, "boost": boost, "helm": helm_lv, "vest": vest_lv,
		"weapon": cur_w.get("name", "P92"), "mag": slots[active_slot]["mag"],
		"reserve": slots[active_slot]["reserve"], "reloading": reload_t > 0.0,
		"yaw": _yaw, "cam_mode": "TPP" if tpp_mode else "FPP",
		"kills": kills, "pos": global_position,
		"meds_fa": meds_firstaid, "meds_dr": meds_drink,
		"prompt": _main.get_loot_prompt(self),
		"in_zone": dist_zone > z_info["r"]
	})

func _try_fire(w: Dictionary) -> void:
	var s := slots[active_slot]
	if int(s["mag"]) <= 0:
		_start_reload()
		return
	s["mag"] = int(s["mag"]) - 1
	fire_cd = float(w.get("rate", 0.12))

	var aim_dir := -_cam.global_transform.basis.z
	var spread := float(w.get("spreadAds" if is_ads else "spreadHip", 0.015))
	var pellets := int(w.get("pellets", 1))
	for _i in pellets:
		var d := (aim_dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		_main.spawn_bullet(_cam.global_position + aim_dir * 0.65, d, w, self, "Survivor", func(is_hs: bool):
			hit_confirmed.emit(is_hs)
		)

	recoil_pitch += float(w.get("recoilP", 0.018)) * (0.65 if stance != "stand" else 1.0)
	_gun_mount.position.z = -0.37
	var tw := get_tree().create_tween()
	tw.tween_property(_gun_mount, "position:z", -0.45, 0.08)

func take_damage(base_dmg: float, is_headshot: bool, attacker: String, weapon_name: String, dist: float, max_range: float, hs_mult: float) -> void:
	if not alive:
		return
	var raw := base_dmg * hs_mult if is_headshot else base_dmg
	var falloff := 1.0 if dist <= max_range * 0.45 else maxf(0.58, 1.0 - ((dist - max_range * 0.45) / (max_range * 1.4)))
	var armor_lv := helm_lv if is_headshot else vest_lv
	hp -= raw * falloff * (1.0 - DataLoader.get_armor_reduce(armor_lv))
	if hp <= 0.0:
		_die(attacker, weapon_name)

func _die(killer: String, weapon_name: String) -> void:
	alive = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	died.emit(killer, weapon_name)
