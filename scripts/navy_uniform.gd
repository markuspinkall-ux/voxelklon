class_name NavyUniform
## Naval clothing on the original captain mesh. No new body proportions or foreign rig.
## The existing captain texture already contains sewn coat details and brass trim.
const CLOTHING := """
	// Navy wool replaces green coat fabric; red cloth becomes pale facings.
	float green = smoothstep(0.005,0.04,s.g-s.r)*smoothstep(0.005,0.045,s.g-s.b);
	float red_cloth = smoothstep(0.07,0.13,s.r-s.g)* (1.0-smoothstep(0.22,0.31,s.g)) *
		(1.0-smoothstep(0.39,0.49,s.r))*smoothstep(-0.02,0.01,s.b-s.g);
	float shade = clamp((s.r+s.g+s.b)/0.70,0.65,1.35);
	vec3 dyed = vec3(0.10,0.18,0.32)*shade;
	vec3 facing = vec3(0.78,0.76,0.67)*clamp(s.r/0.28,0.65,1.15);
	vec3 cloth_s = mix(mix(s,dyed,green),facing,red_cloth);
	// Replace the pirate skull badge, retaining the original gold badge border.
	vec2 badge = (UV-vec2(0.799,0.499))/vec2(0.043,0.036);
	float patch = 1.0-smoothstep(0.84,1.06,length(badge));
	float anchor = (1.0-smoothstep(0.055,0.10,abs(badge.x)))*step(abs(badge.y),0.58);
	anchor = max(anchor,(1.0-smoothstep(0.05,0.10,abs(badge.y+0.18)))*step(abs(badge.x),0.29));
	anchor = max(anchor,(1.0-smoothstep(0.06,0.11,abs(length(badge-vec2(0.0,0.14))-0.46)))*step(0.14,badge.y));
	anchor = max(anchor,1.0-smoothstep(0.065,0.11,abs(length(badge-vec2(0.0,-0.57))-0.14)));
	cloth_s = mix(cloth_s,mix(vec3(0.48,0.37,0.12),vec3(0.94,0.75,0.29),anchor),patch);
	vec3 uniform_c = OUTPUT_IS_SRGB ? cloth_s : pow(cloth_s,vec3(2.2));
	c = mix(c, uniform_c, max(max(green,red_cloth),patch));
"""

static var _shader: Shader

static func build(tone := 0) -> Node3D:
	var look := Figure.clean({"model":"captain","hat":"own","tone":tone})
	var model := Figure.build(look)
	var mesh: MeshInstance3D = model.find_children("*","MeshInstance3D",true,false)[0]
	if _shader == null:
		_shader = Shader.new()
		var code := Figure.SKIN.replace("float m = smoothstep", CLOTHING + "\n\tfloat m = smoothstep")
		_shader.code = CelLook.shader_code(code.replace("//WALK",Figure.WALK))
	for i in mesh.mesh.get_surface_count():
		var original := mesh.get_surface_override_material(i) as ShaderMaterial
		if original == null:
			continue
		var m := ShaderMaterial.new()
		m.shader = _shader
		for p in ["tex","tone","mean","dark","stride","red","pale"]:
			m.set_shader_parameter(p, original.get_shader_parameter(p))
		mesh.set_surface_override_material(i,m)
	return model
