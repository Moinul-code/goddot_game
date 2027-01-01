extends Node3D
## True ballistic projectile with velocity, gravity drop, and swept raycast hit registration

var velocity: Vector3 = Vector3.ZERO
var gravity: float = 5.0
var damage: float = 41.0
var hs_mult: float = 2.35
var range_limit: float = 200.0
var weapon_name: String = "M416"
var shooter: Node = null
var shooter_name: String = "Survivor"

var _traveled: float = 0.0
var _life: float = 2.2
var _hit_callback: Callable = Callable()

func setup(origin: Vector3, dir: Vector3, speed: float, drop: float, dmg: float, hs: float, max_range: float, w_name: String, owner_node: Node, owner_label: String, on_hit: Callable) -> void:
	global_position = origin
	velocity = dir.normalized() * speed
	gravity = drop
	damage = dmg
	hs_mult = hs
	range_limit = max_range
	weapon_name = w_name
	shooter = owner_node
	shooter_name = owner_label
	_hit_callback = on_hit

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.035, 0.035, 1.4)
	mesh_inst.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.92, 0.55)
	mesh_inst.material_override = mat
	add_child(mesh_inst)
	look_at(global_position + velocity, Vector3.UP)

func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0 or _traveled >= range_limit:
		queue_free()
		return

	var prev_pos := global_position
	velocity.y -= gravity * delta
	var next_pos := prev_pos + velocity * delta
	_traveled += prev_pos.distance_to(next_pos)

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(prev_pos, next_pos)
	if shooter is CollisionObject3D:
		query.exclude = [shooter.get_rid()]
	var hit := space.intersect_ray(query)

	if not hit.is_empty():
		var col: Node = hit["collider"]
		var hit_pos: Vector3 = hit["position"]
		if col.has_method("take_damage"):
			var is_head := false
			if col is CharacterBody3D:
				is_head = (hit_pos.y - col.global_position.y) >= 1.48
			col.take_damage(damage, is_head, shooter_name, weapon_name, _traveled, range_limit, hs_mult)
			if _hit_callback.is_valid():
				_hit_callback.call(is_head)
		_spawn_spark(hit_pos, col.has_method("take_damage"))
		queue_free()
		return

	global_position = next_pos
	if velocity.length_squared() > 0.1:
		look_at(global_position + velocity, Vector3.UP)

func _spawn_spark(pos: Vector3, is_flesh: bool) -> void:
	var spark := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.12 if is_flesh else 0.09
	s.height = s.radius * 2.0
	spark.mesh = s
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.75, 0.1, 0.1) if is_flesh else Color(0.95, 0.82, 0.55)
	spark.material_override = mat
	get_parent().add_child(spark)
	spark.global_position = pos
	var tw := get_tree().create_tween()
	tw.tween_property(spark, "scale", Vector3.ZERO, 0.18)
	tw.tween_callback(spark.queue_free)
