class_name CameraController
extends Node3D
## Third-person orbit camera with collision avoidance (SpringArm3D), an
## over-the-shoulder aim mode and a vehicle chase mode that auto-recentres.

var target: Node3D
var yaw := 0.0
var pitch := -0.25
var arm: SpringArm3D
var cam: Camera3D
var mode := "foot"            # foot, aim, vehicle, cover, fixed
var dist := 3.6
var shake := 0.0
var _idle_look := 0.0
var _fov := 70.0
var look_behind := false
var _pos := Vector3.ZERO
var free_cam := false

func _ready() -> void:
	name = "CameraRig"
	arm = SpringArm3D.new()
	arm.collision_mask = CityPhysics.L_WORLD
	arm.margin = 0.25
	arm.spring_length = dist
	var sh := SphereShape3D.new()
	sh.radius = 0.25
	arm.shape = sh
	add_child(arm)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = 2200.0
	cam.near = 0.08
	arm.add_child(cam)
	cam.current = true
	Game.camera_rig = self

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens: float = Game.settings.mouse_sensitivity * 0.01
		if mode == "aim":
			sens *= 0.6
		yaw -= event.relative.x * sens
		pitch -= event.relative.y * sens * (-1.0 if Game.settings.invert_y else 1.0)
		pitch = clampf(pitch, -1.35, 0.9)
		_idle_look = 0.0

func add_shake(a: float) -> void:
	shake = minf(1.0, shake + a)

func _physics_process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	# controller look
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look.length() > 0.1:
		yaw -= look.x * delta * 2.6
		pitch = clampf(pitch - look.y * delta * 1.8 * (-1.0 if Game.settings.invert_y else 1.0), -1.35, 0.9)
		_idle_look = 0.0
	_idle_look += delta
	var focus := target.global_position
	var want_dist := 3.6
	var offset := Vector3(0.45, 1.55, 0)
	var want_fov := 70.0
	match mode:
		"foot":
			want_dist = 3.4
		"aim":
			want_dist = 1.55
			offset = Vector3(0.62, 1.6, 0)
			want_fov = 55.0
		"cover":
			want_dist = 2.6
			offset = Vector3(0.7, 1.1, 0)
		"vehicle":
			var v = target
			var l: float = v.data.length if "data" in v and v.data else 4.0
			want_dist = clampf(l * 1.25 + 2.4, 5.0, 16.0)
			offset = Vector3(0, clampf(l * 0.35 + 1.0, 1.6, 4.5), 0)
			var spd: float = v.linear_velocity.length() if v is RigidBody3D else 0.0
			want_fov = 70.0 + clampf(spd / 50.0, 0.0, 1.0) * 14.0
			# auto recentre behind the direction of travel
			if _idle_look > 1.2 and spd > 3.0:
				var fwd: Vector3 = v.global_basis.z
				var vel_dir: Vector3 = v.linear_velocity.normalized()
				var dir := fwd if v.linear_velocity.dot(fwd) > -1.0 else vel_dir
				var target_yaw := atan2(dir.x, dir.z) + PI
				yaw = lerp_angle(yaw, target_yaw, delta * 2.2)
				pitch = lerpf(pitch, -0.22, delta * 1.5)
	dist = lerpf(dist, want_dist, delta * 6.0)
	arm.spring_length = dist
	_fov = lerpf(_fov, want_fov, delta * 5.0)
	cam.fov = _fov
	var y := yaw + (PI if look_behind else 0.0)
	var basis := Basis(Vector3.UP, y)
	var desired := focus + basis * Vector3(offset.x, offset.y, 0)
	if mode == "vehicle":
		_pos = _pos.lerp(desired, clampf(delta * 12.0, 0, 1)) if _pos != Vector3.ZERO else desired
	else:
		_pos = desired
	global_position = _pos
	rotation = Vector3(0, y, 0)
	arm.rotation = Vector3(pitch, 0, 0)
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 1.8)
		cam.h_offset = Game.rng.randf_range(-1, 1) * shake * 0.15
		cam.v_offset = Game.rng.randf_range(-1, 1) * shake * 0.15
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0
	# arm points backwards along +Z of the rig
	arm.position = Vector3.ZERO

func forward_flat() -> Vector3:
	var f := -Basis(Vector3.UP, yaw).z
	return Vector3(f.x, 0, f.z).normalized()

func aim_ray(length: float = 200.0) -> Array:
	var vp := get_viewport()
	var center := vp.get_visible_rect().size * 0.5
	var from := cam.project_ray_origin(center)
	var dir := cam.project_ray_normal(center)
	return [from, from + dir * length]
