extends RefCounted
## Оформление Ледяной бухты. Все движения зависят от времени игры.
## Льдины вокруг берегов декоративные и не меняют физику переправы.
const SNOW := Color("#dff6ff")
const BLUE := Color("#599fbe")
const GLASS := Color("#9bdcf5")
const SEA := -0.945
var art: Node3D
var ice := ShaderMaterial.new()
var snow := ShaderMaterial.new()
var rng := RandomNumberGenerator.new()
var floes: Array[Node3D] = []
var anchors := PackedVector3Array()
var wakes: Array[MeshInstance3D] = []
var trail := PackedVector3Array()
var last_sample := -1.0

func _init(scene: Node3D) -> void:
	art = scene
	rng.seed = 4739
	ice.shader = preload("res://scripts/bay_ice.gdshader")
	snow.shader = preload("res://scripts/bay_snow.gdshader")
	trail.resize(16)
	trail.fill(Vector3(0,0,-10))
	ice.set_shader_parameter("trail",trail)
	build_snow()
	build_floes()

func build_snow() -> void:
	var flakes := MultiMesh.new()
	flakes.transform_format = MultiMesh.TRANSFORM_3D
	flakes.use_custom_data = true
	flakes.mesh = QuadMesh.new()
	flakes.instance_count = 1320
	for i in flakes.instance_count:
		var pos := Vector3(rng.randf_range(-16,13),0,rng.randf_range(-12,16))
		flakes.set_instance_transform(i,Transform3D(Basis.IDENTITY,pos))
		flakes.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	var curtain := MultiMeshInstance3D.new()
	curtain.name = "Snowfall"
	curtain.multimesh = flakes
	curtain.custom_aabb = AABB(Vector3(-18,-2,-14),Vector3(36,12,32))
	curtain.material_override = snow
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.add_child(curtain)

# Многогранная льдина с обломанной кромкой, полосой синего льда
# под снежной шапкой и более широкой частью у самой воды.
func floe(parent: Node3D,x: float,z: float,size: float,raised := false) -> void:
	var base := Vector3(x,SEA,z)
	var root: Node3D = art.group(parent,base)
	floes.append(root)
	anchors.append(base)
	var points := PackedVector3Array()
	var count := rng.randi_range(6,9)
	var width := rng.randf_range(0.58,0.92)
	for j in count:
		var t := TAU*(j+rng.randf_range(-0.2,0.2))/count
		var r := size*rng.randf_range(0.78,1.12)
		points.append(Vector3(r*cos(t),0,r*width*sin(t)))
	var height := 0.11+size*0.16
	var layers := [Vector2(1.02,-0.18),Vector2(1.0,height*0.64),
		Vector2(0.95,height),Vector2(0.82,height+0.07*size)]
	for k in 3:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lower: Vector2 = layers[k]
		var upper: Vector2 = layers[k+1]
		for j in count:
			var p := points[j]
			var q := points[(j+1)%count]
			var a := p*lower.x+Vector3.UP*lower.y
			var b := q*lower.x+Vector3.UP*lower.y
			var c := q*upper.x+Vector3.UP*upper.y
			var d := p*upper.x+Vector3.UP*upper.y
			art.face(surface,a,b,c)
			art.face(surface,a,c,d)
			if k==2: art.face(surface,d,c,Vector3.UP*upper.y)
		art.mesh(root,surface.commit(),Vector3.ZERO,[BLUE,GLASS,SNOW][k])
	# Разорванная полоска пены следует контуру на уровне воды.
	var ripple := SurfaceTool.new()
	ripple.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in count:
		if j%3==1: continue
		var p := points[j]
		var q := points[(j+1)%count]
		var a := p*1.04+Vector3.UP*0.02
		var b := q*1.04+Vector3.UP*0.02
		var c := b+q.normalized()*0.023
		var d := a+p.normalized()*0.038
		art.face(ripple,a,b,c)
		art.face(ripple,a,c,d)
	var wake: MeshInstance3D = art.mesh(parent,ripple.commit(),base,GLASS)
	wake.material_override = art.material(Color("#66c4de"),true)
	wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wakes.append(wake)
	if raised:
		for i in 3:
			var h := size*rng.randf_range(0.32,0.92)
			var shard: MeshInstance3D = art.cylinder(root,Vector3((i-1)*size*0.26,height+h*0.39,0),size*0.29,h,GLASS,5)
			shard.mesh.top_radius = size*0.095
			shard.rotation.z = (1-i)*0.41

func build_floes() -> void:
	var field: Node3D = art.group(art)
	field.name = "DriftingIce"
	for i in 11:
		floe(field,(i-5)*2.12,-5.7-1.42*(i%3),rng.randf_range(0.72,1.33),i%3==1)
	for side in [-1,1]:
		for i in 6:
			floe(field,side*(7.04+0.72*(i%2)),i*1.58-3.74,rng.randf_range(0.47,0.84),i==1)
		floe(field,side*0.93,-3.96,0.64,false)
	# Передний план оставляет свободным обратный мост и место выхода к бую.
	for data in [Vector3(-4.42,0.70,4.52),Vector3(-3.01,0.34,4.2),
			Vector3(-0.78,0.94,4.86),Vector3(0.52,0.36,4.12),Vector3(2.07,0.62,4.36),
			Vector3(6.76,0.98,5.27),Vector3(7.98,0.34,5.97)]:
		floe(field,data.x,data.z,data.y)

func fringe(parent: Node3D,center: Vector3,length: float,angle: float,lamps: bool) -> void:
	var root: Node3D = art.group(parent,center)
	root.rotation.y = angle
	art.bevel_box(root,Vector3.ZERO,Vector3(length,0.084,0.14),SNOW,0.025)
	var x := -length/2+0.045
	while x<length/2:
		var r := rng.randf_range(0.043,0.122)
		var h := r*rng.randf_range(3.2,9.3)
		if lamps and absf(absf(x)-1.12)<0.24: h *= 0.22
		var spike: MeshInstance3D = art.cylinder(root,Vector3(x,-h*0.5,r*0.26),r,h,GLASS,6)
		spike.mesh.bottom_radius = 0.007
		spike.rotation.z = rng.randf_range(-0.09,0.09)
		spike.material_override.roughness = 0.09
		spike.material_override.emission_enabled = true
		spike.material_override.emission = BLUE
		spike.material_override.emission_energy_multiplier = 0.23
		x += r+rng.randf_range(0.046,0.17)

func shore(root: Node3D,side: int) -> void:
	fringe(root,Vector3(0,0.01,3.10),3.81,0,true)
	fringe(root,Vector3(side*1.98,0,0),6.08,PI/2,false)
	# Сугробы вдоль дальней кромки, за пределами маршрута.
	for i in 8:
		var x := -1.58+i*0.45
		var drift: MeshInstance3D = art.ball(root,Vector3(x,0.02,-2.83),Vector3(0.82,rng.randf_range(0.18,0.49),0.63),SNOW)
		drift.mesh.radial_segments = 8
		drift.mesh.rings = 4

func sheet(parent: Node3D,pos: Vector3,size: Vector3) -> void:
	var slab: MeshInstance3D = art.bevel_box(parent,pos,size,GLASS,0.028)
	slab.material_override = ice

func rink() -> void:
	for side in [-1,1]:
		sheet(art.elevator,Vector3(0,-0.006,side*0.99),Vector3(1.72,0.14,1.30))
	sheet(art.middle_link,Vector3(0,0.024,0),Vector3(1.69,0.056,0.677))
	fringe(art.elevator,Vector3(0,-0.07,1.64),1.63,0,false)

func weather(t: float) -> void:
	snow.set_shader_parameter("seconds",t)
	ice.set_shader_parameter("seconds",t)
	for i in floes.size():
		var wave := t*(0.62+0.08*(i%4))+i*2.39
		var drift := t*0.39+i*5.31
		floes[i].position = anchors[i]+Vector3(0.29*sin(drift),0.055*sin(wave*1.92),0.19*cos(drift))
		floes[i].rotation = Vector3(0.052*sin(wave),i*1.81+0.24*cos(drift),0.046*cos(wave))
		wakes[i].position = Vector3(floes[i].position.x,SEA,floes[i].position.z)
		wakes[i].rotation.y = floes[i].rotation.y
		var size := 1.08+0.07*sin(wave*1.92)
		wakes[i].scale = Vector3(size,1,size)

func update(g: Node) -> void:
	var t: float = g.elapsed
	weather(t)
	# Один короткий след на двух лапах. История нужна только шейдеру,
	# запись действий игрока и расчёт инерции от неё не зависят.
	if absf(g.duck.x)>=art.map.EDGE or g.return_open or g.fall_y<0:
		if last_sample>=0:
			last_sample = -1.0
			trail.fill(Vector3(0,0,-10))
			ice.set_shader_parameter("trail",trail)
		return
	if t-last_sample<0.043: return
	var mark := Vector3(g.duck.x,g.duck.y,t)
	if last_sample<0: trail.fill(mark)
	for i in range(trail.size()-1,0,-1):
		trail[i] = trail[i-1]
	trail[0] = mark
	last_sample = t
	ice.set_shader_parameter("trail",trail)
