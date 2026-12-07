extends Node3D
## eilla's first-person, two-hand physics locomotion.
## Ported from the supplied GorillaLocomotion Player.cs / Gorilla Rig prefab.
## No visible player body, arms, hands, or avatar meshes are created.

const PLATFORM_SIZE := 30.0
const PLATFORM_HALF := PLATFORM_SIZE * 0.5
const PLATFORM_TOP := 0.0

# Values taken from the supplied Gorilla Rig prefab.
const VELOCITY_HISTORY_SIZE := 8
const MAX_ARM_LENGTH := 1.5
const UNSTICK_DISTANCE := 1.0
const VELOCITY_LIMIT := 0.4
const MAX_JUMP_SPEED := 6.5
const JUMP_MULTIPLIER := 1.1
const HAND_RADIUS := 0.05
const HEAD_RADIUS := 0.15
const DEFAULT_SLIDE_FACTOR := 0.03
const DEFAULT_PRECISION := 0.995
const GRAVITY := 9.8
const COLLISION_MASK := 1

var xr_origin: XROrigin3D
var xr_camera: XRCamera3D
var left_controller: XRController3D
var right_controller: XRController3D

var _hand_shape := SphereShape3D.new()
var _head_shape := SphereShape3D.new()
var _shape_query := PhysicsShapeQueryParameters3D.new()

var _tracking_initialized := false
var _last_left_hand_position := Vector3.ZERO
var _last_right_hand_position := Vector3.ZERO
var _last_head_position := Vector3.ZERO
var _last_player_position := Vector3.ZERO

var _was_left_hand_touching := false
var _was_right_hand_touching := false

var _velocity_history: Array[Vector3] = []
var _velocity_index := 0
var _denormalized_velocity_average := Vector3.ZERO
var _player_velocity := Vector3.ZERO


func _ready() -> void:
	_build_test_world()
	_build_xr_rig()
	_hand_shape.radius = HAND_RADIUS
	_head_shape.radius = HEAD_RADIUS
	_shape_query.collision_mask = COLLISION_MASK
	_shape_query.collide_with_bodies = true
	_shape_query.collide_with_areas = false
	_shape_query.margin = 0.001

	_velocity_history.resize(VELOCITY_HISTORY_SIZE)
	for i in range(VELOCITY_HISTORY_SIZE):
		_velocity_history[i] = Vector3.ZERO

	var openxr := XRServer.find_interface("OpenXR")
	if openxr != null and openxr.is_initialized():
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		print("eilla: OpenXR is active.")
	else:
		push_warning("eilla: OpenXR is not initialized. This test must be launched on a Quest headset.")


func _build_test_world() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.55, 0.76, 0.88)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.86, 0.92)
	environment.ambient_light_energy = 0.8
	world_environment.environment = environment
	add_child(world_environment)

	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-55.0, -25.0, 0.0)
	sunlight.light_energy = 1.15
	add_child(sunlight)

	var green_material := StandardMaterial3D.new()
	green_material.albedo_color = Color(0.20, 0.68, 0.24)
	green_material.roughness = 1.0

	var platform_mesh := BoxMesh.new()
	platform_mesh.size = Vector3(PLATFORM_SIZE, 0.7, PLATFORM_SIZE)
	var platform_visual := MeshInstance3D.new()
	platform_visual.mesh = platform_mesh
	platform_visual.material_override = green_material
	platform_visual.position = Vector3(0.0, PLATFORM_TOP - 0.35, 0.0)
	platform_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(platform_visual)

	var platform_body := StaticBody3D.new()
	platform_body.name = "LocomotionFloor"
	platform_body.position = Vector3(0.0, PLATFORM_TOP - 0.35, 0.0)
	platform_body.collision_layer = COLLISION_MASK
	platform_body.collision_mask = 0
	var platform_collision := CollisionShape3D.new()
	var platform_shape := BoxShape3D.new()
	platform_shape.size = Vector3(PLATFORM_SIZE, 0.7, PLATFORM_SIZE)
	platform_collision.shape = platform_shape
	platform_body.add_child(platform_collision)
	add_child(platform_body)


func _build_xr_rig() -> void:
	xr_origin = XROrigin3D.new()
	xr_origin.name = "XROrigin3D"
	xr_origin.current = true
	add_child(xr_origin)

	xr_camera = XRCamera3D.new()
	xr_camera.name = "XRCamera3D"
	xr_camera.current = true
	xr_origin.add_child(xr_camera)

	left_controller = _make_controller("LeftHand", &"left_hand")
	right_controller = _make_controller("RightHand", &"right_hand")


func _make_controller(node_name: String, tracker_name: StringName) -> XRController3D:
	var controller := XRController3D.new()
	controller.name = node_name
	controller.tracker = tracker_name
	controller.pose = &"grip_pose"
	# Intentionally no controller model or hand mesh: this test has no visible avatar.
	xr_origin.add_child(controller)
	return controller


func _physics_process(delta: float) -> void:
	if delta <= 0.0 or not left_controller.get_is_active() or not right_controller.get_is_active():
		_tracking_initialized = false
		_was_left_hand_touching = false
		_was_right_hand_touching = false
		return

	var head_position := xr_camera.global_position
	var left_hand_position := _current_hand_position(left_controller, head_position)
	var right_hand_position := _current_hand_position(right_controller, head_position)

	if not _tracking_initialized:
		_last_left_hand_position = left_hand_position
		_last_right_hand_position = right_hand_position
		_last_head_position = head_position
		_last_player_position = xr_origin.global_position
		_tracking_initialized = true
		return

	var left_hand_colliding := false
	var right_hand_colliding := false
	var left_hand_movement := Vector3.ZERO
	var right_hand_movement := Vector3.ZERO

	# Same small gravity compensation used by the supplied Player.cs.
	var gravity_compensation := Vector3.DOWN * 2.0 * GRAVITY * delta * delta

	# Left hand sweep.
	var travelled := left_hand_position - _last_left_hand_position + gravity_compensation
	var left_hit := _iterative_collision_sphere_cast(
		_last_left_hand_position, HAND_RADIUS, travelled, DEFAULT_PRECISION, true
	)
	if left_hit.hit:
		if _was_left_hand_touching:
			left_hand_movement = _last_left_hand_position - left_hand_position
		else:
			left_hand_movement = left_hit.position - left_hand_position
		left_hand_colliding = true

	# Right hand sweep.
	travelled = right_hand_position - _last_right_hand_position + gravity_compensation
	var right_hit := _iterative_collision_sphere_cast(
		_last_right_hand_position, HAND_RADIUS, travelled, DEFAULT_PRECISION, true
	)
	if right_hit.hit:
		if _was_right_hand_touching:
			right_hand_movement = _last_right_hand_position - right_hand_position
		else:
			right_hand_movement = right_hit.position - right_hand_position
		right_hand_colliding = true

	# Two planted hands share the body correction; one planted hand supplies all of it.
	var both_hands_engaged := (
		(left_hand_colliding or _was_left_hand_touching)
		and (right_hand_colliding or _was_right_hand_touching)
	)
	var body_movement := left_hand_movement + right_hand_movement
	if both_hands_engaged:
		body_movement *= 0.5

	# Sweep the head before moving the XR origin, so it cannot pass through collidable geometry.
	var desired_head_position := head_position + body_movement
	var head_hit := _iterative_collision_sphere_cast(
		_last_head_position,
		HEAD_RADIUS,
		desired_head_position - _last_head_position,
		DEFAULT_PRECISION,
		false
	)
	if head_hit.hit:
		body_movement = head_hit.position - _last_head_position

	if body_movement.length_squared() > 0.0000001:
		xr_origin.global_position += body_movement

	# Match the Gorilla rig's hand followers: keep each virtual hand at its swept contact point.
	head_position = xr_camera.global_position
	left_hand_position = _current_hand_position(left_controller, head_position)
	right_hand_position = _current_hand_position(right_controller, head_position)

	var both_now_engaged := left_hand_colliding and right_hand_colliding
	var final_left_hit := _iterative_collision_sphere_cast(
		_last_left_hand_position,
		HAND_RADIUS,
		left_hand_position - _last_left_hand_position,
		DEFAULT_PRECISION,
		not both_now_engaged
	)
	if final_left_hit.hit:
		_last_left_hand_position = final_left_hit.position
		left_hand_colliding = true
	else:
		_last_left_hand_position = left_hand_position

	var final_right_hit := _iterative_collision_sphere_cast(
		_last_right_hand_position,
		HAND_RADIUS,
		right_hand_position - _last_right_hand_position,
		DEFAULT_PRECISION,
		not both_now_engaged
	)
	if final_right_hit.hit:
		_last_right_hand_position = final_right_hit.position
		right_hand_colliding = true
	else:
		_last_right_hand_position = right_hand_position

	# Let a hand release if it has stretched too far from its anchor and there is no
	# surface blocking the direct path from the head to that hand.
	if left_hand_colliding and _should_unstick(left_hand_position, _last_left_hand_position, head_position):
		_last_left_hand_position = left_hand_position
		left_hand_colliding = false
	if right_hand_colliding and _should_unstick(right_hand_position, _last_right_hand_position, head_position):
		_last_right_hand_position = right_hand_position
		right_hand_colliding = false

	_store_velocities(delta)

	var any_hand_touching := left_hand_colliding or right_hand_colliding
	var just_released := (
		(_was_left_hand_touching and not left_hand_colliding)
		or (_was_right_hand_touching and not right_hand_colliding)
	)

	if any_hand_touching:
		_player_velocity = Vector3.ZERO
	elif just_released and _denormalized_velocity_average.length() > VELOCITY_LIMIT:
		_player_velocity = _denormalized_velocity_average * JUMP_MULTIPLIER
		_player_velocity = _player_velocity.limit_length(MAX_JUMP_SPEED)

	# In the original rig this is supplied by the Rigidbody. Here it is applied to
	# the XR origin directly, with a floor clamp for this single-platform test map.
	if not any_hand_touching:
		_player_velocity.y -= GRAVITY * delta
		xr_origin.global_position += _player_velocity * delta
		_player_velocity.x = move_toward(_player_velocity.x, 0.0, 1.5 * delta)
		_player_velocity.z = move_toward(_player_velocity.z, 0.0, 1.5 * delta)

		if xr_origin.global_position.y < PLATFORM_TOP:
			xr_origin.global_position.y = PLATFORM_TOP
			if _player_velocity.y < 0.0:
				_player_velocity.y = 0.0

	# Keep this first test deliberately confined to the green platform.
	var clamped_position := xr_origin.global_position
	clamped_position.x = clampf(clamped_position.x, -PLATFORM_HALF + 0.8, PLATFORM_HALF - 0.8)
	clamped_position.z = clampf(clamped_position.z, -PLATFORM_HALF + 0.8, PLATFORM_HALF - 0.8)
	if not is_equal_approx(clamped_position.x, xr_origin.global_position.x):
		_player_velocity.x = 0.0
	if not is_equal_approx(clamped_position.z, xr_origin.global_position.z):
		_player_velocity.z = 0.0
	xr_origin.global_position = clamped_position

	_was_left_hand_touching = left_hand_colliding
	_was_right_hand_touching = right_hand_colliding
	_last_head_position = xr_camera.global_position


func _current_hand_position(controller: XRController3D, head_position: Vector3) -> Vector3:
	var hand_position := controller.global_position
	var arm_vector := hand_position - head_position
	if arm_vector.length() > MAX_ARM_LENGTH:
		hand_position = head_position + arm_vector.normalized() * MAX_ARM_LENGTH
	return hand_position


func _iterative_collision_sphere_cast(
	start_position: Vector3,
	sphere_radius: float,
	movement: Vector3,
	precision: float,
	single_hand: bool
) -> Dictionary:
	if movement.length_squared() < 0.0000001:
		return {"hit": false, "position": start_position, "normal": Vector3.UP}

	var first_hit := _collision_sphere_cast(start_position, sphere_radius * precision, movement)
	if first_hit.hit:
		var first_position: Vector3 = first_hit.position
		var normal: Vector3 = first_hit.normal
		var slide_factor := 0.001 if single_hand else DEFAULT_SLIDE_FACTOR
		var slide := (start_position + movement - first_position).slide(normal) * slide_factor

		if slide.length_squared() > 0.0000001:
			var slide_hit := _collision_sphere_cast(first_position, sphere_radius, slide)
			if slide_hit.hit:
				return slide_hit

			var slide_start := first_position + slide
			var remaining := start_position + movement - slide_start
			var remaining_hit := _collision_sphere_cast(slide_start, sphere_radius, remaining)
			if remaining_hit.hit:
				return remaining_hit

		return {"hit": true, "position": first_position, "normal": normal}

	# Smaller secondary sweep catches a hand that starts almost touching a surface.
	var fallback_motion := movement.normalized() * (
		movement.length() + sphere_radius * precision * 0.34
	)
	var fallback_hit := _collision_sphere_cast(
		start_position,
		sphere_radius * precision * 0.66,
		fallback_motion
	)
	if fallback_hit.hit:
		return {"hit": true, "position": start_position, "normal": fallback_hit.normal}

	return {"hit": false, "position": start_position + movement, "normal": Vector3.UP}


func _collision_sphere_cast(
	start_position: Vector3,
	sphere_radius: float,
	movement: Vector3
) -> Dictionary:
	if movement.length_squared() < 0.0000001:
		return {"hit": false, "position": start_position, "normal": Vector3.UP}

	_hand_shape.radius = sphere_radius
	_shape_query.shape = _hand_shape
	_shape_query.transform = Transform3D(Basis.IDENTITY, start_position)
	_shape_query.motion = Vector3.ZERO

	var space := get_world_3d().direct_space_state

	# Recover cleanly if a tracked hand begins a physics frame slightly inside a surface.
	# cast_motion ignores shapes that are already overlapping at the start transform.
	var starting_contact := space.get_rest_info(_shape_query)
	if not starting_contact.is_empty():
		var starting_normal: Vector3 = starting_contact.get("normal", -movement.normalized())
		var starting_point: Vector3 = starting_contact.get("point", start_position)
		var starting_depth := sphere_radius - (start_position - starting_point).dot(starting_normal)
		if starting_depth > 0.0:
			return {
				"hit": true,
				"position": start_position + starting_normal * (starting_depth + 0.001),
				"normal": starting_normal.normalized()
			}

	_shape_query.motion = movement
	var fractions := space.cast_motion(_shape_query)
	if fractions.size() < 2 or fractions[0] >= 0.999999:
		return {"hit": false, "position": start_position + movement, "normal": Vector3.UP}

	var safe_fraction := clampf(fractions[0], 0.0, 1.0)
	var unsafe_fraction := clampf(fractions[1], safe_fraction, 1.0)
	var safe_position := start_position + movement * safe_fraction

	# Read the collision normal at the first unsafe position.
	_shape_query.transform = Transform3D(
		Basis.IDENTITY,
		start_position + movement * unsafe_fraction
	)
	_shape_query.motion = Vector3.ZERO
	var rest_info := space.get_rest_info(_shape_query)
	var collision_normal: Vector3 = rest_info.get("normal", -movement.normalized())

	return {
		"hit": true,
		"position": safe_position,
		"normal": collision_normal.normalized()
	}


func _should_unstick(
	current_hand_position: Vector3,
	anchored_hand_position: Vector3,
	head_position: Vector3
) -> bool:
	if current_hand_position.distance_to(anchored_hand_position) <= UNSTICK_DISTANCE:
		return false

	var ray := PhysicsRayQueryParameters3D.create(
		head_position,
		current_hand_position,
		COLLISION_MASK
	)
	ray.collide_with_areas = false
	var result := get_world_3d().direct_space_state.intersect_ray(ray)
	return result.is_empty()


func _store_velocities(delta: float) -> void:
	if delta <= 0.0:
		return
	_velocity_index = (_velocity_index + 1) % VELOCITY_HISTORY_SIZE
	var oldest_velocity: Vector3 = _velocity_history[_velocity_index]
	var current_velocity := (xr_origin.global_position - _last_player_position) / delta
	_denormalized_velocity_average += (
		current_velocity - oldest_velocity
	) / float(VELOCITY_HISTORY_SIZE)
	_velocity_history[_velocity_index] = current_velocity
	_last_player_position = xr_origin.global_position
