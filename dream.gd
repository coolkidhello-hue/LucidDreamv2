extends Node3D
# real places: open elevation tiles + Sentinel-2 satellite photos
const Z := 12
const G := 64
var http := HTTPRequest.new()
var ready_spot := false
var place := ""

func _ready():
	http.timeout = 20
	add_child(http)

func fetch(url: String, jpg := false) -> Image:
	if http.request(url) != OK: return null
	var r = await http.request_completed
	if r[0] != 0 or r[1] != 200: return null
	var img := Image.new()
	var err := img.load_jpg_from_buffer(r[3]) if jpg else img.load_png_from_buffer(r[3])
	return img if err == OK else null

func height(img: Image, u: float, v: float) -> float:
	var c := img.get_pixel(int(u * 255), int(v * 255))
	return c.r8 * 256.0 + c.g8 + c.b8 / 256.0 - 32768.0

func load_random():
	ready_spot = false
	while true:
		var lat := randf_range(-55, 65)
		var lon := randf_range(-180, 180)
		var n := 1 << Z
		var tx := int((lon + 180.0) / 360.0 * n)
		var a := deg_to_rad(lat)
		var ty := int((1.0 - log(tan(a) + 1.0 / cos(a)) / PI) / 2.0 * n)
		var mid := await fetch("https://s3.amazonaws.com/elevation-tiles-prod/terrarium/%d/%d/%d.png" % [Z, tx, ty])
		if mid == null or height(mid, 0.5, 0.5) < 5.0:
			await get_tree().create_timer(0.3).timeout
			continue
		for c in get_children():
			if c != http: c.queue_free()
		var base := height(mid, 0.5, 0.5)
		var w := 40075016.0 * cos(a) / n
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var e := await fetch("https://s3.amazonaws.com/elevation-tiles-prod/terrarium/%d/%d/%d.png" % [Z, tx + dx, ty + dy])
				var photo := await fetch("https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless_3857/default/g/%d/%d/%d.jpg" % [Z, ty + dy, tx + dx], true)
				if e and photo: tile(e, photo, Vector3((dx - 0.5) * w, -base, (dy - 0.5) * w), w)
		place = "%.3f, %.3f" % [lat, lon]
		ready_spot = true
		return

func tile(e: Image, photo: Image, at: Vector3, w: float):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in G + 1:
		for x in G + 1:
			var uv := Vector2(x, y) / G
			st.set_uv(uv)
			st.add_vertex(Vector3(uv.x * w, height(e, uv.x, uv.y), uv.y * w))
	for y in G:
		for x in G:
			var i := y * (G + 1) + x
			for k in [i, i + 1, i + G + 1, i + 1, i + G + 2, i + G + 1]:
				st.add_index(k)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	photo.generate_mipmaps()
	mat.albedo_texture = ImageTexture.create_from_image(photo)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = mat
	m.layers = 4
	m.position = at
	add_child(m)
