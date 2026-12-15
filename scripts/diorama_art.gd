extends Node3D
## Модели состоят из настоящих 3D-мешей. Мировые координаты правил —
## Vector2(x, z), высота рисунка меняется независимо от записи.
const FLOOR := Color("#546b84")
const STRUCTURE := Color("#304d67")
const METAL := Color("#72859a")
const AQUA := Color("#41d9d4")
const AMBER := Color("#efb92f")
const INK := Color("#102b3d")
const RUBBER := Color("#222d37")
const Layout = preload("res://scripts/diorama_layout.gd")
const Detail = preload("res://scripts/river_detail.gd")
var detail := Detail.new()
var panels: Array[Node3D] = []
var relays: Array[Node3D] = []
var middle_link: Node3D
var skating_mix := 0.0
var cue_ring: MeshInstance3D
const Garden = preload("res://scripts/garden_flora.gd")
var flora: Garden
var map: Layout
var legs: Array[Node3D] = []
var wings: Array[Node3D] = []
var wheels: Array[Node3D] = []
var cabin: Node3D
var torso: Node3D
var saucer: Node3D
var shadow: MeshInstance3D
var reticle: MeshInstance3D
var contact: MeshInstance3D
var signals: Array[MeshInstance3D] = []
var spans: Array[Node3D] = []
var elevator: Node3D
const ClockTower = preload("res://scripts/clock_tower.gd")
var clock: ClockTower
const IceBay = preload("res://scripts/ice_bay.gd")
var bay: IceBay
const NightPort = preload("res://scripts/night_port.gd")
var harbor: NightPort
var lift_signal: MeshInstance3D
var lift_ticks: Array[MeshInstance3D] = []
var sea: MeshInstance3D
var sunlight: DirectionalLight3D
var deck: Node3D
var return_deck: Node3D
var duck: Node3D
var drone: Node3D
var beacon: Node3D
var plates: Array[MeshInstance3D] = []
var dots := Node3D.new()
var camera := Camera3D.new()
var rope: MeshInstance3D
var plate_idle: StandardMaterial3D
var plate_lit: StandardMaterial3D
var target_marker: MeshInstance3D

func material(color: Color, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.72
	if glow:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 0.45
	return m

func mesh(parent: Node3D, shape: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = shape
	n.position = pos
	n.material_override = material(color)
	parent.add_child(n)
	return n

func box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return mesh(parent,shape,pos,color)

func bevel_box(parent: Node3D,pos: Vector3,size: Vector3,color: Color,bevel := 0.045) -> MeshInstance3D:
	# Четыре восьмиугольных сечения образуют скошенные кромки корпуса.
	# Размеры совпадают с габаритами меша и его статического коллайдера.
	var b := minf(bevel,minf(size.x,minf(size.y,size.z))*0.24)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for level in [0,1,2,3]:
		var inset := b if level in [0,3] else 0.0
		var hx := size.x*0.5-inset
		var hz := size.z*0.5-inset
		var corner := b*0.5 if level in [0,3] else b
		var y: float = [-size.y*0.5,-size.y*0.5+b,size.y*0.5-b,size.y*0.5][level]
		rings.append(PackedVector3Array([
			Vector3(-hx+corner,y,-hz),Vector3(hx-corner,y,-hz),
			Vector3(hx,y,-hz+corner),Vector3(hx,y,hz-corner),
			Vector3(hx-corner,y,hz),Vector3(-hx+corner,y,hz),
			Vector3(-hx,y,hz-corner),Vector3(-hx,y,-hz+corner)]))
	for row in 3:
		for i in 8:
			var j := (i+1)%8
			face(surface,rings[row][i],rings[row][j],rings[row+1][j])
			face(surface,rings[row][i],rings[row+1][j],rings[row+1][i])
	for cap in [0,3]:
		var center := Vector3(0,rings[cap][0].y,0)
		for i in 8:
			face(surface,center,rings[cap][i],rings[cap][(i+1)%8])
	return mesh(parent,surface.commit(),pos,color)

func face(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3) -> void:
	var normal := (b-a).cross(c-a).normalized()
	var outward := normal.dot((a+b+c)/3)>0
	if not outward:
		normal = -normal
	# Godot использует обход по часовой стрелке для лицевой стороны.
	var vertices := [a,c,b] if outward else [a,b,c]
	for vertex: Vector3 in vertices:
		surface.set_normal(normal)
		surface.add_vertex(vertex)

func ball(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = 0.5
	shape.height = 1
	shape.radial_segments = 24
	shape.rings = 12
	var n := mesh(parent,shape,pos,color)
	n.scale = size
	return n

func cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color,segments := 32) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = height
	shape.radial_segments = segments
	return mesh(parent,shape,pos,color)

func ring(parent: Node3D, pos: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var shape := TorusMesh.new()
	shape.inner_radius = radius-0.025
	shape.outer_radius = radius+0.025
	shape.rings = 32
	shape.ring_segments = 8
	return mesh(parent,shape,pos,color)

func group(parent: Node3D,pos := Vector3.ZERO) -> Node3D:
	var pivot := Node3D.new()
	parent.add_child(pivot)
	pivot.position = pos
	return pivot

func build(layout: Layout,own_environment := true) -> void:
	map = layout
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var turn := map.pad_a
	var hold := map.pad_b
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Detail.COLORS[map.id]
	env.environment.fog_enabled = true
	env.environment.fog_mode = Environment.FOG_MODE_DEPTH
	env.environment.fog_depth_begin = 20.0
	env.environment.fog_depth_end = 31.0
	env.environment.fog_density = 0.88
	env.environment.fog_depth_curve = 1.65
	env.environment.fog_light_color = Detail.COLORS[map.id].lightened(0.13)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#a5bdd6")
	env.environment.ambient_light_energy = 0.48
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if own_environment: add_child(env)
	else: env.free()
	var sun := DirectionalLight3D.new()
	sunlight = sun
	sun.rotation_degrees = Vector3(-55,-35,0)
	sun.light_color = Color("#e0e9fb")
	sun.light_energy = 0.40
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 35
	sun.shadow_blur = 3
	add_child(sun)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 10.1
	camera.position = Vector3(8.5,12,16)
	add_child(camera)
	camera.look_at(Vector3(0,0,0.1))
	if map.id>0:
		camera.position.y += 0.60
		camera.size = 10.65
	if map.id==Layout.PORT:
		camera.position.y += 0.54
		camera.size = 11.6
		sun.light_color = Color("#cddaff")
		env.environment.fog_depth_begin = 23.0
	camera.current = true
	var water := box(self,Vector3(0,-1.02,0),Vector3(70,0.15,70),Color("#377c80"))
	sea = water
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_burley;
varying vec3 world_pos;
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 grid = vec2(world_pos.x*0.65+TIME*0.025,world_pos.z*0.9);
	vec2 cell = floor(grid);
	vec2 uv = fract(grid);
	float seed = fract(sin(dot(cell,vec2(12.9898,78.233)))*43758.5453);
	float streak = (1.0-smoothstep(0.015,0.04,abs(uv.y-0.45-seed*0.15)))
		*smoothstep(0.12,0.25,uv.x)*(1.0-smoothstep(0.65,0.82,uv.x))*step(0.5,seed);
	ALBEDO = vec3(0.012,0.19,0.24)+vec3(0.0,0.18,0.23)*streak;
	EMISSION = vec3(0.0,0.10,0.14)*streak;
	ROUGHNESS = 0.50;
}
"""
	var wm := ShaderMaterial.new()
	wm.shader = shader
	water.material_override = wm
	if map.id==1: flora = Garden.new(self)
	if map.id==Layout.ICE: bay = IceBay.new(self)
	detail.build(self)
	if map.id==Layout.PORT: harbor = NightPort.new(self)
	if map.id==0: build_station()
	else: build_heights()
	for pos in [turn,hold]:
		bevel_box(self,Vector3(pos.x,0.055,pos.y),Vector3(0.94,0.10,0.94),STRUCTURE)
		var plate := bevel_box(self,Vector3(pos.x,0.14,pos.y),Vector3(0.76,0.12,0.76),Color("#b77e26"))
		plates.append(plate)
		var signal_ring := ring(self,Vector3(pos.x,0.127,pos.y),0.51,AQUA)
		signal_ring.material_override = material(AQUA,true)
		signals.append(signal_ring)
	# Геометрические знаки различают поворот и удержание без надписей.
	if map.id==0:
		box(plates[0],Vector3(0,0.065,0),Vector3(0.30,0.025,0.06),AMBER)
		box(plates[0],Vector3(0.15,0.065,-0.08),Vector3(0.06,0.025,0.20),AMBER)
		for x in [-3.1,-2.4,-1.7,1.8,2.5,3.2]:
			ball(self,Vector3(x,0.09,0),Vector3.ONE*0.055,Color("#cba950"))
	else:
		box(plates[0],Vector3(0,0.065,0),Vector3(0.07,0.025,0.30),AMBER)
	for dx in [-0.09,0.09]:
		box(plates[1],Vector3(dx,0.065,0),Vector3(0.06,0.025,0.27),AMBER)
	# Видимая связь пульта поворота и механизма, затем пульта фиксации.
	for i in 12:
		var point := turn.lerp(hold,float(i)/11)
		ball(self,Vector3(point.x,0.07,point.y),Vector3.ONE*0.045,AQUA)
	ring(self,Vector3(map.home.x,0.07,map.home.y),0.55,AQUA)
	box(self,Vector3(map.home.x,0.08,map.home.y),Vector3(0.42,0.02,0.09),AQUA)
	box(self,Vector3(map.home.x,0.08,map.home.y),Vector3(0.09,0.02,0.42),AQUA)
	duck = make_duck()
	drone = make_drone()
	beacon = make_beacon() if map.id==Layout.PORT else make_relay()
	add_child(dots)
	rope = box(self,Vector3.ZERO,Vector3.ONE,AMBER)
	rope.visible = false
	plate_idle = material(Color("#b77e26"))
	plate_lit = material(Color("#238e98"),true)
	target_marker = ring(self,Vector3.ZERO,0.19,AMBER)
	target_marker.visible = false
	cue_ring = ring(self,Vector3.ZERO,0.54,AMBER)
	cue_ring.material_override = material(AMBER,true)
	cue_ring.hide()

func build_station() -> void:
	for x in [-3.6,3.6]:
		bevel_box(self,Vector3(x,-0.83,0),Vector3(4.6,1.5,6.2),Color("#223d54"),0.12)
		bevel_box(self,Vector3(x,-0.18,0),Vector3(4.6,0.35,6.2),STRUCTURE,0.07)
		bevel_box(self,Vector3(x,-0.025,0),Vector3(4.65,0.12,6.25),FLOOR,0.035)
		for z in [-2.5,-1.25,0.0,1.25,2.5]:
			box(self,Vector3(x,0.039,z),Vector3(4.4,0.006,0.012),Color("#3c556d"))
		architecture(x)
		for z in [1.2,2.3]:
			vent(Vector3(x+(-1.3 if x<0 else 1.3),0.05,z))
	deck = Node3D.new()
	add_child(deck)
	cylinder(deck,Vector3(0,-0.30,0),0.55,0.45,INK)
	bevel_box(deck,Vector3(0,-0.12,0),Vector3(3.0,0.24,1.05),STRUCTURE)
	box(deck,Vector3(0,0.02,0),Vector3(3.0,0.08,1.05),METAL)
	for x in range(-6,7):
		box(deck,Vector3(x*0.21,0.065,0),Vector3(0.014,0.01,0.9),STRUCTURE)
	for z in [-0.48,0.48]:
		box(deck,Vector3(0,0.09,z),Vector3(2.95,0.035,0.04),AMBER)
	return_deck = Node3D.new()
	return_deck.position.z = 2.3
	add_child(return_deck)
	bevel_box(return_deck,Vector3(0,-0.1,0),Vector3(3.1,0.2,0.9),METAL)
	for x in [-0.9,0.0,0.9]:
		box(return_deck,Vector3(x,0.035,0),Vector3(0.12,0.02,0.15),AQUA)

func build_heights() -> void:
	var garden := map.id==1
	if map.id==2: clock = ClockTower.new(self)
	var trim := Color("#4da6a0") if garden else Color("#bc8043")
	var stone := FLOOR
	if map.id==Layout.ICE:
		stone = Color("#6894ad")
		trim = Color("#94d2de")
	elif map.id==Layout.PORT:
		stone = Color("#5b6086")
		trim = Color("#c18763")
	for side in [-1,1]:
		var y := 0.0 if side<0 else map.top
		var x: float = side*3.95
		# Слои башен продолжаются до воды, контрастные карнизы отмечают этажи.
		bevel_box(self,Vector3(x,(y-1.25)/2,0),Vector3(3.7,y+1.05,6.0),Color("#213d58"),0.18)
		for border in [-0.38,-0.17]:
			bevel_box(self,Vector3(x,y+border,0),Vector3(3.87,0.09,6.11),trim)
		bevel_box(self,Vector3(x,y-0.09,0),Vector3(3.9,0.25,6.2),stone,0.05)
		for z in [-2,-1,0,1,2]:
			box(self,Vector3(x,y+0.039,z),Vector3(3.72,0.007,0.013),STRUCTURE)
		for dx in [-1.4,-0.7,0,0.7,1.4]:
			bevel_box(self,Vector3(x+dx,(y-1.44)/2,2.99),Vector3(0.25,y+0.55,0.23),STRUCTURE)
		if garden:
			var types := [2,0,1] if side<0 else [4,1,2]
			for i in 3:
				flora.grow(Vector3(x-1.30+i*1.27,y,-2.61),[0.90,1.12,0.82][i],types[i])
			flora.grow(Vector3(side*5.45,y,1.64),1.01,3)
		elif map.id==Layout.ICE:
			for i in 3:
				ice_cluster(Vector3(x-1.28+1.23*i,y,-2.61),1.28+cos(i*3.4)*0.46)
			ice_cluster(Vector3(side*5.42,y,1.49),0.83)
		elif map.id==Layout.PORT:
			harbor.lighthouse(Vector3(x+side*1.08,y,-2.57),side<0)
			for i in 4:
				var p := Vector3(x+side*(i*0.49-1.46),y,-2.65)
				cylinder(self,p+Vector3.UP*0.18,0.12,0.36,INK,8).create_trimesh_collision()
				cylinder(self,p+Vector3.UP*0.39,0.10,0.07,AMBER,8).material_override = material(AMBER,true)
		else:
			clock.bank(Vector3(x,y,-2.65),side)
	# Пролёты поворачиваются в плоскости склона. Их высота совпадает с map.height.
	for second in [false,true]:
		var a := map.half if second else -Layout.EDGE
		var b := Layout.EDGE if second else -map.half
		var z := map.exit_z if second else map.entry
		var part := ramp(a,b,map.ramp_height(a,second),map.ramp_height(b,second),z,1.07,AMBER)
		spans.append(part)
	if map.id==Layout.PORT:
		return_deck = group(self)
		for i in 4:
			var x := 1.0-i
			var segment := ramp(x,x+1,map.top*(x+2)/4,map.top*(x+3)/4,Layout.RETURN,1.0,AQUA)
			panels.append(segment)
			var relay := group(self)
			cylinder(relay,Vector3.ZERO,0.23,0.23,INK,10)
			cylinder(relay,Vector3.UP*0.13,0.21,0.09,AMBER,10)
			cylinder(relay,Vector3.UP*0.25,0.055,0.23,METAL,8)
			ring(relay,Vector3.UP*0.47,0.15,AMBER).rotation = Vector3(PI/2,0.49,0)
			ball(relay,Vector3.UP*0.47,Vector3.ONE*0.14,AQUA).material_override = material(AQUA,true)
			relays.append(relay)
	else:
		return_deck = ramp(-Layout.EDGE,Layout.EDGE,0,map.top,Layout.RETURN,1.0,AQUA)
	elevator = group(self)
	var depth := 3.28 if garden or map.id==Layout.ICE else (1.63 if map.id==Layout.PORT else 2.1)
	if map.split_path():
		middle_link = group(elevator)
		for side in [-1,1]:
			var z: float = side*0.99
			bevel_box(elevator,Vector3(0,-0.12,z),Vector3(map.half*2,0.30,1.30),METAL)
			bevel_box(elevator,Vector3(0,-0.31,z),Vector3(map.half*2-0.03,0.09,1.25),trim)
			bevel_box(elevator,Vector3(0,-1.23,z),Vector3(1.19,1.9,1.08),STRUCTURE)
			if garden: bevel_box(elevator,Vector3(0,0.04,z),Vector3(1.19,0.035,1.18),Color("#73959c"))
		bevel_box(middle_link,Vector3(0,-0.07,0),Vector3(map.half*2,0.23,0.68),STRUCTURE)
		for dx in [-0.11,0.11]:
			box(middle_link,Vector3(dx,0.067,0),Vector3(0.065,0.025,0.34),AMBER)
		for side in [-1,1]:
			box(middle_link,Vector3(side*(map.half-0.06),0.068,0),Vector3(0.075,0.03,0.64),AMBER)
			for dx in [-0.09,0.09]:
				var arrow := box(elevator,Vector3(dx,0.082,side*0.95),Vector3(0.24,0.02,0.06),AMBER if garden else STRUCTURE)
				arrow.rotation.y = signf(dx)*(0.63 if garden else -0.63)
	else:
		bevel_box(elevator,Vector3(0,-0.12,0),Vector3(map.half*2,0.30,depth),METAL)
		bevel_box(elevator,Vector3(0,-0.31,0),Vector3(map.half*2-0.03,0.09,depth-0.06),trim)
	if bay: bay.rink()
	elif map.id==Layout.PORT: ferry()
	elif garden:
		for side in [-1,1]:
			for i in 3:
				var pos := Vector3(side*(0.6+i*0.52),-0.38+i*0.34,-2.23)
				cylinder(self,pos-Vector3.UP*0.7,0.36,1.4,STRUCTURE,8)
				flora.grow(pos,0.53+0.083*i,2 if i==1 else (0 if side<0 else 4))
	else:
		cylinder(elevator,Vector3(0,-1.96,0),0.76,3.3,STRUCTURE,12)
		for i in 5:
			cylinder(elevator,Vector3(0,-0.56-i*0.48,0),0.80,0.085,trim,12)
		lift_signal = ring(elevator,Vector3(0,0.066,0),0.78,AMBER)
		for i in 12:
			var angle := i*TAU/12
			var light := box(elevator,Vector3(0,0.065,-0.65).rotated(Vector3.UP,angle),Vector3(0.13,0.035,0.065),AMBER)
			light.rotation.y = angle
			lift_ticks.append(light)
		for x in [-0.86,0.86]:
			bevel_box(self,Vector3(x,0.84,-1.23),Vector3(0.23,3.67,0.25),STRUCTURE)
			box(self,Vector3(x,1.22,-1.09),Vector3(0.044,2.52,0.025),AMBER)
			for i in 6:
				box(self,Vector3(x,i*map.top/5,-1.08),Vector3(0.16,0.04,0.035),METAL)

func ice_cluster(pos: Vector3,h: float) -> void:
	var chunk := group(self,pos)
	cylinder(chunk,Vector3(0,0.12,0),0.44,0.24,Color("#a8d7e2"),7).create_trimesh_collision()
	for i in 3:
		var height := h*(1.0 if i==1 else 0.6)
		var shard := group(chunk,Vector3((i-1)*0.23,0.16,0.08 if i==2 else -0.07))
		shard.rotation.z = (1-i)*0.26
		cylinder(shard,Vector3(0,height*0.36,0),0.19,height*0.72,Color("#57a9c7"),5)
		var tip := cylinder(shard,Vector3(0,height*0.86,0),0.19,height*0.28,Color("#c4eff1"),5)
		tip.mesh.top_radius = 0.015

func ferry() -> void:
	# Высота и положение судна вычисляются из одного параметра пути.
	bevel_box(elevator,Vector3(0,-0.42,0),Vector3(1.38,0.28,1.25),INK)
	for side in [-1,1]:
		bevel_box(elevator,Vector3(0,-0.22,side*0.76),Vector3(1.76,0.32,0.18),Color("#b06b4d"))
		box(elevator,Vector3(0,0.051,side*0.75),Vector3(1.55,0.04,0.06),AMBER)
		for x in [-0.74,0.74]:
			var lamp := cylinder(elevator,Vector3(x,0.135,side*0.68),0.063,0.20,AQUA,8)
			lamp.material_override = material(AQUA,true)
	lift_signal = ring(elevator,Vector3(0,0.075,0),0.53,AMBER)
	for i in 10:
		var pos := Vector3(0,0.08,-0.42).rotated(Vector3.UP,i*TAU/10)
		lift_ticks.append(cylinder(elevator,pos,0.039,0.024,AMBER,6))
	for i in 9:
		var t := i/8.0
		for side in [-1,1]:
			var p := Vector3(side*0.56,t*map.top-0.36,lerpf(map.entry,map.exit_z,t))
			ball(self,p,Vector3.ONE*0.085,AQUA).material_override = material(AQUA,true)

func ramp(a: float,b: float,y0: float,y1: float,z: float,width: float,trim: Color) -> Node3D:
	var path := Vector2(b-a,y1-y0)
	var length := path.length()
	var n := group(self,Vector3((a+b)/2,(y0+y1)/2,z))
	n.rotation.z = path.angle()
	bevel_box(n,Vector3(0,-0.10,0),Vector3(length,0.25,width),STRUCTURE)
	if bay and z!=Layout.RETURN:
		bay.sheet(n,Vector3(0,0.023,0),Vector3(length,0.069,width-0.11))
	else:
		var count := ceili(length/0.24)
		for i in count:
			var step := length/count
			box(n,Vector3((i+0.5)*step-length/2,0.033,0),Vector3(step-0.012,0.042,width-0.1),METAL)
	for side in [-1,1]:
		box(n,Vector3(0,0.053,side*(width/2-0.042)),Vector3(length,0.044,0.072),trim)
	return n

func architecture(x: float) -> void:
	# Скошенные синие стойки и сигнальные полосы насосной станции.
	for dx in [-0.7,0.7]:
		bevel_box(self,Vector3(x+dx,0.85,-2.75),Vector3(0.3,1.7,0.55),STRUCTURE).create_trimesh_collision()
		box(self,Vector3(x+dx,0.53,-2.455),Vector3(0.28,0.055,0.022),AMBER)
	bevel_box(self,Vector3(x,1.72,-2.75),Vector3(1.7,0.28,0.65),FLOOR).create_trimesh_collision()
	for dx in [-0.48,0.0,0.48]:
		box(self,Vector3(x+dx,0.3,-2.84),Vector3(0.12,0.6,0.13),METAL).create_trimesh_collision()
	cylinder(self,Vector3(x+1.25,0.48,-1.75),0.22,0.96,STRUCTURE,8).create_trimesh_collision()
	cylinder(self,Vector3(x+1.25,0.99,-1.75),0.28,0.09,FLOOR,8).create_trimesh_collision()

func vent(pos: Vector3) -> void:
	# Низкие вентиляционные кожухи в пределах прежней зоны препятствия.
	bevel_box(self,pos+Vector3(0,0.12,0),Vector3(0.40,0.24,0.40),STRUCTURE).create_trimesh_collision()
	for z in [-0.10,0.0,0.10]:
		box(self,pos+Vector3(0,0.245,z),Vector3(0.27,0.012,0.035),INK)

func make_duck() -> Node3D:
	var n := Node3D.new()
	add_child(n)
	torso = group(n)
	var shell := Color("#e6b51a")
	var orange := Color("#e7861f")
	bevel_box(torso,Vector3(0,0.37,0),Vector3(0.36,0.32,0.34),shell,0.035)
	cylinder(torso,Vector3(0,0.56,0),0.09,0.10,METAL,8)
	bevel_box(torso,Vector3(0.035,0.79,0),Vector3(0.56,0.52,0.53),shell,0.065)
	# Лицевая панель смотрит вдоль +X, так же, как направление движения.
	bevel_box(torso,Vector3(0.321,0.82,0),Vector3(0.035,0.20,0.42),INK,0.007)
	for z in [-0.12,0.12]:
		var eye := bevel_box(torso,Vector3(0.347,0.83,z),Vector3(0.018,0.085,0.065),AQUA,0.004)
		eye.material_override = material(AQUA,true)
	bevel_box(torso,Vector3(0.375,0.66,0),Vector3(0.29,0.12,0.37),orange,0.035)
	for z in [-0.23,0.23]:
		var wing := bevel_box(torso,Vector3(0,0.37,z),Vector3(0.17,0.25,0.13),Color("#58677a"),0.025)
		wings.append(wing)
		wing.rotation.x = -signf(z)*0.28
	for z in [-0.16,0.16]:
		var leg := group(n,Vector3(0,0,z))
		legs.append(leg)
		box(leg,Vector3(0,0.16,0),Vector3(0.065,0.18,0.07),METAL)
		bevel_box(leg,Vector3(0.07,0.045,0),Vector3(0.29,0.08,0.17),orange,0.018)
	ring(n,Vector3(0,0.015,0),0.32,AMBER)
	return n

func make_drone() -> Node3D:
	var n := Node3D.new()
	add_child(n)
	saucer = group(n)
	# Широкий обод, фонари и тёмный купол с бликом.
	var shell := cylinder(saucer,Vector3.ZERO,0.51,0.16,Color("#1a929b"),16)
	shell.mesh.top_radius = 0.31
	cylinder(saucer,Vector3(0,-0.105,0),0.46,0.07,INK,16)
	cylinder(saucer,Vector3(0,-0.075,0),0.515,0.038,AQUA,16).material_override = material(AQUA,true)
	cylinder(saucer,Vector3(0,-0.165,0),0.24,0.09,METAL,12)
	ring(saucer,Vector3(0,0.09,0),0.27,Color("#98dedc"))
	ball(saucer,Vector3(0,0.085,0),Vector3(0.51,0.45,0.51),Color("#12425a"))
	ball(saucer,Vector3(0.035,0.24,0.15),Vector3(0.11,0.055,0.065),Color("#a8ffed"))
	for i in 8:
		var pos := Vector3(0.402,0.025,0).rotated(Vector3.UP,i*TAU/8)
		ball(saucer,pos,Vector3.ONE*0.081,AMBER).material_override = material(AMBER,true)
	# Тень лежит под центром Шайбы даже при боковом освещении.
	shadow = cylinder(self,Vector3.ZERO,0.41,0.006,INK)
	var shade := material(Color("#05172cbb"))
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow.material_override = shade
	reticle = ring(self,Vector3.ZERO,0.33,AQUA)
	reticle.material_override = material(AQUA,true)
	contact = cylinder(self,Vector3.ZERO,0.17,1,AQUA,16)
	var beam := material(Color("#53ffde77"),true)
	beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	contact.material_override = beam
	for item in [shadow,reticle,contact]:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for part in saucer.get_children():
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

# Четыре ретранслятора на колёсах. Общий узел шасси позволяет
# буксировать их по тем же правилам, что и Маячка в последней главе.
func make_relay() -> Node3D:
	var base := group(self)
	cabin = group(base)
	cylinder(cabin,Vector3(0,0.24,0),0.32,0.21,INK,12)
	cylinder(cabin,Vector3(0,0.37,0),0.30,0.085,AMBER,12)
	cylinder(cabin,Vector3(0,0.45,0),0.235,0.1,Color("#d8e6e5"),12)
	cylinder(cabin,Vector3(0,0.62,0),0.075,0.32,STRUCTURE,8)
	var halo := ring(cabin,Vector3(0,0.91,0),0.225,AMBER)
	halo.rotation = Vector3(PI/2,0.48,0)
	halo.material_override = material(AMBER,true)
	ball(cabin,Vector3(0,0.91,0),Vector3.ONE*0.16,AQUA).material_override = material(AQUA,true)
	for x in [-0.29,0.29]:
		var axle := group(base,Vector3(x,0.16,0))
		wheels.append(axle)
		cylinder(axle,Vector3.ZERO,0.15,0.11,RUBBER,12).rotation.z = PI/2
		box(axle,Vector3(signf(x)*0.064,0,0),Vector3(0.012,0.035,0.22),AMBER)
	return base

func make_beacon() -> Node3D:
	var n := Node3D.new()
	add_child(n)
	cabin = group(n)
	bevel_box(cabin,Vector3(0,0.28,0),Vector3(0.46,0.34,0.39),Color("#586b80"),0.035)
	bevel_box(cabin,Vector3(0,0.53,0),Vector3(0.50,0.21,0.44),Color("#8b99a9"),0.055)
	bevel_box(cabin,Vector3(0,0.36,0.215),Vector3(0.35,0.17,0.045),INK,0.01)
	for x in [-0.1,0.1]:
		var eye := bevel_box(cabin,Vector3(x,0.37,0.247),Vector3(0.070,0.073,0.025),AMBER,0.005)
		eye.material_override = material(AMBER,true)
	for y in [0.13,0.21]:
		box(cabin,Vector3(0,y,0.225),Vector3(0.42,0.035,0.035),METAL)
	cylinder(cabin,Vector3(0,0.65,0),0.15,0.07,RUBBER,10)
	var lamp := cylinder(cabin,Vector3(0,0.76,0),0.105,0.18,Color("#ffa51f"),10)
	lamp.material_override = material(Color("#ffa51f"),true)
	cylinder(cabin,Vector3(0,0.86,0),0.10,0.025,AMBER,10)
	for x in [-0.28,0.28]:
		var axle := group(n,Vector3(x,0.16,0))
		wheels.append(axle)
		var wheel := cylinder(axle,Vector3.ZERO,0.15,0.11,RUBBER,12)
		wheel.rotation.z = PI/2
		var hub := cylinder(axle,Vector3.ZERO,0.075,0.12,Color("#566474"),10)
		hub.rotation.z = PI/2
		box(axle,Vector3(signf(x)*0.064,0,0),Vector3(0.012,0.035,0.22),AMBER)
	return n

func path_preview(points: PackedVector2Array) -> void:
	for n in dots.get_children():
		n.queue_free()
	var previous := Vector2.INF
	for point in points:
		if point.distance_to(previous)>0.26:
			var y := map.height(point)
			if map.id==Layout.PORT and absf(point.x)<map.half:
				y = map.top*clampf(inverse_lerp(map.entry,map.exit_z,point.y),0,1)
			ball(dots,Vector3(point.x,y+0.1,point.y),Vector3.ONE*0.065,AMBER)
			previous = point

func update_view(g: Node, dt: float) -> void:
	if map.id>0:
		update_heights(g,dt)
	else:
		update_station(g,dt)
	update_actors(g,dt)

func update_heights(g: Node,_dt: float) -> void:
	if bay: bay.update(g)
	if harbor: harbor.update(g.elapsed)
	elevator.position.y = map.center_height()
	for i in 2:
		var y := map.ramp_height((map.half+Layout.EDGE)/2,i==1)
		var amount := map.spans[i] if not g.return_open else 0.0
		if map.id==Layout.PORT and g.rehearsing():
			# В сложенном виде верхний мост не заслоняет место посадки.
			amount = clampf((map.lift-0.70)/0.30,0,1) if i==1 else clampf(1-map.lift/0.30,0,1)
		spans[i].position.y = y-0.8*(1.0-amount)
		spans[i].visible = amount>0
	return_deck.visible = g.return_open
	if map.split_path():
		middle_link.position.y = -1.2*(1-map.link)
		middle_link.visible = map.link>0.0
	if map.id==Layout.PORT:
		elevator.position.z = map.ferry_z()
		for i in 4:
			var raised := map.panel(i)
			var top := map.top*(3.5-i)/4
			panels[i].visible = raised>0
			panels[i].position.y = lerpf(-1.28,top,raised)
			relays[i].visible = i<map.relays
			relays[i].position = Vector3(1.5-i,lerpf(-0.88+0.043*sin(g.elapsed*3+i),top-0.22,raised),Layout.RETURN+0.60)
	if map.id in [2,Layout.PORT]:
		lift_signal.material_override = plate_lit if map.lift>=0.99 else plate_idle
		for i in lift_ticks.size():
			lift_ticks[i].material_override = plate_lit if map.lift*lift_ticks.size()>=i+1 else plate_idle
	# Точки записи едут вместе с подъёмником.
	if map.id==2:
		clock.update(g.elapsed,map.lift)
		for dot in dots.get_children():
			if absf(dot.position.x)<=map.half: dot.position.y = elevator.position.y+0.1

func update_station(g: Node,dt: float) -> void:
	for pump in detail.pumps:
		pump.update(g.elapsed)
	# В повторе показываем ровно то состояние, которое разрешает шаг Кряка.
	if g.phase==g.Phase.REPLAY:
		deck.rotation.y = g.bridge_angle
		deck.position.y = g.bridge_height
	else:
		var goal_angle := 0.0 if g.rehearsing() or g.turned else PI/2
		deck.rotation.y = move_toward(deck.rotation.y,goal_angle,dt*14)
		deck.position.y = move_toward(deck.position.y,0.0 if g.rehearsing() else -0.75,dt*6.25)
	return_deck.position.y = move_toward(return_deck.position.y,0.0 if g.return_open else -1.1,dt*9.2)

func update_actors(g: Node,dt: float) -> void:
	duck.position = Vector3(g.duck.x,map.height(g.duck)+g.fall_y+0.04,g.duck.y)

	var skating: bool = map.id==Layout.ICE and absf(g.duck.x)<Layout.EDGE and g.walking and not g.return_open
	# На льду корпус следует реальной скорости. Поворот переносит вес
	# на внешнюю лапу, крылья плавно раскрываются для равновесия.
	skating_mix = move_toward(skating_mix,1.0 if skating else 0.0,dt*6.5)
	var heading: float = -g.glide.angle() if skating else g.facing
	var lean := clampf(angle_difference(duck.rotation.y,heading),-0.65,0.65)*skating_mix
	duck.rotation.y = lerp_angle(duck.rotation.y,heading,1-exp(-dt*13))
	var stride := sin(g.gait) if g.walking else 0.0
	var bounce := absf(cos(g.gait)) if g.walking else 0.0
	var balance := sin(g.gait*0.21)
	torso.position.y = 0.046*bounce*(1-skating_mix)-0.045*skating_mix
	torso.rotation.z = -0.12*skating_mix
	torso.rotation.x = lerpf(stride*0.10,balance*0.045,skating_mix)+lean*0.48
	for i in 2:
		var sign_side := 1.0 if i==0 else -1.0
		var forward := stride*sign_side
		legs[i].position.x = lerpf(forward*0.115,sign_side*0.13,skating_mix)
		legs[i].position.y = maxf(0,cos(g.gait)*sign_side)*0.10*(1-skating_mix) if g.walking else 0.0
		legs[i].rotation.z = forward*0.13*(1-skating_mix)
		legs[i].rotation.y = sign_side*0.14*skating_mix
		wings[i].rotation.z = lerpf(-forward*0.55,-0.42,skating_mix)
		wings[i].rotation.x = sign_side*(0.28+0.86*skating_mix)+lean*0.5
		wheels[i].rotation.x = g.wheel_angle
	beacon.position = Vector3(g.passenger.x,map.height(g.passenger)+0.04,g.passenger.y)
	beacon.rotation.x = lerpf(beacon.rotation.x,g.tow_pitch,minf(1,dt*17))
	beacon.rotation.y = lerp_angle(beacon.rotation.y,g.tow_yaw,minf(1,dt*23)) if g.rolling else g.tow_yaw
	cabin.position.y = sin(g.wheel_angle*3)*0.016 if g.rolling else 0.0
	cabin.rotation.x = 0.075+cos(g.wheel_angle*2)*0.035 if g.rolling else 0.0
	rope.visible = g.attached
	if g.attached:
		var a := duck.position+Vector3.UP*0.31
		var b := beacon.position+Vector3.UP*0.29
		rope.position = (a+b)*0.5
		rope.scale = Vector3(0.05,0.05,maxf(0.01,a.distance_to(b)))
		if a.distance_squared_to(b)>0.00001: rope.look_at(b)
	target_marker.visible = g.has_destination
	target_marker.position = Vector3(g.destination.x,map.height(g.destination)+0.10,g.destination.y)
	update_drone(g,dt)

func update_drone(g: Node,dt: float) -> void:
	# После остановки механизма янтарный импульс подсказывает смену пульта.
	cue_ring.hide()
	if g.phase==g.Phase.REPLAY and map.id in [2,Layout.PORT]:
		var need_a := map.lift>=1 if map.id==2 else (map.lift>=0.5 and map.lift<1)
		var next_pad := map.pad_a if need_a else map.pad_b
		if g.duck.x>=-0.72 and g.drone.distance_to(next_pad)>g.PLATE_RADIUS:
			cue_ring.position = Vector3(next_pad.x,0.17,next_pad.y)
			cue_ring.scale = Vector3.ONE*(1.07+0.12*sin(g.elapsed*11))
			cue_ring.show()
	var active := false
	var floor_y := 0.054
	if map.id==0 and absf(g.drone.x)<1.32:
		floor_y = deck.position.y+0.1 if absf(g.drone.y)<0.52 and absf(deck.rotation.y)<0.1 else -0.927
	for i in 2:
		var lit: bool = g.turned if i==0 else g.held
		var pad := map.pad_a if i==0 else map.pad_b
		var over: bool = g.drone.distance_to(pad)<g.PLATE_RADIUS
		var pressed: bool = over and g.phase==g.Phase.REPLAY and (i==0 or map.id>0 or g.turned)
		plates[i].position.y = move_toward(plates[i].position.y,0.088 if pressed else 0.14,dt*0.85)
		plates[i].material_override = plate_lit if lit else plate_idle
		signals[i].visible = lit or pressed
		signals[i].scale = Vector3.ONE*(1.04+0.05*sin(g.elapsed*9) if pressed else 1.0)
		if over: floor_y = plates[i].position.y+0.09
		active = active or pressed
	var altitude := 0.80 if active else 0.85+sin(g.elapsed*3)*0.028
	drone.position = Vector3(g.drone.x,altitude,g.drone.y)
	saucer.rotation.y = g.elapsed*0.85
	shadow.position = Vector3(g.drone.x,floor_y,g.drone.y)
	reticle.position = shadow.position+Vector3.UP*0.012
	reticle.visible = g.phase==g.Phase.REPLAY
	contact.visible = active
	contact.position = shadow.position.lerp(drone.position,0.5)
	contact.scale.y = altitude-floor_y
