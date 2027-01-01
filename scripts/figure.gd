class_name Figure
## Spielfigur aus Modell, Hautton, Hut und Weste. Ein neues Modell oder ein neuer Hut ist nur ein weiterer Eintrag.
## Ein Aussehen ist {"model": "pirate", "tone": 0, "hat": "hat_tricorn", "vest": 0}, tone 0 lässt die Haut wie im Modell.

## skin: Flächen mit Haut und ihre mittlere Farbe. head: Mitte des Kopfs, Blickrichtung, Breite für Hüte.
## torso, mid, half, front: Bereich der Weste, fehlt er, gibt es keine.
## own: Kästen um den Hut, der schon zum Modell gehört. loose: Fläche, in der er liegt.
## red, pale: Haut ist mindestens so viel röter als blau und hat so viel Blau. Hält Fell und rote Bärte heraus.
## pace: nur bei Figuren mit Skelett, Tempo in m/s, zu dem walk und run gehören. Ihre Beine bewegt kein Shader, stride ist 0.
## dark: ab welcher Helligkeit eine Farbe als Haut zählt. stride: Schrittweite, kleiner unter langen Mänteln.
const MODELS := {
	"pirate": {"title": "Elias Reed", "skin": [1], "mean": Color(0.88, 0.56, 0.41),
		"head": Vector3(0.06, 1.512, 0.092), "yaw": 160.0, "width": 0.46, "tilt": 9.0,
		"own": [AABB(Vector3(-0.13, 1.485, -0.01), Vector3(0.36, 0.21, 0.26)), AABB(Vector3(-0.031, 1.465, 0.005), Vector3(0.17, 0.1, 0.15))], "loose": 0,
		"torso": Vector2(0.86, 1.33), "mid": Vector2(0.02, 0.05), "half": 0.33, "front": 170.0},
	"captain": {"title": "Edward Crowe", "skin": [1], "mean": Color(0.68, 0.52, 0.44), "dark": 0.2, "stride": 0.45,
		"head": Vector3(0.018, 1.715, -0.075), "yaw": 180.0, "width": 0.5,
		"own": [AABB(Vector3(-1, 1.5, -1), Vector3(2, 1, 2))], "loose": 2},
	"barbarian": {"title": "Silas Hawke", "skin": [0], "mean": Color(0.72, 0.48, 0.34), "red": 0.22, "dark": 0.3, "stride": 0.0, "pace": Vector2(1.5, 4.0),
		"head": Vector3(0, 1.765, -0.01), "yaw": 180.0, "width": 0.5, "own": []},
	"dwarf": {"title": "Tobias Flint", "skin": [0], "mean": Color(0.8, 0.53, 0.43), "pale": 0.2, "dark": 0.3, "stride": 0.0, "pace": Vector2(1.2, 3.2),
		"head": Vector3(0, 1.46, -0.03), "yaw": 180.0, "width": 0.5, "own": []},
	"pirate_woman": {"title":"Anne Blackwood","skin":[],"mean":Color.WHITE,"stride":0.0,"pace":Vector2(1.5,4.0),"head":Vector3(0,1.55,0),"yaw":180.0,"width":.43,"own":[]},
}
const HATS := {"": "Ohne Hut", "own": "Eigener Hut", "hat_tricorn": "Totenkopf-Dreispitz", "hat_captain": "Alter Dreispitz"}
const TONES := [Color(0, 0, 0, 0), Color("e9c3a6"), Color("dbab85"), Color("c98f63"), Color("a86e45"), Color("7c4a2c"), Color("55311e"), Color("38211a")]
const VESTS := [Color(0, 0, 0, 0), Color("6e1f1c"), Color("20384f"), Color("2e2a27"), Color("4b5a2c")]

const SKIN := """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 tone : source_color = vec4(0.0);
uniform vec4 mean : source_color;
uniform float dark = 0.44;
uniform float red = 0.06;
uniform float pale = -1.0;
//WALK
void vertex() { VERTEX = walk(VERTEX); }
void fragment() {
	vec4 t = texture(tex, UV);
	if (t.a < 0.5) discard;   // Haarsträhnen
	vec3 c = t.rgb;
	vec3 s = OUTPUT_IS_SRGB ? c : pow(c, vec3(1.0 / 2.2));   // im Ersatzmodus (OpenGL) ist die Farbe schon umgerechnet
	// Haut ist hell und rötlich. Augen, Haare und Tätowierungen bleiben, wie sie sind
	float m = smoothstep(red, red + 0.1, s.r - s.b) * smoothstep(pale, pale + 0.1, s.b) * smoothstep(dark, dark + 0.14, s.r) * tone.a;
	ALBEDO = mix(c, min(tone.rgb * c / mean.rgb, vec3(1.0)), m);
	ROUGHNESS = 0.85;
}
"""

## Entwurf einer Weste: eine zweite Schale knapp über der Haut, vorn offen, mit goldenem Saum
const VEST := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 cloth : source_color;
uniform vec2 torso;
uniform vec2 mid;
uniform float half_ = 0.3;
uniform float front = 0.0;
varying vec3 at;
//WALK
void vertex() { at = VERTEX; VERTEX = walk(VERTEX) + NORMAL * 0.014; }
void fragment() {
	vec2 d = at.xz - mid;
	vec2 f = vec2(sin(front), cos(front));
	float ahead = dot(d, f);
	float side = dot(d, vec2(f.y, -f.x));
	float open = ahead > 0.0 ? abs(side) - mix(0.05, 0.11, smoothstep(torso.x, torso.y, at.y)) : 1.0;
	float e = min(min(at.y - torso.x, torso.y - at.y), min(half_ - abs(side), open));
	if (e < 0.0) discard;
	ALBEDO = mix(vec3(0.62, 0.42, 0.13), cloth.rgb, smoothstep(0.012, 0.016, e));
	ROUGHNESS = 0.9;
}
"""
## Seebär und Kapitän haben kein Skelett. Beim Gehen schwingen die Beine unterhalb der Hüfte.
const WALK := """
uniform float amount = 0.0;
uniform float step_ = 0.0;
uniform float stride = 1.0;
uniform float seated = 0.0;
vec3 walk(vec3 v) {
	// Unrigged models have their feet at zero and look toward -Z.
	if (seated > 0.5 && stride > 0.0 && v.y < 0.82) {
		float drop = min(0.39, 0.82 - v.y);
		v.y += drop;
		v.z -= drop;
		return v;
	}
	float leg = 1.0 - smoothstep(0.55, 0.95, v.y);
	float s = sin(step_) * sign(v.x) * smoothstep(0.0, 0.08, abs(v.x));
	float y = v.y;
	v.z += s * leg * (0.95 - y) * 0.75 * amount * stride;
	v.y += max(cos(step_) * sign(v.x), 0.0) * leg * 0.12 * amount * stride;
	return v;
}
"""
static var shaders := {}

static func _material(code: String, set_: Dictionary) -> ShaderMaterial:
	if not shaders.has(code):
		shaders[code] = Shader.new()
		shaders[code].code = CelLook.shader_code(code.replace("//WALK", WALK))
	var m := ShaderMaterial.new()
	m.shader = shaders[code]
	for k in set_:
		m.set_shader_parameter(k, set_[k])
	return m

## Macht aus einer Angabe aus dem Netz oder einem alten Spielstand ein gültiges Aussehen. Unbekanntes fällt weg.
## skin ist die Nummer der Figur aus Ständen bis 0.5.1. Nummer 1 war der Schwertkämpfer, der jetzt der Kapitän ist.
static func clean(look: Dictionary, skin := 0) -> Dictionary:
	var model = look.get("model")
	if not (model is String and MODELS.has(model)):
		model = ["pirate","captain"][posmod(skin,2)]
	var hat = look.get("hat")
	if not (hat is String and HATS.has(hat)) or (hat == "own" and MODELS[model].own.is_empty()):
		hat = "" if MODELS[model].own.is_empty() else "own"
	if model=="pirate_woman":hat=""
	var tone = look.get("tone")
	var vest = look.get("vest")
	return {"model": model, "hat": hat,
		"tone": clampi(tone, 0, TONES.size() - 1) if tone is int else 0,
		"vest": clampi(vest, 0, VESTS.size() - 1) if vest is int and MODELS[model].has("torso") else 0}

static func build(look: Dictionary) -> Node3D:
	var d: Dictionary = MODELS[look.model]
	var root := Catalog.scene(look.model)
	if look.model=="pirate_woman":
		move(root,look,0.0)
		return root
	var hat: String = look.get("hat", "own")
	var mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0]
	var cut: Array = [] if hat == "own" else d.own
	var source := mi.mesh
	if not cut.is_empty():
		mi.mesh = _without(source, d.loose, cut)
	for i in mi.mesh.get_surface_count():
		var tex: Texture2D = (source.surface_get_material(i) as BaseMaterial3D).albedo_texture
		var tone: Color = TONES[look.get("tone", 0)] if i in d.skin else Color(0, 0, 0, 0)
		mi.set_surface_override_material(i, _material(SKIN, {"tex": tex, "tone": tone, "mean": d.mean, "dark": d.get("dark", 0.44), "stride": d.get("stride", 1.0), "red": d.get("red", 0.06), "pale": d.get("pale", -1.0)}))
	if look.get("vest", 0) > 0 and d.has("torso"):
		var v := MeshInstance3D.new()
		var one := ArrayMesh.new()
		one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(d.skin[-1]))
		v.mesh = one
		v.material_override = _material(VEST, {"cloth": VESTS[look.vest], "torso": d.torso, "mid": d.mid, "half_": d.half, "front": deg_to_rad(d.front)})
		mi.add_child(v)
	if hat not in ["", "own"]:
		var h := Catalog.scene(hat)
		h.scale = Vector3.ONE * d.width
		h.position = d.head
		h.rotation = Vector3(deg_to_rad(-d.get("tilt", 0.0)), deg_to_rad(d.yaw), 0)   # tilt: in den Nacken geschoben
		var bones := mi.get_parent() as Skeleton3D
		if bones:   # der Hut geht mit dem Kopf mit
			var on := BoneAttachment3D.new()
			on.bone_name = "Head"
			bones.add_child(on)
			h.transform = bones.get_bone_global_rest(bones.find_bone("Head")).affine_inverse() * h.transform
			on.add_child(h)
		else:
			mi.add_child(h)
	move(root, look, 0.0)
	return root

## Use the supplied model on the back of the character, not in a hand.
static func set_backpack(root:Node3D,look:Dictionary,on:bool)->void:
	if not is_instance_valid(root):return
	var bag:=root.get_node_or_null("WornBackpack") as Node3D
	if not on:
		if bag:
			root.remove_child(bag)
			bag.queue_free()
		return
	if bag:return
	bag=Catalog.scene("leather_backpack")
	bag.name="WornBackpack"
	var female:bool=look.model=="pirate_woman"
	bag.position=Vector3(0,.70 if look.model=="dwarf" else .85,-.22 if female else .24)
	bag.rotation.y=PI if female else 0.0
	root.add_child(bag)

## Bewegt eine Figur mit Skelett passend zu ihrem Tempo, bei den anderen macht das der Shader
static func move(root: Node3D, look: Dictionary, speed: float) -> void:
	var a: AnimationPlayer = root.find_child("AnimationPlayer", true, false)
	if a == null:
		return
	if look.model=="pirate_woman":
		if speed<.25:
			if a.current_animation!="idle" or not a.is_playing():
				a.get_animation("idle").loop_mode=Animation.LOOP_LINEAR
				a.play("idle",.2)
			a.speed_scale=1.0
		else:
			if a.is_playing():
				a.seek(0.0,true)
				a.pause()
			var rigs:=root.find_children("*","Skeleton3D",true,false)
			if not rigs.is_empty():
				var skeleton:Skeleton3D=rigs[0]
				var phase:=float(Time.get_ticks_msec())*.006*clampf(speed/2.0,.6,1.6)
				for side in ["Left","Right"]:
					var swing:=sin(phase+(PI if side=="Right" else 0.0))
					for part in ["UpLeg","Leg"]:
						var b:=skeleton.find_bone(side+part)
						if b<0:continue
						var parent:=skeleton.get_bone_parent(b)
						var axis:=skeleton.get_bone_global_rest(parent).basis.inverse()*Vector3.RIGHT
						var delta:=Quaternion(axis.normalized(),swing*.42 if part=="UpLeg" else maxf(0.0,-swing)*.55)
						skeleton.set_bone_pose_rotation(b,delta*skeleton.get_bone_rest(b).basis.get_rotation_quaternion())
		return
	var pace: Vector2 = MODELS[look.model].pace
	var clip := "idle" if speed < 0.25 else ("walk" if speed < pace.x * 1.6 else "run")
	a.speed_scale = 1.0 if clip == "idle" else clampf(speed / (pace.x if clip == "walk" else pace.y), 0.4, 1.8)
	if a.current_animation != clip:
		a.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		a.play(clip, 0.2)

## Nur für die Charaktervorschau. Die alten Meshes besitzen kein Skelett;
## eine eigene Idle-Schleife erzeugt ruhiges Atmen und Gewichtsverlagerung.
## Die rigged Figuren behalten dagegen ihre originalen Idle-Clips.
static func preview_idle(root: Node3D, look: Dictionary) -> AnimationPlayer:
	var original := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if original:
		move(root, look, 0.0)
		return original
	var a := AnimationPlayer.new()
	a.name = "PreviewIdle"
	root.add_child(a)
	var lib := AnimationLibrary.new()
	var clip := Animation.new()
	clip.length = 5.2
	clip.loop_mode = Animation.LOOP_LINEAR
	var roll := clip.add_track(Animation.TYPE_VALUE)
	clip.track_set_path(roll, NodePath(".:rotation:z"))
	clip.track_set_interpolation_type(roll, Animation.INTERPOLATION_CUBIC)
	var breath := clip.add_track(Animation.TYPE_VALUE)
	clip.track_set_path(breath, NodePath(".:scale"))
	clip.track_set_interpolation_type(breath, Animation.INTERPOLATION_CUBIC)
	var rest := root.scale
	for i in 5:
		var t := float(i)*clip.length/4.0
		clip.track_insert_key(roll, t, [0.0, .014, 0.0, -.014, 0.0][i])
		clip.track_insert_key(breath, t, rest * [Vector3.ONE,Vector3(1.008,1.005,1.016),Vector3.ONE,Vector3(1.008,1.005,1.016),Vector3.ONE][i])
	lib.add_animation("idle",clip)
	a.add_animation_library("",lib)
	a.play("idle")
	return a

## Kopie des Modells ohne die Dreiecke der Fläche surface, die ganz in einem der Kästen liegen
static func _without(mesh: Mesh, surface: int, boxes: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(i)
		var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var keep := PackedInt32Array()
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			if i != surface or not boxes.any(func(b): return b.has_point(p[idx[t]]) and b.has_point(p[idx[t + 1]]) and b.has_point(p[idx[t + 2]])):
				keep.append_array(idx.slice(t, t + 3))
		if keep.is_empty():   # die ganze Fläche war der Hut
			continue
		a[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out


# The rigged characters use actual bent knees; the original unrigged meshes use
# the same per-character vertex material as their walking animation.
static func sit(root:Node3D,on:bool)->void:
	var rigs:=root.find_children("*","Skeleton3D",true,false)
	if not rigs.is_empty():
		var skeleton:Skeleton3D=rigs[0]
		var anim:=root.find_child("AnimationPlayer",true,false) as AnimationPlayer
		if anim:anim.stop()
		skeleton.reset_bone_poses()
		if on:
			for leg in ["Left","Right"]:
				for part in ["UpLeg","Leg"]:
					var bone:=skeleton.find_bone(leg+part)
					if bone<0:continue
					var parent:=skeleton.get_bone_parent(bone)
					var axis:=skeleton.get_bone_global_rest(parent).basis.inverse()*Vector3.RIGHT
					var delta:=Quaternion(axis.normalized(),deg_to_rad(83.0 if part=="UpLeg" else -83.0))
					skeleton.set_bone_pose_rotation(bone,delta*skeleton.get_bone_pose_rotation(bone))
	for mi in root.find_children("*","MeshInstance3D",true,false):
		for i in mi.mesh.get_surface_count():
			var mat:Material=mi.get_active_material(i)
			if mat is ShaderMaterial:mat.set_shader_parameter("seated",float(on))
