extends RefCounted
## Местные оси гавани направлены вдоль горизонта и к камере.
## У судов и их отражений общая система координат.
const NAVY := Color("#172641")
const METAL := Color("#476181")
const PAINT := Color("#dc763c")
const LIGHT := Color("#ffce78")
const IVORY := Color("#e0daca")
const RED := Color("#bd4440")
const SEA := -0.945
const YAW := 0.491
var art: Node3D
var water := ShaderMaterial.new()
var rotor: Node3D
var boats: Array[Node3D] = []
var cables: Array[Node3D] = []
var loads: Array[Node3D] = []
var bulbs: Array[MeshInstance3D] = []
var glow: StandardMaterial3D

func _init(scene: Node3D) -> void:
	art = scene
	water.shader = preload("res://scripts/port_night.gdshader")
	art.sea.material_override = water
	art.detail.mist.hide()
	glow = art.material(LIGHT,true)
	glow.emission_energy_multiplier = 1.65
	crane(-6.78,-4.18,-1)
	crane(8.06,-5.0,-1)
	tug(-8.04,1.58,RED)
	tug(7.54,2.52,Color("#218d91"))

func base(x: float,z: float) -> Node3D:
	var root: Node3D = art.group(art,Vector3(x,SEA,z).rotated(Vector3.UP,YAW))
	root.rotation.y = YAW
	return root

func bar(root: Node3D,a: Vector3,b: Vector3,w: float,c: Color) -> void:
	var link: MeshInstance3D = art.box(root,(a+b)*0.5,Vector3(w,a.distance_to(b),w),c)
	link.quaternion = Quaternion(Vector3.UP,a.direction_to(b))

func crane(x: float,z: float,side: int) -> void:
	var root := base(x,z)
	root.name = "Gantry"
	root.rotation.y += -0.12 if x<0 else 0.17
	if x<0: root.scale = Vector3.ONE*0.88
	art.bevel_box(root,Vector3.ZERO,Vector3(2.42,0.42,1.36),NAVY,0.1)
	art.bevel_box(root,Vector3.UP*0.21,Vector3(2.5,0.12,1.44),METAL)
	for i in [-1,1]:
		art.detail.lamp(root,Vector3(i*0.97,0.28,0.68),0.065,false)
		for j in [-1,1]:
			bar(root,Vector3(i*0.58,0.23,j*0.47),Vector3(i*0.29,1.79,j*0.27),0.14,PAINT)
		bar(root,Vector3(i*0.54,0.4,0.47),Vector3(-i*0.32,1.52,0.29),0.066,METAL)
	art.cylinder(root,Vector3.UP*1.77,0.64,0.19,NAVY,12)
	art.bevel_box(root,Vector3(-side*0.33,2.08,0),Vector3(0.78,0.62,0.83),PAINT)
	art.box(root,Vector3(-side*0.34,2.14,0.42),Vector3(0.51,0.22,0.02),LIGHT).material_override = glow
	art.box(root,Vector3(-side*0.33,2.41,0),Vector3(0.91,0.08,0.94),NAVY)
	var foot := Vector3(0,2.0,0)
	var end := Vector3(side*(2.35 if x<0 else 1.51),3.33,0)
	var peak := Vector3(-side*0.25,3.48,0)
	for j in [-1,1]:
		bar(root,Vector3(j*0.47,2.30,0),peak,0.078,PAINT)
		var offset: Vector3 = Vector3.UP*j*0.135
		bar(root,foot+offset,end+offset,0.085,PAINT)
	bar(root,peak,end,0.023,IVORY)
	bar(root,peak,Vector3(-side*0.69,2.38,0),0.026,IVORY)
	for j in 9:
		var step := Vector3.UP*(0.133 if j%2==0 else -0.133)
		bar(root,foot.lerp(end,j/9.0)+step,foot.lerp(end,(j+1)/9.0)-step,0.051,PAINT)
	var beacon: MeshInstance3D = art.ball(root,peak,Vector3.ONE*0.135,RED)
	beacon.material_override = art.material(Color("#ff452d"),true)
	bulbs.append(beacon)
	art.cylinder(root,end,0.142,0.31,NAVY,10).rotation.x = PI/2
	var cable: Node3D = art.group(root,end)
	for j in [-1,1]:
		art.cylinder(cable,Vector3(j*0.074,-0.5,0),0.015,1.0,IVORY,6)
	cables.append(cable)
	var crate: Node3D = art.group(root,end)
	loads.append(crate)
	art.bevel_box(crate,Vector3.DOWN*0.26,Vector3(0.66,0.48,0.53),Color("#8e503c"))
	for j in [-1,1]:
		art.box(crate,Vector3(j*0.22,-0.26,0),Vector3(0.062,0.50,0.57),LIGHT)

func tug(x: float,z: float,color: Color) -> void:
	var berth := base(x,z)
	var boat: Node3D = art.group(berth)
	boats.append(boat)
	# Зауженные нос и корма, рубка, выхлопная труба и резиновые кранцы.
	for spec in [[0.065,0.36,NAVY],[0.26,0.12,color],[0.345,0.08,IVORY]]:
		var hull: MeshInstance3D = art.cylinder(boat,Vector3.UP*spec[0],0.54,spec[1],spec[2],8)
		hull.mesh.bottom_radius = 0.44 if spec[0]<0.1 else 0.54
		hull.scale.x = 2.22
	art.bevel_box(boat,Vector3(-0.15,0.54,0),Vector3(1.11,0.31,0.78),color)
	art.bevel_box(boat,Vector3(0.07,0.89,0),Vector3(0.69,0.42,0.68),IVORY)
	art.bevel_box(boat,Vector3(0.07,1.115,0),Vector3(0.79,0.09,0.78),NAVY)
	for side in [-1,1]:
		for i in 3:
			art.box(boat,Vector3(-0.13+i*0.20,0.93,side*0.343),Vector3(0.145,0.18,0.018),LIGHT).material_override = glow
			var tyre: MeshInstance3D = art.ring(boat,Vector3((i-1)*0.53,0.22,side*(0.54 if i==1 else 0.447)),0.13,NAVY)
			tyre.rotation.x = PI/2
			tyre.mesh.inner_radius = 0.073
		art.box(boat,Vector3(0.07+side*0.35,0.93,0),Vector3(0.022,0.18,0.48),LIGHT).material_override = glow
	art.cylinder(boat,Vector3(-0.53,0.92,0),0.145,0.56,NAVY,10)
	art.cylinder(boat,Vector3(-0.53,1.09,0),0.15,0.11,RED,10)
	art.cylinder(boat,Vector3(0,1.34,0),0.022,0.44,IVORY,6)
	art.detail.lamp(boat,Vector3(0,1.59,0),0.071,false)
	art.detail.lamp(boat,Vector3(0.92,0.45,0),0.067,false)
	for i in 3:
		var wake: MeshInstance3D = art.ring(boat,Vector3(-0.08*i,0.015-i*0.013,0),0.55+i*0.083,METAL)
		wake.scale.x = 2.11
		wake.mesh.inner_radius = wake.mesh.outer_radius-0.021
		wake.material_override = art.material(Color("#64b5d4"),true)
		wake.transparency = 0.48+0.16*i

func lighthouse(pos: Vector3,main: bool) -> void:
	var tower: Node3D = art.group(art,pos)
	var h := 2.08 if main else 1.18
	var wall: MeshInstance3D = art.cylinder(tower,Vector3.UP*h/2,0.46,h,IVORY,12)
	wall.mesh.top_radius = 0.31
	wall.create_trimesh_collision()
	for fraction in [0.20,0.71]:
		var radius: float = 0.46-fraction*0.15
		var stripe: MeshInstance3D = art.cylinder(tower,Vector3.UP*h*fraction,radius-0.004,h*0.17,RED,12)
		stripe.mesh.bottom_radius = radius+0.023
	for y in [0.075,h]:
		art.cylinder(tower,Vector3.UP*y,0.51,0.14,NAVY,12)
	for i in 8:
		art.cylinder(tower,Vector3(0.32,h+0.31,0).rotated(Vector3.UP,i*TAU/8),0.028,0.57,NAVY,6)
	art.cylinder(tower,Vector3.UP*(h+0.31),0.29,0.49,LIGHT,12).material_override = glow
	art.detail.lamp(tower,Vector3(0.12,h+0.31,0.24),0.17,true)
	var roof: MeshInstance3D = art.cylinder(tower,Vector3.UP*(h+0.77),0.49,0.39,RED,12)
	roof.mesh.top_radius = 0.075
	art.ball(tower,Vector3.UP*(h+1.01),Vector3.ONE*0.145,LIGHT).material_override = glow
	if not main: return
	rotor = art.group(tower,Vector3.UP*(h+0.31))
	var search := SpotLight3D.new()
	search.light_color = Color("#ffdf9a")
	search.light_energy = 5.3
	search.spot_range = 10.0
	search.spot_angle = 12.0
	search.spot_angle_attenuation = 0.77
	rotor.add_child(search)
	# Светлое ядро и мягкий край луча в тумане.
	var ray := ShaderMaterial.new()
	ray.shader = Shader.new()
	ray.shader.code = """
shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_disabled,fog_disabled;
void fragment(){
	ALBEDO=vec3(1.,.79,.43);
	ALPHA=.104*pow(max(0.,1.-UV.y),1.45)*smoothstep(.0,.56,abs(dot(NORMAL,VIEW)));
}
"""
	for i in 4:
		var beam: MeshInstance3D = art.cylinder(rotor,Vector3(0,0,-4.8),0.59+i*0.32,9.6,LIGHT,24)
		beam.mesh.top_radius = 0.14
		beam.mesh.cap_top = false
		beam.mesh.cap_bottom = false
		beam.rotation.x = PI/2
		beam.material_override = ray
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func update(t: float,amount := 1.0) -> void:
	water.set_shader_parameter("seconds",t)
	water.set_shader_parameter("reveal",amount)
	rotor.rotation = Vector3(-0.305,-1.34+t*0.73,0)
	var hit: Vector3 = rotor.get_parent().position+rotor.position+rotor.basis*Vector3.FORWARD*9.3
	var projected := hit.rotated(Vector3.UP,-YAW)
	water.set_shader_parameter("spot",Vector2(projected.x,projected.z))
	for i in 2:
		var phase := t*1.36+i*3.1
		var bob := Vector3(0.39*sin(t*0.36+i),0.032*sin(phase),0.22*cos(t*0.42+i))
		boats[i].position = bob
		boats[i].rotation = Vector3(0.046*cos(phase),(-0.40 if i==0 else 2.88)+0.085*sin(t*0.59),0.038*sin(phase))
		var p: Vector3 = boats[i].get_parent().position.rotated(Vector3.UP,-YAW)+bob
		water.set_shader_parameter("boat_a" if i==0 else "boat_b",Vector2(p.x,p.z))
		var length := 1.19+0.44*sin(t*0.84+i*2.9)
		cables[i].scale.y = length
		loads[i].position = cables[i].position+Vector3.DOWN*length
		bulbs[i].material_override.emission_energy_multiplier = 0.41+4.0*pow(maxf(0,cos(phase*2)),6)
