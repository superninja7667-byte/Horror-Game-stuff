extends Node3D

const PLATFORM_HALF := 14.0
const HAND_CONTACT_HEIGHT := 0.16
const MAX_PUSH_PER_FRAME := 0.28

var xr_origin: XROrigin3D
var left_controller: XRController3D
var right_controller: XRController3D
var left_arm: MeshInstance3D
var right_arm: MeshInstance3D

var left_stuck := false
var right_stuck := false
var left_anchor := Vector3.ZERO
var right_anchor := Vector3.ZERO


func _ready() -> void:
	_build_test_world()
	_build_xr_rig()
	_build_legless_avatar()

	var openxr := XRServer.find_interface("OpenXR")
	if openxr != null and openxr.is_initialized():
		get_viewport().use_xr = true
	else:
		push_warning("OpenXR is not active. Install this APK on a supported Quest headset.")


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
	platform_mesh.size = Vector3(30.0, 0.7, 30.0)
	var platform_visual := MeshInstance3D.new()
	platform_visual.mesh = platform_mesh
	platform_visual.material_override = green_material
	platform_visual.position = Vector3(0.0, -0.35, 0.0)
	platform_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(platform_visual)

	var platform_body := StaticBody3D.new()
	platform_body.position = Vector3(0.0, -0.35, 0.0)
	var platform_collision := CollisionShape3D.new()
	var platform_shape := BoxShape3D.new()
	platform_shape.size = Vector3(30.0, 0.7, 30.0)
	platform_collision.shape = platform_shape
	platform_body.add_child(platform_collision)
	add_child(platform_body)


func _build_xr_rig() -> void:
	xr_origin = XROrigin3D.new()
	xr_origin.name = "XROrigin3D"
	add_child(xr_origin)

	var camera := XRCamera3D.new()
	camera.name = "XRCamera3D"
	camera.current = true
	xr_origin.add_child(camera)

	left_controller = _make_controller("LeftHand", &"left_hand")
	right_controller = _make_controller("RightHand", &"right_hand")


func _make_controller(node_name: String, tracker_name: StringName) -> XRController3D:
	var controller := XRController3D.new()
	controller.name = node_name
	controller.tracker = tracker_name
	controller.pose = &"grip_pose"
	xr_origin.add_child(controller)

	var hand_mesh := SphereMesh.new()
	hand_mesh.radius = 0.095
	hand_mesh.height = 0.19
	var hand_material := StandardMaterial3D.new()
	hand_material.albedo_color = Color(0.10, 0.48, 0.17)
	hand_material.roughness = 0.9
	var hand_visual := MeshInstance3D.new()
	hand_visual.mesh = hand_mesh
	hand_visual.material_override = hand_material
	controller.add_child(hand_visual)
	return controller


func _build_legless_avatar() -> void:
	var green := StandardMaterial3D.new()
	green.albedo_color = Color(0.10, 0.60, 0.20)
	green.roughness = 0.92
	var dark_green := StandardMaterial3D.new()
	dark_green.albedo_color = Color(0.045, 0.32, 0.11)
	var face_gray := StandardMaterial3D.new()
	face_gray.albedo_color = Color(0.62, 0.66, 0.63)
	face_gray.roughness = 0.95
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.025, 0.035, 0.03)

	_add_sphere(xr_origin, Vector3(0.0, 1.08, -0.14), Vector3(0.27, 0.32, 0.22), green)
	_add_sphere(xr_origin, Vector3(0.0, 1.08, -0.345), Vector3(0.15, 0.19, 0.045), face_gray)
	_add_sphere(xr_origin, Vector3(0.0, 1.43, -0.14), Vector3(0.19, 0.19, 0.18), green)
	_add_sphere(xr_origin, Vector3(0.0, 1.42, -0.30), Vector3(0.125, 0.09, 0.055), face_gray)

	for side in [-1.0, 1.0]:
		_add_sphere(xr_origin, Vector3(side * 0.19, 1.45, -0.13), Vector3(0.065, 0.075, 0.06), dark_green)
		_add_sphere(xr_origin, Vector3(side * 0.055, 1.455, -0.35), Vector3(0.025, 0.028, 0.018), black)

	left_arm = _make_arm(green)
	right_arm = _make_arm(green)
	xr_origin.add_child(left_arm)
	xr_origin.add_child(right_arm)


func _add_sphere(parent: Node3D, local_position: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	instance.scale = dimensions
	parent.add_child(instance)
	return instance


func _make_arm(material: Material) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.055
	cylinder.bottom_radius = 0.105
	cylinder.height = 1.0
	var arm := MeshInstance3D.new()
	arm.mesh = cylinder
	arm.material_override = material
	return arm


func _physics_process(_delta: float) -> void:
	_apply_hand_push(left_controller, true)
	_apply_hand_push(right_controller, false)

	_update_arm(left_arm, xr_origin.to_global(Vector3(-0.20, 1.22, -0.14)), left_controller)
	_update_arm(right_arm, xr_origin.to_global(Vector3(0.20, 1.22, -0.14)), right_controller)

	# Keep the test player on the green platform while checking the arm-push feel.
	xr_origin.global_position.x = clampf(xr_origin.global_position.x, -PLATFORM_HALF + 1.0, PLATFORM_HALF - 1.0)
	xr_origin.global_position.z = clampf(xr_origin.global_position.z, -PLATFORM_HALF + 1.0, PLATFORM_HALF - 1.0)


func _apply_hand_push(controller: XRController3D, is_left: bool) -> void:
	var active := controller.get_is_active()
	if not active:
		_set_hand_stuck(is_left, false)
		return

	var hand_position := controller.global_position
	var inside_platform := absf(hand_position.x) < PLATFORM_HALF and absf(hand_position.z) < PLATFORM_HALF
	var touching_platform := inside_platform and hand_position.y <= HAND_CONTACT_HEIGHT

	if not touching_platform:
		_set_hand_stuck(is_left, false)
		return

	if is_left:
		if not left_stuck:
			left_anchor = hand_position
			left_anchor.y = HAND_CONTACT_HEIGHT
			left_stuck = true
		var push := left_anchor - hand_position
		push = push.limit_length(MAX_PUSH_PER_FRAME)
		xr_origin.global_position += push
	else:
		if not right_stuck:
			right_anchor = hand_position
			right_anchor.y = HAND_CONTACT_HEIGHT
			right_stuck = true
		var push := right_anchor - hand_position
		push = push.limit_length(MAX_PUSH_PER_FRAME)
		xr_origin.global_position += push


func _set_hand_stuck(is_left: bool, stuck: bool) -> void:
	if is_left:
		left_stuck = stuck
	else:
		right_stuck = stuck


func _update_arm(arm: MeshInstance3D, shoulder: Vector3, controller: XRController3D) -> void:
	if not controller.get_is_active():
		arm.visible = false
		return

	arm.visible = true
	var hand := controller.global_position
	var direction := hand - shoulder
	var length := direction.length()
	if length < 0.02:
		return
	arm.global_position = (shoulder + hand) * 0.5
	arm.quaternion = Quaternion(Vector3.UP, direction.normalized())
	arm.scale = Vector3(1.0, length, 1.0)
