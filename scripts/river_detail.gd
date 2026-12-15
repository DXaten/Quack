extends RefCounted
## Маленькие детали собраны в узлы по берегам, чтобы уезжать вместе с ними.
const COLORS := [Color("#486461"),Color("#506e60"),Color("#495767"),Color("#547084"),Color("#353553")]
const INK := Color("#233746")
const STEEL := Color("#587380")
const BRASS := Color("#bf8952")
const WARM := Color("#ffcf72")
const Pump = preload("res://scripts/station_pump.gd")
var pumps: Array[Pump] = []
var a: Node3D
var halo: ShaderMaterial
var mist: MeshInstance3D
var haze_color: Color

func build(art: Node3D) -> void:
	a = art
	haze_color = COLORS[a.map.id]
	halo = ShaderMaterial.new()
	halo.shader = Shader.new()
	halo.shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment() {
	float r = length(UV-0.5)*2.0;
	ALBEDO = vec3(1.,0.43,0.12);
	ALPHA = (exp(-5.4*r*r)*0.28 + exp(-29.0*r*r)*0.63)*(1.0-smoothstep(0.7,1.,r));
}
"""
	fog()
	for side in [-1,1]:
		var y: float = a.map.top if side>0 else 0
		var root: Node3D = a.group(a,Vector3(side*3.93,y,0))
		# Огни на внешних углах и подвесные фонари на передней стенке.
		post(root,Vector3(side*1.72,0,2.88),0.72)
		post(root,Vector3(-side*1.70,0,-2.80),0.91)
		for x in [-1.12,1.12]:
			a.bevel_box(root,Vector3(x,-0.36,3.10),Vector3(0.48,0.34,0.16),INK)
			lamp(root,Vector3(x,-0.36,3.21),0.10,false)
		for j in 6:
			var x := -1.60+j*0.64
			a.box(root,Vector3(x,-0.125,3.13),Vector3(0.09,0.09,0.04),BRASS)
		match a.map.id:
			0: pipes(root,side)
			1: a.flora.edge(root,side)
			2: machinery(root,side)
			3: a.bay.shore(root,side)
			4: wharf(root,side)
	# Постройки за пределами игрового маршрута исчезают в дымке.
	if a.map.id==a.map.PORT: return
	if a.bay:
		mist.material_override.set_shader_parameter("strength",0.48)
		return
	for i in 12:
		var x := (i-5.5)*1.6
		var z := -5.65-1.42*(i%3)
		var h := 0.60+0.65*(1+sin(i*13.8))
		var block: Node3D = a.group(a,Vector3(x,-1,z))
		a.bevel_box(block,Vector3(0,h/2,0),Vector3(1.05,h,1.2),INK)
		a.bevel_box(block,Vector3(0,h,0),Vector3(1.17,0.14,1.34),STEEL)
		a.cylinder(block,Vector3(0.31,h+0.23,0),0.13,0.42,INK,8)
		for j in 3:
			a.box(block,Vector3(j*0.28-0.28,h-0.32,0.605),Vector3(0.15,0.17,0.02),BRASS if (j+i)%3==0 else STEEL)

func fog() -> void:
	# Низкая полупрозрачная пелена лежит над водой и не закрывает настил.
	var plane := PlaneMesh.new()
	plane.size = Vector2(70,70)
	mist = a.mesh(a,plane,Vector3(0,-0.48,0),haze_color)
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float strength = 1.;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec2 p=world.xz;
	float haze=smoothstep(3.,7.6,length(p*vec2(0.76,1.)));
	float clouds=sin(p.x*1.47+sin(p.y*2.+TIME*0.22)+TIME*0.23)*cos(p.y*1.4+TIME*0.14);
	ALBEDO=tint+vec3(0.038,0.057,0.051)*(0.65+0.35*clouds);
	ALPHA=strength*clamp(0.17+0.62*haze+0.10*clouds,0.,0.95);
}
"""
	m.set_shader_parameter("tint",haze_color)
	mist.material_override = m

func lamp(parent: Node3D,pos: Vector3,r: float,lit: bool) -> void:
	var bulb: MeshInstance3D = a.ball(parent,pos,Vector3.ONE*r*2,Color("#ffeda3"))
	bulb.material_override = a.material(Color("#ffe8a0"),true)
	bulb.material_override.emission_energy_multiplier = 2.4
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*r*15
	var glow: MeshInstance3D = a.mesh(parent,quad,pos+Vector3(0.4,0.6,0.8)*r,WARM)
	glow.material_override = halo
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if lit:
		var light := OmniLight3D.new()
		light.position = pos
		light.light_color = Color("#ffb751")
		light.light_energy = 1.85
		light.omni_range = 1.94
		parent.add_child(light)

func post(parent: Node3D,p: Vector3,h: float) -> void:
	var root: Node3D = a.group(parent,p)
	a.cylinder(root,Vector3.UP*h/2,0.057,h,INK,8).create_trimesh_collision()
	a.cylinder(root,Vector3.UP*0.10,0.125,0.18,BRASS,8)
	a.cylinder(root,Vector3.UP*h,0.18,0.07,INK,8).create_trimesh_collision()
	lamp(root,Vector3.UP*(h+0.15),0.135,true)
	a.cylinder(root,Vector3.UP*(h+0.30),0.19,0.085,INK,8)
	a.cylinder(root,Vector3.UP*(h+0.37),0.08,0.065,BRASS,8)

func pipes(root: Node3D,side: int) -> void:
	pumps.append(Pump.new(a,root,side))
	for i in 2:
		var x := side*(1.16+i*0.39)
		var h := 0.54+i*0.5
		a.cylinder(root,Vector3(x,h/2,-2.80),0.16,h,STEEL,10).create_trimesh_collision()
		for y in [0.11,h-0.08]:
			a.cylinder(root,Vector3(x,y,-2.80),0.185,0.08,BRASS,10)
		a.cylinder(root,Vector3(x,h,-2.80),0.12,0.03,INK,10)
	for j in 2:
		a.cylinder(root,Vector3(0,-0.3-j*0.22,3.16),0.073,1.53,BRASS,10).rotation.z = PI/2
	for x in [-0.74,0.74]:
		a.box(root,Vector3(x,-0.4,3.20),Vector3(0.1,0.46,0.12),INK)
	for j in 7:
		a.box(root,Vector3(side*1.54,0.046,j*0.12-0.76),Vector3(0.45,0.02,0.064),INK)
	lamp(root,Vector3(-side*0.33,1.58,-2.40),0.13,true)

func machinery(root: Node3D,side: int) -> void:
	if side>0: return # На верхней башне это место занимает противовес.
	for i in 3:
		var x := -0.54+0.54*i
		a.cylinder(root,Vector3(x,-0.5,3.14),0.21,0.16,BRASS,10).rotation.x = PI/2
		a.cylinder(root,Vector3(x,-0.5,3.23),0.14,0.04,INK,10).rotation.x = PI/2
		a.box(root,Vector3(x,-0.5,3.27),Vector3(0.04,0.18,0.04),WARM).rotation.z = i
	for i in 3:
		a.cylinder(root,Vector3(side*1.63,0.22+i*0.15,-2.63),0.22,0.1,BRASS,10)

func wharf(root: Node3D,side: int) -> void:
	for i in 5:
		var pos := Vector3(side*1.96,0,-2.5+i*1.20)
		a.cylinder(root,pos,0.12,0.93,BRASS,8)
		a.cylinder(root,pos+Vector3.UP*0.38,0.14,0.10,INK,8)
		if i<4:
			for j in 6:
				var p := pos+Vector3(0,0.32-0.16*sin((j+0.5)*PI/6),0.10+j*0.20)
				a.box(root,p,Vector3(0.045,0.046,0.23),WARM).rotation.x = cos((j+0.5)*PI/6)*0.38
	for j in 3:
		a.ring(root,Vector3(-0.56+j*0.56,-0.35,3.14),0.19,INK).rotation.x = PI/2
