extends MeshInstance3D
var views := []
var cams := []
var size := Vector2(1, 2)
var exit := Transform3D()

func setup(s: Vector2, color: Color, cull: int, env: Environment, round_shape := false):
	size = s
	var quad := QuadMesh.new()
	quad.size = s
	mesh = quad
	layers = 8
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded;
uniform sampler2D l : source_color;
uniform sampler2D r : source_color;
uniform vec4 rim : source_color;
uniform bool circle;
void fragment(){
	vec2 p = UV - 0.5;
	float d = circle ? length(p) * 2.0 : max(abs(p.x), abs(p.y)) * 2.0;
	if (circle && d > 1.0) discard;
	vec3 c = VIEW_INDEX == 0 ? texture(l, UV).rgb : texture(r, UV).rgb;
	ALBEDO = d > 0.93 ? rim.rgb : c;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("rim", color)
	mat.set_shader_parameter("circle", round_shape)
	for i in 2:
		var vp := SubViewport.new()
		vp.size = Vector2i(int(768 * s.x / s.y), 768)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var cam := Camera3D.new()
		cam.cull_mask = cull
		cam.environment = env
		vp.add_child(cam)
		add_child(vp)
		cam.current = true
		views.append(vp)
		cams.append(cam)
		mat.set_shader_parameter("l" if i == 0 else "r", vp.get_texture())
	material_override = mat

# off-axis "window" camera: correct depth in both eyes
func update_view(origin: Transform3D):
	var xr := XRServer.primary_interface
	for i in 2:
		var eye: Vector3 = xr.get_transform_for_view(i, origin).origin
		var p := to_local(eye)
		var near: float = max(p.z, 0.05)
		cams[i].global_transform = Transform3D(exit.basis, exit * p)
		cams[i].set_frustum(size.y, Vector2(-p.x, -p.y), near, 40000.0)
