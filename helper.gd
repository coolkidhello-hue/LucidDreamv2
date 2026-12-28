extends Node
const Portal = preload("res://portal.gd")
var status := Label3D.new()
var was := false

func _process(_delta):
	var m = get_parent()
	if m.xr == null or not m.xr.is_initialized(): return
	if not status.is_inside_tree():
		status.pixel_size = 0.001
		status.position = Vector3(0, 0.2, -1)
		m.head.add_child(status)
	var x: bool = m.left.is_button_pressed("ax_button")
	status.text = "TEST | place ready: %s\nleft hand: %s | trigger: %s | X: %s" % [
		m.dream.ready_spot, m.left.get_has_tracking_data(),
		m.left.is_button_pressed("trigger_click"), x]
	if x and not was and m.dream.ready_spot and not m.in_dream:
		open_portal(m)
	was = x

func open_portal(m):
	if m.dream_portal: m.dream_portal.queue_free()
	var p = Portal.new()
	m.add_child(p)
	p.setup(Vector2(1.4, 1.4), Color.MEDIUM_PURPLE, 4, m.sky_env, true)
	var ahead: Vector3 = -m.head.global_basis.z
	ahead.y = 0
	ahead = ahead.normalized()
	p.global_transform = Transform3D(Basis.looking_at(ahead), m.head.global_position + ahead * 1.5)
	p.exit = Transform3D(Basis(Vector3.UP, randf() * TAU), Vector3(0, 300, 0))
	m.dream_portal = p
