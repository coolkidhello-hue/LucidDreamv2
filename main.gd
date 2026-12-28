extends Node3D
const Portal = preload("res://portal.gd")
var xr: XRInterface
var origin := XROrigin3D.new()
var head := XRCamera3D.new()
var left := XRController3D.new()
var right := XRController3D.new()
var dream = preload("res://dream.gd").new()
var label := Label3D.new()
var env := Environment.new()
var sky_env := Environment.new()
var scene_manager: Node
var dream_portal
var walls := [null, null]  # blue, orange
var stroke: Array[Vector3] = []
var in_dream := false
var home := Transform3D()
var cooldown := 0.0
var prev_z := {}

func _ready():
	randomize()
	xr = XRServer.find_interface("OpenXR")
	if xr == null or not xr.is_initialized(): return
	get_viewport().use_xr = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	add_child(origin)
	head.far = 40000.0
	origin.add_child(head)
	left.tracker = "left_hand"
	right.tracker = "right_hand"
	for hand in [left, right]:
		origin.add_child(hand)
		var gun := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.04, 0.05, 0.18)
		gun.mesh = box
		hand.add_child(gun)
	label.pixel_size = 0.001
	label.position = Vector3(0, -0.25, -1)
	head.add_child(label)
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	sky_env.background_mode = Environment.BG_SKY
	sky_env.sky = sky
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(dream)
	right.button_pressed.connect(_right)
	left.button_pressed.connect(_left_down)
	left.button_released.connect(_left_up)
	view(false, false)
	if ClassDB.class_exists("OpenXRFbSceneManager"):
		scene_manager = ClassDB.instantiate("OpenXRFbSceneManager")
		scene_manager.default_scene = load("res://wall.tscn")
		scene_manager.auto_create = false
		origin.add_child(scene_manager)
		scene_manager.openxr_fb_scene_data_missing.connect(scene_manager.request_scene_capture)
		OS.request_permissions()
		xr.session_begun.connect(load_room)
		load_room.call_deferred()
	dream.load_random()

var room_loaded := false
func load_room():
	await get_tree().create_timer(2.0).timeout
	if not room_loaded:
		room_loaded = true
		scene_manager.create_scene_anchors()

# virtual = hide passthrough; far = in the random spot
func view(virtual: bool, far: bool):
	in_dream = far
	get_viewport().transparent_bg = not virtual
	xr.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_OPAQUE if virtual else XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
	get_world_3d().environment = sky_env if virtual else env
	head.cull_mask = 11 if virtual else 9
	if far: head.cull_mask = 5
	for p in walls + [dream_portal]:
		if p: p.visible = not far

func _right(button: String):
	if button == "trigger_click": shoot(0)
	elif button == "grip_click": shoot(1)
	elif button == "by_button": go_home()
	elif button == "ax_button" and scene_manager:
		OS.request_permissions()
		if scene_manager.are_scene_anchors_created():
			scene_manager.remove_scene_anchors()
		scene_manager.create_scene_anchors()

func shoot(i: int):
	if in_dream: return
	var from := right.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - right.global_basis.z * 20.0)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or abs(hit.normal.y) > 0.3:
		label.text = "Aim at a scanned wall (A = scan)"
		return
	label.text = ""
	if walls[i] == null:
		walls[i] = Portal.new()
		add_child(walls[i])
		walls[i].setup(Vector2(0.9, 1.8), [Color.DODGER_BLUE, Color.ORANGE][i], 2, sky_env)
	walls[i].global_transform = Transform3D(Basis.looking_at(-hit.normal), hit.position + hit.normal * 0.06)

func _left_down(button: String):
	if button == "trigger_click": stroke = [left.global_position]

func _left_up(button: String):
	if button != "trigger_click" or stroke.size() < 10 or in_dream: return
	if not dream.ready_spot:
		label.text = "Still dreaming up a place..."
		return
	var c := Vector3.ZERO
	for p in stroke: c += p
	c /= stroke.size()
	var r := 0.0
	for p in stroke: r += p.distance_to(c)
	r /= stroke.size()
	if r < 0.15: return
	r = max(r, 0.5)
	if dream_portal: dream_portal.queue_free()
	dream_portal = Portal.new()
	add_child(dream_portal)
	dream_portal.setup(Vector2(r, r) * 2.0, Color.MEDIUM_PURPLE, 4, sky_env, true)
	var to := head.global_position - c
	to.y = 0
	dream_portal.global_transform = Transform3D(Basis.looking_at(-to.normalized()), c)
	dream_portal.exit = Transform3D(Basis(Vector3.UP, randf() * TAU), Vector3(0, 300, 0))
	label.text = ""
	stroke.clear()

func go_home():
	if in_dream:
		if dream_portal: dream_portal.queue_free()
		dream_portal = null
		dream.load_random()
	origin.global_transform = Transform3D()
	label.text = ""
	view(false, false)

# true when the head moves into the front of a portal
func crossed(p, depth: float) -> bool:
	var l: Vector3 = p.to_local(head.global_position)
	var before: float = prev_z.get(p, -1.0)
	prev_z[p] = l.z
	return before > depth and l.z <= depth and abs(l.x) < p.size.x / 2 and abs(l.y) < p.size.y / 2

func teleport(from: Transform3D, to: Transform3D, push: Vector3):
	var m := to * from.affine_inverse()
	m.origin += push
	origin.global_transform = m * origin.global_transform
	cooldown = 1.0
	prev_z.clear()

func _process(delta):
	if xr == null or not xr.is_initialized(): return
	cooldown -= delta
	if left.is_button_pressed("trigger_click"): stroke.append(left.global_position)
	if in_dream:
		label.text = dream.place
		var stick := left.get_vector2("primary")
		var speed := 1500.0 if left.is_button_pressed("grip_click") else 250.0
		origin.global_position += (-head.global_basis.z * stick.y + head.global_basis.x * stick.x) * speed * delta
		return
	for i in 2:
		var a = walls[i]
		var b = walls[1 - i]
		if a == null or b == null: continue
		a.exit = b.global_transform * Transform3D(Basis(Vector3.UP, PI))
		a.update_view(origin.global_transform)
		if cooldown <= 0 and crossed(a, 0.3):
			view(true, false)
			teleport(a.global_transform, a.exit, b.global_basis.z * 0.65)
			return
	if dream_portal:
		dream_portal.update_view(origin.global_transform)
		if cooldown <= 0 and crossed(dream_portal, 0.05):
			teleport(dream_portal.global_transform, dream_portal.exit, Vector3.ZERO)
			view(true, true)
