extends RefCounted
## Механизм третьей главы. Часы идут по игровому времени, а положение
## противовеса определяется высотой платформы, в том числе при повторе.
const INK := Color("#172e44")
const BRONZE := Color("#aa6131")
const GOLD := Color("#f3b354")
const LIGHT := Color("#ffe4a0")
const COPPER := Color("#ec8650")
const RED := Color("#c13320")
const TEETH := 20
const PINION := 12
const PITCH := 0.0445
const DRUM := 0.345
var art: Node3D
var hour: Node3D
var minute: Node3D
var second: Node3D
var drivers: Array[Node3D] = []
var pinions: Array[Node3D] = []
var marks: Array[MeshInstance3D] = []
var axle: Node3D
var weight: Node3D
var cable: Node3D
var lit: StandardMaterial3D
var idle: StandardMaterial3D

func _init(scene: Node3D) -> void:
	art = scene
	lit = art.material(Color("#4bffe6"),true)
	idle = art.material(LIGHT,true)
	build_clock()
	build_winch()

# Все диски и обода обращены к местной оси +Z.
func disc(parent: Node3D,p: Vector3,r: float,d: float,color: Color,n := 48) -> MeshInstance3D:
	var part: MeshInstance3D = art.cylinder(parent,p,r,d,color,n)
	part.rotation.x = PI/2
	return part

func rim(parent: Node3D,z: float,r: float,color: Color) -> void:
	var part: MeshInstance3D = art.ring(parent,Vector3.BACK*z,r,color)
	part.rotation.x = PI/2
	part.mesh.rings = 64

func build_clock() -> void:
	var tower: Node3D = art.group(art,Vector3(-1.14,0,-4.19))
	tower.name = "ClockTower"
	tower.rotation.y = 0.49
	art.bevel_box(tower,Vector3(0,0.12,-0.61),Vector3(2.94,2.52,1.12),INK,0.14)
	for x in [-1.25,1.25]:
		art.bevel_box(tower,Vector3(x,0.15,-0.05),Vector3(0.23,2.18,0.21),BRONZE)
		art.box(tower,Vector3(x,0.16,0.07),Vector3(0.065,2.14,0.035),GOLD)
	var face: Node3D = art.group(tower,Vector3.UP*1.93)
	face.rotation.x = -0.32
	face.scale = Vector3.ONE*0.845
	disc(face,Vector3(0,0,-0.26),1.81,0.53,INK,64)
	disc(face,Vector3.ZERO,1.75,0.095,GOLD,64)
	disc(face,Vector3.BACK*0.06,1.67,0.07,INK,64)
	disc(face,Vector3.BACK*0.10,1.49,0.07,BRONZE,64)
	var glass := disc(face,Vector3.BACK*0.15,1.43,0.05,LIGHT,64)
	glass.material_override = art.material(Color("#ffdb94"),true)
	glass.material_override.emission_energy_multiplier = 0.46
	rim(face,0.18,1.42,GOLD)
	rim(face,0.18,0.92,BRONZE)
	# Двенадцать огней на ободе повторяют деления на площадке лифта.
	for i in 12:
		var tick: Node3D = art.group(face)
		tick.rotation.z = -TAU*i/12
		marks.append(art.bevel_box(tick,Vector3(0,1.58,0.116),Vector3(0.35,0.082,0.04),GOLD))
		for j in 5:
			var notch: Node3D = art.group(tick)
			notch.rotation.z = -TAU*j/60
			var h := 0.175 if j==0 else 0.075
			art.box(notch,Vector3(0,1.398-h*0.5,0.183),Vector3(0.072 if j==0 else 0.032,h,0.02),INK)
		if i%3==0:
			var numeral := Label3D.new()
			numeral.text = ["XII","III","VI","IX"][i/3]
			numeral.font_size = 64
			numeral.pixel_size = 0.0044
			numeral.modulate = INK
			numeral.outline_size = 2
			numeral.outline_modulate = INK
			numeral.position = Vector3(0,1.075,0.21).rotated(Vector3.BACK,tick.rotation.z)
			face.add_child(numeral)
		else:
			art.box(tick,Vector3(0,1.08,0.20),Vector3(0.083,0.083,0.02),BRONZE).rotation.z = PI/4
	hour = hand(face,0.24,0.76,0.126)
	minute = hand(face,0.30,1.12,0.082)
	second = art.group(face,Vector3.BACK*0.36)
	art.box(second,Vector3(0,0.465,0),Vector3(0.048,1.68,0.03),RED)
	disc(second,Vector3(0,-0.36,0),0.088,0.035,RED,12)
	disc(face,Vector3.BACK*0.39,0.145,0.055,INK,16)
	disc(face,Vector3.BACK*0.43,0.084,0.048,GOLD,12)

func hand(face: Node3D,z: float,length: float,width: float) -> Node3D:
	var pivot: Node3D = art.group(face,Vector3.BACK*z)
	art.box(pivot,Vector3(0,length*0.46,0),Vector3(width,length*0.92,0.04),INK)
	art.box(pivot,Vector3(0,length*0.88,0),Vector3.ONE*0.145,INK).rotation.z = PI/4
	return pivot

# Четыре точки на зуб задают впадину и узкую вершину. Весь зубчатый
# обод получается одним объёмным мешем, между спицами остаются просветы.
func quad(s: SurfaceTool,p: Vector3,q: Vector3,r: Vector3,t: Vector3) -> void:
	s.set_normal((q-p).cross(r-p).normalized())
	for v in [p,r,q,p,t,r]:
		s.add_vertex(v)

func gear(parent: Node3D,pos: Vector3,count: int,pitch: float,metal: Color) -> Node3D:
	var wheel: Node3D = art.group(parent,pos)
	var radius := pitch*count
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var depth := Vector3.BACK*0.085
	var profile := PackedVector3Array()
	for i in count:
		for j in 4:
			var turn: float = i+[-0.31,-0.16,0.16,0.31][j]
			var r := radius+pitch*(1.9 if j==1 or j==2 else -2.2)
			profile.append(Vector3.RIGHT.rotated(Vector3.BACK,turn*TAU/count)*r)
	for i in profile.size():
		var p := profile[i]
		var q := profile[(i+1)%profile.size()]
		var a := p.normalized()*(radius-4.45*pitch)
		var b := q.normalized()*(radius-4.45*pitch)
		quad(surface,p+depth,q+depth,b+depth,a+depth)
		quad(surface,q-depth,p-depth,a-depth,b-depth)
		quad(surface,p-depth,q-depth,q+depth,p+depth)
		quad(surface,b-depth,a-depth,a+depth,b+depth)
	art.mesh(wheel,surface.commit(),Vector3.ZERO,metal)
	rim(wheel,0.085,radius-3.38*pitch,LIGHT)
	for i in 3:
		art.box(wheel,Vector3.ZERO,Vector3(2*radius-7*pitch,2.25*pitch,0.13),metal).rotation.z = i*PI/3
	disc(wheel,Vector3.ZERO,pitch*4.25,0.22,BRONZE,12)
	disc(wheel,Vector3.BACK*0.12,pitch*3.2,0.08,LIGHT,12)
	disc(wheel,Vector3.BACK*0.19,pitch*1.95,0.10,INK,6)
	art.box(wheel,Vector3(0,0,0.25),Vector3(pitch*2.5,pitch*0.72,0.025),GOLD)
	return wheel

func bank(pos: Vector3,side: int) -> void:
	var base: Node3D = art.group(art,pos)
	art.bevel_box(base,Vector3(0,0.60,0),Vector3(2.58,1.20,0.64),INK).create_trimesh_collision()
	art.box(base,Vector3(0,0.10,0.335),Vector3(2.49,0.07,0.045),BRONZE)
	var drive := Vector3(-0.21 if side>0 else 0.46,1.18,0.46)
	var pin := drive+Vector3.RIGHT*side*(TEETH+PINION)*PITCH
	for p: Vector3 in [drive,pin]:
		art.bevel_box(base,Vector3(p.x,0.83,0),Vector3(0.40,1.55,0.51),INK)
		disc(base,p-Vector3.BACK*0.16,0.19,0.3,BRONZE,12)
	drivers.append(gear(base,drive,TEETH,PITCH,GOLD))
	pinions.append(gear(base,pin,PINION,PITCH,COPPER))

func build_winch() -> void:
	var base: Node3D = art.group(art,Vector3(3.95,art.map.top,3.26))
	art.bevel_box(base,Vector3(0,-1.56,0),Vector3(1.63,2.95,0.28),INK)
	for sign_x in [-1,1]:
		art.box(base,Vector3(sign_x*0.73,-1.55,0.15),Vector3(0.064,2.84,0.07),GOLD)
		art.box(base,Vector3(sign_x*0.55,-1.82,0.22),Vector3(0.069,2.29,0.09),BRONZE)
	axle = gear(base,Vector3(0,-0.56,0.41),14,0.032,GOLD)
	disc(base,Vector3(0,-0.56,0.235),DRUM,0.13,BRONZE,32)
	cable = art.group(base,Vector3(DRUM,-0.56,0.25))
	art.cylinder(cable,Vector3.DOWN*0.5,0.04,1.0,LIGHT,8)
	weight = art.group(base)
	art.bevel_box(weight,Vector3.ZERO,Vector3(0.96,0.48,0.37),COPPER)
	for y in [-0.16,0.16]:
		art.box(weight,Vector3(0,y,0.20),Vector3(0.93,0.067,0.04),INK)
	art.box(weight,Vector3(0,0,0.21),Vector3(0.17,0.17,0.04),LIGHT).rotation.z = PI/4

func update(seconds: float,lift: float) -> void:
	# Ускоренный ход часов. Время останавливается вместе с игрой.
	var travel := seconds*TAU/9.0
	second.rotation.z = -travel-2.6
	minute.rotation.z = -TAU/6-travel/60
	hour.rotation.z = TAU*1.83/12-travel/720
	# Встречное вращение с одинаковой скоростью зубьев в точке контакта.
	# Ползуба сдвигают вершину малого колеса во впадину большого.
	var descent := lift*1.37
	for i in drivers.size():
		var angle := -travel if i==0 else travel*0.71+descent/DRUM
		drivers[i].rotation.z = angle
		pinions[i].rotation.z = PI/PINION-angle*TEETH/PINION
	axle.rotation.z = -descent/DRUM
	cable.scale.y = 0.52+descent
	weight.position = Vector3(0,-1.30-descent,0.28)
	for i in marks.size():
		marks[i].material_override = lit if lift*marks.size()>=i+1 else idle
