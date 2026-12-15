extends "res://scripts/diorama_art.gd"
## Живой титульный экран в отдельном 3D-мире. В нём нет коллизий уровня.
const GOLD := Color("#ffc368")
const DARK := Color("#112936")
const CYAN := Color("#55efdf")
var age := 0.0
var halo_material: ShaderMaterial
var rays: Node3D
var dust: Array[Node3D] = []
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 701
	# Объекты, которые обычно появляются при сборке игровой карты.
	add_child(dots)
	add_child(camera)
	camera.fov = 45
	camera.position = Vector3(0,1.70,5.6)
	camera.rotation.x = -0.105
	camera.current = true
	var sky := WorldEnvironment.new()
	var env := Environment.new()
	sky.environment = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#729394")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#95bacc")
	env.ambient_light_energy = 0.38
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 4.0
	env.fog_depth_end = 48.0
	env.fog_depth_curve = 0.82
	env.fog_light_color = Color("#729394")
	env.fog_density = 1.0
	add_child(sky)
	sunlight = DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-34,-46,0)
	sunlight.light_color = Color("#ffdfad")
	sunlight.light_energy = 0.68
	sunlight.shadow_enabled = true
	sunlight.directional_shadow_max_distance = 13
	add_child(sunlight)
	halo_material = ShaderMaterial.new()
	halo_material.shader = Shader.new()
	halo_material.shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
void vertex(){
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
	float d=length(UV-0.5)*2.;
	ALBEDO=vec3(1.,0.46,0.12);
	ALPHA=(0.24*exp(-5.*d*d)+0.87*exp(-52.*d*d))*(1.-smoothstep(.72,1.,d));
}
"""
	waterfront()
	town()
	tower()
	pier()
	duck = make_duck()
	duck.position = Vector3(1.19,0.195,1.64)
	duck.rotation.y = -2.30
	duck.get_child(duck.get_child_count()-1).hide()
	drone = make_drone()
	drone.scale = Vector3.ONE*0.77
	for item in [reticle,shadow,contact]: item.hide()
	for i in 41:
		var mote := ball(self,Vector3.ZERO,Vector3.ONE*rng.randf_range(0.007,0.022),GOLD)
		mote.material_override = material(GOLD,true)
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dust.append(mote)
	_process(0.0)

func bulb(root: Node3D,p: Vector3,r: float,power := 0.0) -> void:
	var core := ball(root,p,Vector3.ONE*r*2,GOLD)
	core.material_override = material(Color("#ffe8ac"),true)
	core.material_override.emission_energy_multiplier = 3.0
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*r*20
	var light := mesh(root,quad,p+Vector3(0,0,r),GOLD)
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light.material_override = halo_material
	if power>0:
		var source := OmniLight3D.new()
		source.position = p
		source.light_color = Color("#ffae57")
		source.light_energy = power
		source.omni_range = 2.85
		root.add_child(source)

func line(root: Node3D,p: Vector3,q: Vector3,r: float,c: Color) -> void:
	var rod := box(root,(p+q)*0.5,Vector3(r,r,p.distance_to(q)+r*0.42),c)
	rod.look_at(q)

func cable(p: Vector3,q: Vector3,drop: float,count: int) -> void:
	var last := p
	for i in 36:
		var t := (i+1)/36.0
		var point := p.lerp(q,t)-Vector3.UP*4*drop*t*(1-t)
		line(self,last,point,0.019,DARK)
		last = point
	for i in count:
		var t := (i+0.5)/count
		var point := p.lerp(q,t)-Vector3.UP*4*drop*t*(1-t)
		cylinder(self,point-Vector3.UP*0.07,0.032,0.16,DARK,8)
		bulb(self,point-Vector3.UP*0.18,0.055)

func waterfront() -> void:
	var surface := PlaneMesh.new()
	surface.size = Vector2(150,150)
	sea = mesh(self,surface,Vector3.ZERO,DARK)
	var wm := ShaderMaterial.new()
	wm.shader = Shader.new()
	wm.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 p;
void vertex(){ p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
float band(float x,float phase){
	return sin(x+sin(x*0.61+phase)+phase)*0.5+0.5;
}
void fragment(){
	float t=TIME*0.76;
	float z=p.z*12.+p.x*0.37;
	float small=band(z*2.9,t*2.1);
	float chop=band(z+0.65*sin(p.x*3.1+t),t)+small*0.45;
	float roll=band(p.z*3.1+p.x*0.77,t*0.6);
	float u=SCREEN_UV.x+0.072*(chop-0.6)+0.017*roll;
	vec3 base=mix(vec3(.014,.075,.10),vec3(.11,.29,.30),roll*0.51+chop*0.28);
	float glow=exp(-abs(u-.573)*25.)+0.6*exp(-abs(u-.874)*32.)+0.4*exp(-abs(u-.448)*43.);
	ALBEDO=base+vec3(1.,.50,.14)*glow*(.17+.8*smoothstep(.70,1.26,chop))+vec3(.07,.17,.16)*smoothstep(1.17,1.43,chop);
}
"""
	sea.material_override = wm

func town() -> void:
	for row in 3:
		for i in 18:
			var x := (i-8.5)*(2.18+row*0.94)
			var z := -12.0-row*9.5-rng.randf_range(0,3.8)
			var h := rng.randf_range(1.2,3.3)+row*1.6
			var w := 2.06+row*0.85
			var block := group(self,Vector3(x,0,z))
			box(block,Vector3(0,h/2-0.15,0),Vector3(w,h+0.30,2.1),DARK)
			box(block,Vector3(0,h,0),Vector3(w+0.13,0.17,2.25),INK)
			if i%3==0:
				cylinder(block,Vector3(0.44,h+0.74,0),0.22,1.62,DARK,9)
			if row>0: continue
			for floor_id in 2:
				for j in 4:
					var window := box(block,Vector3(-0.74+j*0.47,h-0.48-floor_id*0.7,1.06),Vector3(0.21,0.32,0.04),INK)
					if rng.randf()<0.34: window.material_override = material(GOLD,true)
	for side in [-1,1]:
		var root := group(self,Vector3(side*6.8,0,-3.8))
		box(root,Vector3(0,1.62,0),Vector3(4.0,3.8,4.0),DARK)
		box(root,Vector3(0,3.52,0),Vector3(4.28,0.25,4.21),STRUCTURE)
		for j in 4:
			cylinder(root,Vector3(-side*2.11,1.46,-1.5+j),0.14,3.9,INK,9)
			bulb(root,Vector3(-side*2.29,1.07,-1.5+j),0.077)
		for j in 3:
			box(root,Vector3(-side*2.02,2.78,-1.05+j),Vector3(0.06,0.49,0.55),GOLD).material_override = material(GOLD,true)
	for i in 13:
		var p := Vector3(-5.4+i*0.92,0,-6.8)
		cylinder(self,p,0.075,0.99,INK,8)
		box(self,p+Vector3.UP*0.46,Vector3(0.96,0.084,0.26),DARK)
		if i%3==0: bulb(self,p+Vector3.UP*0.62,0.07)

func tower() -> void:
	var root := group(self,Vector3(1.54,0,-8.7))
	var wall := cylinder(root,Vector3(0,1.63,0),0.94,3.54,Color("#abbab1"),12)
	wall.mesh.top_radius = 0.53
	for y in [0.44,2.1,3.36]:
		cylinder(root,Vector3.UP*y,0.98 if y<1.0 else 0.79,0.32 if y==2.1 else 0.17,Color("#823c2e"),12)
	for i in 12:
		var frame := group(root)
		frame.rotation.y = TAU*i/12
		cylinder(frame,Vector3(0.52,3.79,0),0.039,0.85,DARK,6)
		cylinder(frame,Vector3(0.75,3.58,0),0.018,0.34,DARK,6)
	ring(root,Vector3.UP*3.74,0.75,DARK)
	var roof := cylinder(root,Vector3.UP*4.43,0.80,0.54,Color("#783e2c"),12)
	roof.mesh.top_radius = 0.07
	cylinder(root,Vector3.UP*4.78,0.035,0.43,DARK,6)
	bulb(root,Vector3.UP*3.88,0.29,1.2)
	rays = group(root,Vector3.UP*3.88)
	var ray_mat := ShaderMaterial.new()
	ray_mat.shader = Shader.new()
	ray_mat.shader.code = """
shader_type spatial;
render_mode blend_add,unshaded,cull_disabled,depth_draw_never;
void fragment(){
	ALBEDO=vec3(1.,.79,.44);
	ALPHA=.22*pow(1.-UV.y,1.8);
}
"""
	for i in 2:
		var beam := cylinder(rays,Vector3(0,0,6.0 if i==0 else -6.0),1.55,12,GOLD)
		beam.mesh.top_radius = 0.12
		beam.rotation.x = -PI/2 if i==0 else PI/2
		beam.material_override = ray_mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func pier() -> void:
	var root := group(self,Vector3(2.07,0,2.0))
	root.rotation.y = -0.29
	for i in 12:
		var z := (i-5.5)*0.245
		var tint := Color("#405059").lightened(rng.randf()*0.06)
		bevel_box(root,Vector3(0,0.075,z),Vector3(3.43,0.22,0.239),tint,0.012)
		for x in [-1.51,1.51]:
			cylinder(root,Vector3(x,0.19,z),0.024,0.009,INK,7)
	bevel_box(root,Vector3(-1.77,0.074,0),Vector3(0.145,0.25,3.02),DARK)
	for z in [-1.18,1.18]:
		cylinder(root,Vector3(-1.79,0.16,z),0.11,0.84,DARK,9)
		for y in [0.42,0.48]:
			cylinder(root,Vector3(-1.79,y,z),0.118,0.038,Color("#a0794c"),9)
	var lamp := group(self,Vector3(2.24,0.19,2.10))
	cylinder(lamp,Vector3.UP*0.13,0.102,0.3,DARK,9)
	cylinder(lamp,Vector3.UP*0.32,0.145,0.05,INK,9)
	bulb(lamp,Vector3.UP*0.48,0.105,1.46)
	cylinder(lamp,Vector3.UP*0.63,0.157,0.08,INK,9)
	var pole := group(self,Vector3(3.74,0,0.1))
	cylinder(pole,Vector3.UP*1.83,0.093,4.14,DARK,10)
	box(pole,Vector3.UP*3.28,Vector3(0.92,0.09,0.1),DARK)
	cable(Vector3(-4.3,5.75,-1.7),Vector3(3.74,3.48,0.1),1.58,9)
	cable(Vector3(0.52,5.75,-1.6),Vector3(3.74,3.14,0.1),1.12,0)
	cable(Vector3(3.74,3.14,0.1),Vector3(3.7,1.88,-9),0.66,6)

func _process(dt: float) -> void:
	age += dt
	camera.position.x = 0.036*sin(age*0.25)
	camera.position.y = 1.7+0.017*sin(age*0.58)
	drone.position = Vector3(2.24+0.076*sin(age*0.89),1.64+0.072*sin(age*1.72),0.63)
	saucer.rotation.y = age*0.54
	saucer.rotation.z = 0.067*sin(age*1.12)
	torso.position.y = 0.012*sin(age*2.15)
	torso.rotation.z = -0.03+0.038*sin(age*1.13)
	duck.rotation.y = -2.29+0.15*sin(age*0.72)
	rays.rotation.y = 1.43+0.39*sin(age*0.48)
	for i in dust.size():
		dust[i].position = Vector3(-3.5+fposmod(i*2.67+age*0.091,8.),0.22+fposmod(i*0.729+0.13*age,3.0),-2.7+sin(i*2.6)*3.2)
