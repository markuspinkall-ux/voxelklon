class_name Crate
## Die Holzkiste zum Selberbauen. An Land ist sie ein eigenes Ding, data sind ihre Fächer.
## Unter Deck gehört sie zum Schiff: data.boxes enthält [Nummer, Ort im Schiff, Richtung, Fächer] und geht mit ihm unter.

const SLOTS := 18
const BRINE_SLOTS := 20
const BRINE_SIZE := Vector3(.88,.95,.88)
const BRINE := "brine_barrel"
const STOVE := "cabin_stove"
const STOVE_SIZE := Vector3(.73,1.35,.61)
const CABIN_STOVE := Vector3(0,4.87,-8.70)
const COOK_SECONDS := 12.0

static func container(t: String) -> bool:
	return t in ["box",BRINE,STOVE]

static func kind(b: Array) -> String:
	return b[4] if b.size()>4 and b[4] in [BRINE,STOVE] else "box"

static func capacity(t: String) -> int:
	return 3 if t==STOVE else BRINE_SLOTS if t==BRINE else SLOTS

static func food(item:String)->bool:
	var d:Dictionary=Catalog.ITEMS.get(item,{})
	return not d.has("drunk") and (d.has("cooks") or (d.has("food") and d.food[0]>0))

static func accepts(t:String,item:String)->bool:
	return item=="" or (item!="gold" and (food(item) if t==BRINE else not food(item)))

const ABOARD := 8                              # so viele passen höchstens unter Deck
const SIZE := Vector3(1.0, 0.52, 0.55)
const REACH := 1.7
# Zwei Stellplätze neben dem Gang, vor Bett und Kartentisch der Kapitänskoje.
const CABIN_BRINE := [Vector3(-2.0,4.35,-5.55), Vector3(2.0,4.35,-5.55)]

static func cabin(deck: Vector3) -> bool:
	if deck.z > -4.25 or deck.z < -9.45 or absf(deck.x)>2.85:
		return false
	var floor_y := lerpf(3.99,5.08,clampf((-deck.z-4.1)/5.8,0.0,1.0))
	return absf(deck.y-floor_y)<.6

static func cabin_spot(want: Vector3, type:=BRINE) -> Vector3:
	if type==STOVE:return CABIN_STOVE
	return CABIN_BRINE[0] if want.distance_squared_to(CABIN_BRINE[0]) < want.distance_squared_to(CABIN_BRINE[1]) else CABIN_BRINE[1]

static func can_place_on_deck(item: String, deck: Vector3) -> bool:
	return container(item) and (cabin(deck) if item==STOVE else (deck.y < 3.0 or (item==BRINE and cabin(deck))))


## Verschiebt etwas zwischen Rucksack und Kiste. "swap" tauscht mit dem Mauszeiger, "out" holt einen Stapel
## in den Rucksack, "in" legt einen hinein. Liefert false, wenn sich nichts ändert.
static func move(inv: Inv, store: Array, op: String, i: int, type := "box") -> bool:
	if op in ["swap","in"]:
		var item := inv.item_at(Inv.HAND if op=="swap" else i)
		if not accepts(type,item):
			return false
	# Gold aus Beutefächern (auch eroberte Schiffe) direkt aufs Konto buchen.
	if op in ["swap", "out"] and i >= 0 and i < store.size() and store[i] != null and store[i][0] == "gold":
		inv.add("gold", int(store[i][1]))
		store[i] = null
		return true
	match op:
		"swap":
			if i < 0 or i >= store.size():
				return false
			var h = inv.slots[Inv.HAND]
			if h != null and store[i] != null and h[0] == store[i][0]:
				var n: int = mini(h[1], Inv.limit(h[0]) - store[i][1])
				store[i][1] += n
				inv.use_slot(Inv.HAND, n)
			else:
				inv.slots[Inv.HAND] = store[i]
				store[i] = h
		"out":
			if i < 0 or i >= store.size() or store[i] == null:
				return false
			var rest: int = inv.add(store[i][0], store[i][1])
			store[i] = [store[i][0], rest] if rest > 0 else null
		"in":
			if not inv.storage_slot(i) or inv.slots[i] == null:
				return false
			var item: String = inv.slots[i][0]
			var left := put(store, item, inv.slots[i][1])
			if left == inv.slots[i][1]:
				return false
			inv.use_slot(i, inv.slots[i][1] - left)
		_:
			return false
	return true

## Legt etwas in die Kiste und gibt zurück, was nicht mehr passt
static func put(store: Array, item: String, n: int) -> int:
	if item == "gold":
		return n
	for fresh in [false, true]:
		for k in store.size():
			if n > 0 and ((fresh and store[k] == null) or (not fresh and store[k] != null and store[k][0] == item)):
				var had: int = 0 if fresh else store[k][1]
				var more := mini(n, Inv.limit(item) - had)
				if more > 0:
					store[k] = [item, had + more]
					n -= more
	return n

static func empty(store) -> bool:
	return not store is Array or store.all(func(s): return s == null)

static func find(ship: Thing, nr: int) -> int:
	var list: Array = ship.data.get("boxes", [])
	for i in list.size():
		if list[i][0] == nr:
			return i
	return -1

## Die Kiste unter Deck, vor der man steht und auf die man schaut, sonst 0. way: Blickrichtung im Schiff
static func facing(ship: Thing, deck: Vector3, way: Vector3) -> int:
	if deck.y > 3.0 and not cabin(deck):
		return 0
	var best := 0
	var most := 0.72
	for b in ship.data.get("boxes", []):
		if (b[1].y>3.0)!=cabin(deck) or absf(b[1].y-deck.y)>1.2:
			continue
		var d := Vector2(b[1].x - deck.x, b[1].z - deck.z)
		if d.length() > REACH:
			continue
		var fit := 1.0 if d.length() < 0.5 else d.normalized().dot(Vector2(way.x, way.z).normalized())
		if fit > most:
			most = fit
			best = b[0]
	return best

## Warum die Kiste hier nicht stehen kann, sonst "". at: Ort im Schiff
static func room(ship: Thing, at: Vector3, yaw: float, type := "box") -> String:
	var boxes: Array = ship.data.get("boxes", [])
	if at.y > 3.0:
		if type not in [BRINE,STOVE] or at.distance_to(cabin_spot(at,type))>.05:
			return "In der Kapitänskajüte nur markierte Stellplätze nutzen."
		if boxes.any(func(b):return b[1].distance_to(at)<.9):
			return "Dieser Stellplatz ist belegt."
		return ""
	if boxes.filter(func(b):return b[1].y<3.0).size() >= ABOARD:
		return "Unter Deck ist kein Platz für noch eine Kiste."
	var half := box(yaw,type) / 2.0
	var a := Rect2(at.x - half.x, at.z - half.z, half.x * 2.0, half.z * 2.0)
	for z in [a.position.y, a.end.y]:
		var wide := _wide(z)
		if a.position.x < -wide or a.end.x > wide:
			return "Hier ist die Bordwand im Weg."
	var h := ShipDeck.HATCH
	var solid := [Rect2(-0.75, h.position.y - 0.1, 1.5, h.size.y + 1.0), Rect2(-0.4, -1.35, 0.8, 0.8), _spot(ShipDeck.STORE, 0.6, 0.55), _spot(ShipDeck.BENCH, 0.8, 0.55)]
	for g in ShipDeck.GUNS:
		solid.append(_spot(g, 1.0, 0.5))
	for b in boxes:
		if b[1].y>3.0:continue
		var s := box(b[2],kind(b)) / 2.0
		solid.append(_spot(b[1], s.x, s.z))
	return "Hier steht schon etwas." if solid.any(func(r): return r.intersects(a)) else ""

static func _spot(p: Vector3, x: float, z: float) -> Rect2:
	return Rect2(p.x - x, p.z - z, x * 2.0, z * 2.0)

## Größe der Kiste im Schiff, sie steht immer längs oder quer
static func box(yaw: float, type := "box") -> Vector3:
	if type==STOVE:return STOVE_SIZE
	if type == BRINE:
		return BRINE_SIZE
	return Vector3(SIZE.z, SIZE.y, SIZE.x) if absf(sin(yaw)) > 0.7 else SIZE

static func _wide(z: float) -> float:
	var l := ShipDeck.BILGE
	if z > l[0][0] or z < l[-1][0]:
		return 0.0
	for i in l.size() - 1:
		if z >= l[i + 1][0]:
			return lerpf(l[i + 1][1], l[i][1], (z - l[i + 1][0]) / (l[i][0] - l[i + 1][0]))
	return 0.0

# Original textured, open barrel. The lid uses its own original wooden floor
# geometry, leaning against the back; the liquid fills the recessed opening.
static var lid_mesh: ArrayMesh
static var brine_mesh: CylinderMesh
static func brine_model() -> Node3D:
	var root := Catalog.scene("flotsam#barrel")
	var barrel := root.find_child("barrel",true,false) as MeshInstance3D
	if lid_mesh==null and barrel:
		var arrays := barrel.mesh.surface_get_arrays(0)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var cap:=PackedInt32Array()
		for i in range(0,indices.size(),3):
			var tri:=indices.slice(i,i+3)
			if absf(vertices[tri[0]].y-.0791)<.001 and absf(vertices[tri[1]].y-.0791)<.001 and absf(vertices[tri[2]].y-.0791)<.001:
				cap.append_array(tri)
		if not cap.is_empty():
			var st:=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in cap:
				st.set_uv(arrays[Mesh.ARRAY_TEX_UV][i])
				st.set_normal(arrays[Mesh.ARRAY_NORMAL][i])
				st.add_vertex(vertices[i]-Vector3.UP*.0791)
			lid_mesh=st.commit()
			lid_mesh.surface_set_material(0,barrel.mesh.surface_get_material(0))
	if lid_mesh:
		var lid:=MeshInstance3D.new()
		lid.name="OpenLid"
		lid.mesh=lid_mesh
		lid.rotation.x=-1.38
		lid.position=Vector3(0,.51,-.42)
		root.add_child(lid)
	if brine_mesh==null:
		brine_mesh=CylinderMesh.new()
		brine_mesh.top_radius=.319
		brine_mesh.bottom_radius=.319
		brine_mesh.height=.012
		brine_mesh.radial_segments=24
		var liquid:=StandardMaterial3D.new()
		liquid.albedo_color=Color(.42,.58,.55)
		liquid.roughness=.19
		liquid.metallic_specular=.8
		var noise:=FastNoiseLite.new()
		noise.frequency=.12
		var ripple:=NoiseTexture2D.new()
		ripple.width=128
		ripple.height=128
		ripple.noise=noise
		ripple.seamless=true
		ripple.as_normal_map=true
		ripple.bump_strength=1.5
		liquid.normal_enabled=true
		liquid.normal_texture=ripple
		liquid.normal_scale=.25
		brine_mesh.material=liquid
	var water:=MeshInstance3D.new()
	water.name="SaltBrine"
	water.set_meta("cel_keep", true)
	water.mesh=brine_mesh
	water.position.y=.90
	root.add_child(water)
	return root

# --- Risse ---------------------------------------------------------------------------

const CRACKS := """
shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
uniform float worn = 0.0;
varying vec3 at;
varying vec3 dir;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dir = abs(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz));
}
void fragment() {
	vec2 uv = dir.y > dir.x && dir.y > dir.z ? at.xz : (dir.x > dir.z ? at.zy : at.xy);
	float wide = 0.12 + worn * 0.16;
	float line = 1.0 - smoothstep(wide * 0.45, wide, texture(cells, uv * 0.42).r);
	float where = smoothstep(0.75 - worn, 1.0 - worn, texture(cells, uv * 0.09 + 0.3).r);
	ALBEDO = vec3(0.035, 0.025, 0.02);
	ROUGHNESS = 1.0;
	ALPHA = line * where * 0.92;
}
"""
static var cells: NoiseTexture2D

## Material für die Risse. worn: Anteil der Schläge, die es schon abbekommen hat
static func cracks(worn: float) -> ShaderMaterial:
	if cells == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		n.frequency = 0.02
		n.domain_warp_enabled = true
		n.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_NONE
		n.domain_warp_amplitude = 18.0
		n.domain_warp_frequency = 0.03
		cells = NoiseTexture2D.new()
		cells.width = 512
		cells.height = 512
		cells.seamless = true
		cells.generate_mipmaps = true
		cells.noise = n
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = CRACKS
	m.set_shader_parameter("cells", cells)
	m.set_shader_parameter("worn", worn)
	return m

# Three dedicated slots: fuel, raw food, output. Never insert into output.
static func stove_move(inv:Inv,slots:Array,op:String,i:int)->bool:
	if op=="out":return move(inv,slots,op,i)
	var item:=inv.item_at(Inv.HAND if op=="swap" else i)
	var target:=0 if item=="wood" else 1 if Catalog.ITEMS.get(item,{}).has("cooks") else -1
	if op=="swap":
		if item=="":return move(inv,slots,"swap",i)
		if target<0 or i!=target:return false
		# Use a single-slot view to bypass the ordinary crate food restriction.
		var one:Array=[slots[i]]
		if not move(inv,one,"swap",0,BRINE if i==1 else "box"):return false
		slots[i]=one[0]
		return true
	if op=="in" and target>=0 and inv.storage_slot(i):
		var single:Array=[slots[target]]
		var left:=put(single,item,inv.slots[i][1])
		if left==inv.slots[i][1]:return false
		inv.use_slot(i,inv.slots[i][1]-left)
		slots[target]=single[0]
		return true
	return false

static func stove_model()->Node3D:
	var root:=Node3D.new()
	var m:=Catalog.scene(STOVE)
	m.scale=Vector3.ONE*.70
	m.position.y=.663
	root.add_child(m)
	var glow:=OmniLight3D.new()
	glow.name="FireGlow"
	glow.position=Vector3(0,.35,.3)
	glow.light_color=Color(1,.38,.09)
	glow.light_energy=.45
	glow.omni_range=2.1
	glow.visible=false
	root.add_child(glow)
	return root

# One log per completed portion. No fuel or food is consumed until a full
# cooking cycle can finish; leftover time is persisted in the ship save.
static func stove_active(slots:Array)->bool:
	if slots.size()!=3:return false
	var fuel=slots[0]
	var raw=slots[1]
	if fuel==null or fuel[0]!="wood" or raw==null:return false
	var cooked:String=Catalog.ITEMS.get(raw[0],{}).get("cooks","")
	return cooked!="" and (slots[2]==null or (slots[2][0]==cooked and slots[2][1]<Inv.limit(cooked)))

static func stove_tick(entry:Array,dt:float)->bool:
	var slots:Array=entry[3]
	if not stove_active(slots):return false
	if entry.size()<6:entry.append(0.0)
	var cooked:String=Catalog.ITEMS[slots[1][0]].cooks
	entry[5]+=dt
	if entry[5]<COOK_SECONDS:return false
	entry[5]=0.0
	for i in [0,1]:
		slots[i][1]-=1
		if slots[i][1]<=0:slots[i]=null
	if slots[2]==null:slots[2]=[cooked,1]
	else:slots[2][1]+=1
	return true
