class_name Flag
extends Node3D
## Flagge eines Bündnisses neben seiner Basis, ohne Haus und Hängematte am Strand seiner Insel. Nur zum Ansehen, jeder Rechner stellt sie selbst auf. Das Bild zeichnet FlagFace.

const SIZE := Vector2(3.2, 2.0)
const MAST := 6.0
const WAVE := """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D cloth : source_color, filter_linear_mipmap;
void vertex() {
	float x = UV.x;
	VERTEX.z += sin(x * 7.0 - TIME * 4.2) * 0.16 * x + sin(x * 12.0 + UV.y * 3.0 - TIME * 6.0) * 0.04 * x;
	VERTEX.y -= 0.12 * x * x;
}
void fragment() {
	vec2 at = FRONT_FACING ? UV : vec2(1.0 - UV.x, UV.y);
	ALBEDO = texture(cloth, at).rgb * 0.7;   // in der prallen Sonne sollen die Farben nicht ausbleichen
	ROUGHNESS = 0.95;
	BACKLIGHT = ALBEDO * 0.6;
}"""

var face: Texture2D   # das fertige Tuch, siehe Game.flag_of
var crew := 0
var foe := false
var base := Vector3.INF   # Hängematte oder Haus, neben dem sie steht
var placed := false       # jemand hat sie hierher gestellt, siehe Game.srv_post
var tight := false        # nur dort war Platz, wo das Tuch einer Palme nahe kommt

func _ready() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.2, 0.12)
	wood.roughness = 0.9
	for e in [[0.055, 0.08, MAST, Vector3(0, MAST / 2 - 0.4, 0), 0.0], [0.03, 0.03, SIZE.x * 0.12, Vector3(0, MAST - 0.4, 0), 0.0]]:
		var m := CylinderMesh.new()
		m.top_radius = e[0]
		m.bottom_radius = e[1]
		m.height = e[2]
		m.material = wood
		var mast := MeshInstance3D.new()
		mast.mesh = m
		mast.position = e[3]
		add_child(mast)
	var s := Shader.new()
	s.code = CelLook.shader_code(WAVE)
	var cloth := ShaderMaterial.new()
	cloth.shader = s
	cloth.set_shader_parameter("cloth", face)
	var q := PlaneMesh.new()
	q.orientation = PlaneMesh.FACE_Z
	q.size = SIZE
	q.subdivide_width = 24
	q.subdivide_depth = 6
	q.material = cloth
	var sheet := MeshInstance3D.new()
	sheet.mesh = q
	sheet.position = Vector3(SIZE.x / 2 + 0.05, MAST - 0.55 - SIZE.y / 2, 0)
	add_child(sheet)
