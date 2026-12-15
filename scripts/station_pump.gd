extends RefCounted
## Отдельная площадка за границей игрового поля. Все размеры в локальных
## координатах, поэтому вместе с берегом перемещаются и струя, и брызги.
const INK := Color("#193448")
const STEEL := Color("#839eb1")
const BLUE := Color("#3586c0")
const TEAL := Color("#3dbaa8")
const EDGE := Color("#87e3c2")
const BRASS := Color("#edaa50")
const FOAM := Color("#bcfaff")
const CYCLE := 1.65
const MOUTH := Vector3(-0.49,0.68,1.05)
const REACH := 1.16

var piston: Node3D
var bellows: Node3D
var hub: Node3D
var stream := ShaderMaterial.new()
var ripples: Array[MeshInstance3D] = []
var spray: Array[MeshInstance3D] = []
var offset: float
var water_y: float

func _init(a: Node3D, parent: Node3D, side: int) -> void:
	var left := side < 0
	var root: Node3D = a.group(parent, Vector3(-3.23 if left else 3.78, -0.06, 1.46 if left else 0.88))
	root.name = "Pump"
	root.scale = Vector3.ONE * (0.82 if left else 1.08)
	water_y = (-0.945-root.position.y)/root.scale.y
	offset = 0.5 if left else 0.0
	a.bevel_box(root,Vector3(0,-0.75,0),Vector3(2.2,1.32,1.32),INK,0.1)
	a.bevel_box(root,Vector3(0,-0.10,0),Vector3(2.42,0.21,1.52),STEEL,0.06)
	a.box(root,Vector3(0,-0.31,0.665),Vector3(2.11,0.075,0.04),BRASS)
	# Трубопровод соединяет насос с резервуаром станции.
	for z in [-0.38,0.32]:
		a.cylinder(root,Vector3(-side*1.53,-0.34,z),0.14,1.18,TEAL,12).rotation.z = PI/2
		a.cylinder(root,Vector3(-side*1.26,-0.34,z),0.18,0.09,BRASS,12).rotation.z = PI/2
	for x in [-0.49,0.24,0.86]:
		a.bevel_box(root,Vector3(x,0.06,0),Vector3(0.27,0.11,0.83),INK)
		a.box(root,Vector3(x,0.23,0),Vector3(0.17,0.34,0.59),TEAL if x<0 else BLUE)

	# Литая улитка и горизонтальный электродвигатель с рёбрами охлаждения.
	var axis: Node3D = a.group(root,Vector3(0,0.68,0))
	axis.rotation.z = -PI/2
	a.cylinder(axis,Vector3.UP*(-0.49),0.53,0.71,TEAL,20)
	for x in [-0.83,-0.15]:
		a.cylinder(axis,Vector3.UP*x,0.55,0.065,EDGE,20)
	a.cylinder(axis,Vector3.ZERO,0.25,0.34,INK,16)
	a.cylinder(axis,Vector3.UP*0.56,0.37,1.0,BLUE,20)
	for i in 12:
		var frame: Node3D = a.group(axis,Vector3.ZERO)
		frame.rotation.y = TAU*i/12
		a.box(frame,Vector3(0,0.53,0.377),Vector3(0.057,0.83,0.088),Color("#69b6e2"))
	for x in [0.09,1.04]:
		a.cylinder(axis,Vector3.UP*x,0.398,0.082,BLUE,20)
	a.cylinder(axis,Vector3.UP*1.10,0.29,0.055,INK,16)
	hub = a.group(axis,Vector3.UP*1.14)
	a.cylinder(hub,Vector3.ZERO,0.105,0.07,BRASS,10)
	for i in 4:
		var blade: Node3D = a.group(hub,Vector3.ZERO)
		blade.rotation.y = i*PI/2
		a.box(blade,Vector3(0,0,0.165),Vector3(0.067,0.038,0.15),STEEL)
	a.bevel_box(root,Vector3(0.54,1.14,0),Vector3(0.49,0.22,0.43),INK)
	a.box(root,Vector3(0.54,1.15,0.219),Vector3(0.21,0.055,0.022),BRASS)

	# Верхняя крышка движется целиком, сжимается только гофра под ней.
	var head: Node3D = a.group(root,Vector3(-0.49,1.16,0))
	a.cylinder(head,Vector3.ZERO,0.357,0.12,INK,12)
	bellows = a.group(head)
	a.cylinder(bellows,Vector3.UP*0.325,0.225,0.65,STEEL,12)
	for i in 3:
		a.cylinder(bellows,Vector3.UP*(0.14+i*0.19),0.28,0.111,TEAL,12)
	piston = a.group(head)
	a.cylinder(piston,Vector3.ZERO,0.36,0.115,INK,12)
	a.cylinder(piston,Vector3.UP*0.065,0.318,0.056,BRASS,12)
	a.cylinder(piston,Vector3.UP*0.1,0.15,0.05,TEAL,12)
	for i in 6:
		var t := TAU*i/6
		a.cylinder(piston,Vector3(0.255*cos(t),0.112,0.255*sin(t)),0.035,0.06,STEEL,6)

	# Выходной патрубок направлен к зрителю и выступает за край площадки.
	for part in [ [0.71,0.207,0.65,TEAL], [0.54,0.262,0.095,INK],
			[0.96,0.25,0.14,BRASS], [1.035,0.208,0.045,INK] ]:
		a.cylinder(root,Vector3(MOUTH.x,MOUTH.y,part[0]),part[1],part[2],part[3],16).rotation.x = PI/2
	build_jet(a,root)
	update(0.0)

func build_jet(a: Node3D, root: Node3D) -> void:
	# Горизонтальная скорость постоянна, вертикальное падение растёт как t².
	# Центр каждой секции струи смещаем по дуге, сечение сужается к воде.
	var tube := CylinderMesh.new()
	tube.height = 1.0
	tube.rings = 22
	tube.radial_segments = 12
	tube.cap_top = false
	tube.cap_bottom = false
	var jet: MeshInstance3D = a.mesh(root,tube,MOUTH,FOAM)
	jet.custom_aabb = AABB(Vector3(-0.3,-2.5,-0.3),Vector3(0.6,2.9,2.0))
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stream.shader = Shader.new()
	stream.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float phase;
uniform float drop;
uniform float reach;
varying float travel;
void vertex(){
	float t = 0.5-VERTEX.y;
	travel = t;
	float pulse = sin(6.283185*(phase-t*0.32));
	float radius = (0.153+0.026*pulse)*(1.0-0.31*t);
	vec2 section = VERTEX.xz*2.0*radius;
	vec2 normal = normalize(vec2(reach,2.0*drop*t));
	VERTEX = vec3(section.x,vec2(-drop*t*t,reach*t)+normal*section.y);
}
void fragment(){
	float stripe = sin(UV.x*31.416+travel*3.0+sin(phase*6.283185));
	float glint = sin(24.0*travel-37.6991*phase+stripe*2.1+UV.x*12.566);
	vec3 water = mix(vec3(0.045,0.51,0.64),vec3(0.31,0.88,0.89),0.5+0.5*stripe);
	ALPHA = 0.91;
	ALBEDO = mix(water,vec3(0.81,1.0,1.0),smoothstep(0.69,0.97,glint)*0.84);
}
"""
	stream.set_shader_parameter("drop",MOUTH.y-water_y+0.055)
	stream.set_shader_parameter("reach",REACH)
	stream.render_priority = 1
	jet.material_override = stream
	var impact: Node3D = a.group(root,Vector3(MOUTH.x,water_y+0.035,MOUTH.z+REACH))
	for i in 2:
		var wave: MeshInstance3D = a.ring(impact,Vector3.ZERO,0.52,FOAM)
		wave.material_override = a.material(Color("#70e7e1"),true)
		wave.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wave.material_override.render_priority = 1
		ripples.append(wave)
	for i in 13:
		var dot: MeshInstance3D = a.ball(impact,Vector3.ZERO,Vector3.ONE,FOAM)
		dot.material_override = a.material(FOAM,true)
		dot.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dot.material_override.render_priority = 2
		spray.append(dot)

func update(seconds: float) -> void:
	var phase := fposmod(seconds/CYCLE+offset,1.0)
	var squeeze := 0.5-0.5*cos(TAU*phase)
	bellows.scale = Vector3(1+0.18*squeeze,1-0.71*squeeze,1+0.18*squeeze)
	piston.position.y = 0.65*bellows.scale.y
	hub.rotation.y = TAU*phase*2
	stream.set_shader_parameter("phase",phase)
	# Напор доходит до воды с небольшой задержкой после хода поршня.
	var pressure := 0.5+0.5*sin(TAU*(phase-0.32))
	for i in ripples.size():
		var age := fposmod(phase+i*0.5,1.0)
		var radius := 0.34+age*1.10
		ripples[i].scale = Vector3(radius,0.65,radius)
		ripples[i].material_override.albedo_color.a = 0.68*(1.0-age*age)
	for i in spray.size():
		var age := fposmod(phase*4+i*0.378,1.0)
		var angle := i*2.4
		var distance := (0.28+0.19*pressure)*age
		var height := 4*age*(1-age)*(0.14+0.28*pressure)*(0.68+0.16*(i%3))
		spray[i].position = Vector3(cos(angle)*distance,height,sin(angle)*distance)
		spray[i].scale = Vector3.ONE*(0.17-0.102*age)
