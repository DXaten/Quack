extends RefCounted
## Модуль для Висячих садов. Силуэт кроны складывается из отдельных
## гранёных объёмов. Одна сетка переиспользуется для мха, листьев и камней.
const BARK := Color("#704538")
const LEAF := Color("#759f43")
const PINE := Color("#216250")
const MAPLE := Color("#db7841")
var a: Node3D
var crown: ArrayMesh
var seedling := RandomNumberGenerator.new()

func _init(art: Node3D) -> void:
	a = art
	seedling.seed = 178
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array[PackedVector3Array] = []
	for row in 3:
		var points := PackedVector3Array()
		for i in 7:
			var angle := (i+row*0.49)*TAU/7
			var radius := (1.0 if row==1 else 0.72)*seedling.randf_range(0.90,1.10)
			points.append(Vector3(cos(angle)*radius,(row-1)*0.68+seedling.randf_range(-0.15,0.15),sin(angle)*radius))
		rows.append(points)
	for i in 7:
		var j := (i+1)%7
		a.face(mesh,Vector3.DOWN,rows[0][i],rows[0][j])
		a.face(mesh,Vector3.UP,rows[2][i],rows[2][j])
		for k in 2:
			a.face(mesh,rows[k][i],rows[k][j],rows[k+1][i])
			a.face(mesh,rows[k+1][i],rows[k][j],rows[k+1][j])
	crown = mesh.commit()

func cluster(root: Node3D,p: Vector3,size: Vector3,c: Color) -> MeshInstance3D:
	var leaf: MeshInstance3D = a.mesh(root,crown,p,c)
	leaf.scale = size
	leaf.rotation.y = seedling.randf_range(-PI,PI)
	return leaf

func branch(root: Node3D,start: Vector3,end: Vector3,r: float,tip: float,color := BARK) -> MeshInstance3D:
	var stick: MeshInstance3D = a.cylinder(root,(start+end)*0.5,r,start.distance_to(end)+0.012,color,7)
	stick.mesh.top_radius = tip
	stick.quaternion = Quaternion(Vector3.UP,start.direction_to(end))
	return stick

func grow(p: Vector3,h: float,kind: int) -> void:
	var root: Node3D = a.group(a,p)
	var bed: MeshInstance3D = a.cylinder(root,Vector3.UP*0.115,0.34,0.24,Color("#47594b"),8)
	bed.create_trimesh_collision()
	cluster(root,Vector3.UP*0.24,Vector3(0.48,0.16,0.43),Color("#557b41"))
	var stem: Node3D = a.group(root,Vector3.UP*0.29)
	stem.scale = Vector3.ONE*h
	stem.rotation.y = seedling.randf_range(-0.45,0.45)
	match kind:
		0: broadleaf(stem,LEAF)
		1: broadleaf(stem,MAPLE)
		2: spruce(stem)
		3: stump(stem)
		4: broadleaf(stem,Color("#4c9160"))
	for i in 5:
		var point := Vector3(0.32,0.31,0).rotated(Vector3.UP,i*TAU/5)
		cluster(root,point,Vector3(0.15,0.12,0.14),LEAF.darkened(i*0.076))
		if i%2==0: grass(root,point)

func broadleaf(root: Node3D,leaf: Color) -> void:
	var fork := Vector3(0.07,0.65,0)
	branch(root,Vector3.ZERO,Vector3(-0.06,0.35,0),0.17,0.106)
	branch(root,Vector3(-0.06,0.31,0),fork,0.11,0.086)
	for i in 4:
		var dir := Vector3(1,0,0).rotated(Vector3.UP,i*1.72+0.29)
		var elbow := fork+dir*0.24+Vector3.UP*(0.105+i*0.049)
		var end := elbow+dir*0.126+Vector3.UP*(0.13+0.095*(i%2))
		branch(root,fork,elbow,0.079,0.058)
		branch(root,elbow,end,0.059,0.032)
		var tone := leaf.darkened(0.16) if i==0 else leaf.lightened(i*0.043)
		cluster(root,end+Vector3.UP*0.10,Vector3(0.38,0.33,0.37),tone)
	branch(root,fork,Vector3(-0.08,1.29,-0.05),0.071,0.034)
	cluster(root,Vector3(-0.08,1.41,-0.05),Vector3(0.51,0.39,0.49),leaf.lightened(0.17))

func spruce(root: Node3D) -> void:
	branch(root,Vector3.ZERO,Vector3.UP*1.62,0.125,0.045)
	for i in 4:
		var base := 0.38+i*0.307
		var bough: MeshInstance3D = branch(root,Vector3.UP*base,Vector3.UP*(base+0.77-i*0.044),0.53-i*0.079,0.005,PINE.lightened(0.07*i))
		bough.rotation.y = i*0.52
		for j in 4:
			var tuft := Vector3(0.29-i*0.036,base+0.01,0).rotated(Vector3.UP,j*PI/2+i*0.66)
			branch(root,tuft,Vector3.UP*(base+0.40),0.18-i*0.02,0.01,PINE.lightened(0.07*i))

func stump(root: Node3D) -> void:
	branch(root,Vector3.ZERO,Vector3.UP*0.53,0.33,0.24)
	branch(root,Vector3.UP*0.53,Vector3.UP*0.557,0.215,0.20,Color("#daa165"))
	branch(root,Vector3(-0.08,0.23,0),Vector3(-0.38,0.61,-0.07),0.129,0.065)
	for i in 6:
		var p := Vector3(0.27,0.04,0).rotated(Vector3.UP,i*TAU/6)
		cluster(root,p,Vector3(0.19,0.20,0.16),Color("#699337"))
		if i%2==1: continue
		branch(root,p,p+Vector3.UP*0.31,0.039,0.03,Color("#f4ca98"))
		cluster(root,p+Vector3.UP*0.32,Vector3(0.135,0.079,0.125),Color("#e86a45"))

func grass(root: Node3D,pos: Vector3) -> void:
	for i in 3:
		var leaf: MeshInstance3D = cluster(root,pos+Vector3((i-1)*0.049,0.062,0),Vector3(0.038,0.14,0.026),LEAF.lightened(0.06*i))
		leaf.rotation.z = (1-i)*0.64

func edge(root: Node3D,side: int) -> void:
	for i in 13:
		var x := -1.72+i*0.286
		var p := Vector3(x,0.05,3.015)
		cluster(root,p,Vector3(0.27,0.112,0.21),Color("#517a3e"))
		if i%3==0: grass(root,p)
		var length := seedling.randi_range(2,7)
		for j in length:
			var point := Vector3(x+0.051*sin(i+j*2.7),0.035-0.134*j,3.15+0.04*sin(i))
			var hue := Color("#40804f").lightened(0.052*(j%3))
			var leaf := cluster(root,point,Vector3(0.12,0.15,0.096),hue)
			leaf.rotation.z = 0.66 if j%2==0 else -0.66
			if j==1 and i%3==1:
				cluster(root,point+Vector3(0,0.04,0.08),Vector3.ONE*0.082,Color("#ffac5e"))
	for i in 10:
		var p := Vector3(side*1.76,0.085,i*0.28-1.6)
		cluster(root,p,Vector3(0.19,0.13+0.065*sin(i),0.20),PINE.lightened(0.037*(i%4)))
		if i%2==0: grass(root,p)
	for i in 11:
		var p := Vector3(-1.61+0.30*i,0.072,-2.62+0.12*sin(i))
		cluster(root,p,Vector3(0.31,0.15,0.36),Color("#557d40"))
		if i%3==0:
			cluster(root,p+Vector3(0,0.075,0.29),Vector3(0.16,0.13,0.15),Color("#829087"))
