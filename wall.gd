extends Node3D
func setup_scene(entity):
	var col = entity.create_collision_shape()
	if col == null: return
	var body := StaticBody3D.new()
	body.add_child(col)
	add_child(body)
	if col.shape is BoxShape3D:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = col.shape.size
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.from_hsv(randf(), 0.25, 0.7)
		box.material = mat
		mesh.mesh = box
		mesh.layers = 2
		col.add_child(mesh)
	# freeze in the world so teleporting the player does not drag the room along
	await get_tree().create_timer(1.0).timeout
	var t := global_transform
	top_level = true
	global_transform = t
