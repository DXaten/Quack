extends Node3D
## Все сцены разыгрываются в движке. Киношная камера и речные эффекты
## живут дольше одной диорамы, поэтому смена уровня не прерывает движение.
const OPENING := 0
const PASSAGE := 1
const ENDING := 2
const LINES := [
	"МАЯЧОК   Я вижу деревья… Они растут прямо над водой!",
	"МАЯЧОК   Слышите бой часов? Я под башней!",
	"МАЯЧОК   Здесь лёд. Мои колёса совсем замёрзли…",
	"МАЯЧОК   Два огня у воды! Меня несёт к причалу!"
]
const GOLD := Color("#ffd079")
const Art = preload("res://scripts/diorama_art.gd")
const Layout = preload("res://scripts/diorama_layout.gd")
var g: Node
var a: Node3D
var kind: int
var chapter: int
var target: int
var clock := 0.0
var swapped := false
var camera := Camera3D.new()
var original_size: float
var look: Vector3
var angle := Vector3(8.5,12,16)
var sailor: Node3D
var buoy: Node3D
var waterline := -0.945
var debris: Array[Node3D] = []
var foam: Array[Node3D] = []
var rain: Array[Node3D] = []
const CYAN := Color("#6fe1da")
var wave: MeshInstance3D
var ripples: Array[Node3D] = []
var pulse: MeshInstance3D
var base_angles := PackedVector3Array()
var surge: Array[Node3D] = []
var pieces: Array[Node3D] = []
var positions := PackedVector3Array()
var caption: Label
var heading: Label
var band := ColorRect.new()
var flash := ColorRect.new()
var rumble := AudioStreamPlayer.new()
var cue := 0
var notes := []
var stage := CanvasLayer.new()

func begin(game: Node,mode: int) -> void:
	g = game
	kind = mode
	chapter = g.map.id
	target = chapter+1 if kind==PASSAGE else g.unlocked
	if kind==OPENING:
		# У пролога своя декорация. Повтор из меню не меняет живую запись.
		g.art.hide()
		a = Art.new()
		add_child(a)
		a.build(Layout.new(0),false)
		a.return_deck.hide()
		a.contact.hide()
		a.reticle.hide()
		for signal_ring in a.signals: signal_ring.hide()
	else:
		a = g.art
		a.update_view(g,0.12)
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	original_size = a.camera.size
	look = a.camera.position-angle
	look.z += 0.10
	prepare_sea()
	make_titles()
	if kind==OPENING:
		notes = [[0.35,554],[0.65,830],[2.65,110],[3.04,147],[4.8,784],[5.06,523],[8.4,440],[8.65,660]]
		a.beacon.hide()
		a.duck.position = Vector3(-3.92,0.04,1.35)
		a.duck.rotation.y = -0.25
		a.drone.position = Vector3(-4.65,1.13,0.90)
		a.shadow.hide()
		create_river()
		create_storm()
	elif kind==PASSAGE:
		notes = [[0.2,659],[0.44,988],[2.45,784],[2.71,523],[4.13,330],[4.45,440],[4.78,554],[5.17,660]]
		collect_pieces()
		pulse = a.ring(self,Vector3(g.passenger.x,0.12,g.passenger.y),0.50,CYAN)
		pulse.material_override = a.material(CYAN,true)
		create_river()
	else:
		notes = [[0.5,523],[0.82,659],[1.14,784],[3.45,784],[3.75,988],[4.10,1047],[4.65,1319]]
		a.rope.hide()
		a.shadow.hide()
		sailor = a.beacon
		positions = PackedVector3Array([a.duck.position,sailor.position,a.drone.position])
	ambient()
	advance_time(0)

func prepare_sea() -> void:
	a.sea.scale = Vector3(5,1,6)
	a.camera.current = false
	camera.current = true

func make_titles() -> void:
	add_child(stage)
	stage.layer = 15
	for rect in [flash,band]:
		stage.add_child(rect)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.size = Vector2(1056,594)
	flash.color = Color.TRANSPARENT
	band.color = Color("#071827")
	band.position = Vector2(0,528)
	band.size = Vector2(1056,66)
	var bar := ColorRect.new()
	bar.color = band.color
	bar.size = Vector2(1056,48)
	stage.add_child(bar)
	heading = g.make_label(stage,"",Vector2(29,12),16,GOLD)
	caption = g.make_label(stage,"",Vector2(20,545),21,Color("#ebf7ff"))
	caption.size = Vector2(1016,32)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var skip_button: Button = g.button(stage,"Пропустить   ·   Esc",Vector2(853,4),skip)
	skip_button.add_theme_font_size_override("font_size",14)

# Шум воды с медленной модуляцией и глухой раскат во время удара волны.
func ambient() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 27
	var audio := AudioStreamWAV.new()
	var bytes := PackedByteArray()
	var count := 22050*(12 if kind==OPENING else 7)
	bytes.resize(count*2)
	var low := 0.0
	for i in count:
		var t := i/22050.0
		var noise := rng.randf_range(-1,1)
		low = lerpf(low,noise,0.045)
		var strength := 0.25+0.07*sin(t*3)
		var wave := 0.0
		if kind==OPENING:
			strength += 0.63*exp(-pow(t-3.65,2))
			wave = sin(t*TAU*(67-2*t))*0.17*exp(-pow((t-3.2)*2.1,2))
		var sample := (low+noise*0.046)*strength+wave
		bytes.encode_s16(i*2,roundi(clampf(sample,-1,1)*27000))
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = 22050
	audio.data = bytes
	add_child(rumble)
	rumble.stream = audio
	rumble.volume_db = -14
	rumble.play()

func create_river() -> void:
	# Этот Маячок плывёт за границей игрового поля между главами.
	sailor = a.make_beacon()
	sailor.reparent(self)
	buoy = a.group(sailor)
	for i in 12:
		var arc: Node3D = a.group(buoy)
		arc.rotation.y = i*TAU/12
		a.bevel_box(arc,Vector3(0,0.11,0.43),Vector3(0.24,0.17,0.15),Color("#ec7937") if i%3 else Color("#ffedc5"))
	for i in 11:
		var wood: Node3D
		if kind==OPENING or i%3==0:
			wood = a.bevel_box(self,Vector3.ZERO,Vector3(0.38+(i%3)*0.20,0.095,0.19),Color("#97664c"))
		elif chapter==0:
			wood = a.ball(self,Vector3.ZERO,Vector3(0.28,0.043,0.13),Color("#e79b98") if i%2 else Color("#5ab597"))
		elif chapter==1:
			wood = a.ring(self,Vector3.ZERO,0.23,Color("#d49c63"))
			for j in 3:
				a.box(wood,Vector3.ZERO,Vector3(0.51,0.035,0.045),Color("#d49c63")).rotation.y = j*PI/3
		elif chapter==2:
			wood = a.cylinder(self,Vector3.ZERO,0.23+0.07*(i%3),0.14,Color("#96d2e7"),6)
		else:
			wood = a.cylinder(self,Vector3.ZERO,0.13,0.16,Color("#c46d46"),8)
			a.ball(wood,Vector3.UP*0.13,Vector3.ONE*0.16,GOLD).material_override = a.material(GOLD,true)
		debris.append(wood)
	for i in 34:
		foam.append(a.ball(self,Vector3.ZERO,Vector3(0.115,0.034,0.066),Color("#a8e9df")))

func create_storm() -> void:
	for i in 190:
		var drop: Node3D = a.box(self,Vector3.ZERO,Vector3(0.009,0.13+0.03*(i%4),0.009),Color("#8ab9d1"))
		drop.rotation.x = -0.52
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rain.append(drop)
	# Единый гребень с движущимся фронтом пены. Брызги летят по параболам.
	var plane := PlaneMesh.new()
	plane.size = Vector2(18,6)
	plane.subdivide_width = 128
	plane.subdivide_depth = 55
	wave = a.mesh(self,plane,Vector3.ZERO,CYAN)
	wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float time;
varying vec3 local;
float edge(float x){return 0.21*sin(x*2.7+time*3.)+0.12*sin(x*5.2-time*4.9)+0.07*cos(x*9.+time*7.);}
void vertex(){
	local = VERTEX;
	float d=local.z-edge(local.x);
	float ridge=exp(-d*d*(d>0.?4.5:0.85));
	VERTEX.y+=ridge*(0.66+0.07*sin(local.x*7.+time*6.))+0.05*cos(d*8.+time*4.)-0.045;
}
void fragment(){
	float d=local.z-edge(local.x);
	float swirl=sin(local.x*14.+sin(d*14.+time*7.))*sin(d*18.+sin(local.x*12.-time*9.));
	float line=1.-smoothstep(0.06,0.26,abs(d-0.04)+0.125*swirl);
	float lace=smoothstep(0.62,0.92,swirl)*(1.-smoothstep(0.0,1.8,abs(d)));
	vec3 sea=mix(vec3(0.018,0.23,0.30),vec3(0.08,0.63,0.64),exp(-d*d*2.3));
	ALBEDO=mix(sea,vec3(0.83,0.99,0.97),clamp(line+lace,0.,1.));
	ALPHA=(1.-smoothstep(0.46,0.96,d))*smoothstep(-2.2,-0.08,d)*0.98;
}
"""
	wave.material_override = material
	for i in 100:
		var drop: MeshInstance3D = a.ball(self,Vector3.ZERO,Vector3.ONE*0.04,Color("#c1ebe8"))
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		surge.append(drop)
	for i in 15:
		var ripple: MeshInstance3D = a.ring(self,Vector3.ZERO,0.25,Color("#6cadba"))
		ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ripples.append(ripple)

func water_effects(t: float,z: float) -> void:
	wave.position = Vector3(0,waterline,z)
	wave.visible = t>2.0 and t<5.55
	wave.material_override.set_shader_parameter("time",t)
	for i in surge.size():
		var age := fposmod(t*1.68+0.618*i,1.0)
		var x := -6.5+fposmod(i*2.149,9.5)
		var h := (0.50+0.36*sin(i*2.7))*4.0*age*(1-age)
		surge[i].visible = wave.visible
		surge[i].position = Vector3(x+age*0.26,waterline+0.32+h,z+0.24*sin(x*2.7+t*3)-age*0.74)
		surge[i].scale = Vector3(0.067,0.13,0.058)*(1-age*0.86)
		surge[i].rotation.x = age*2.5
	for i in ripples.size():
		var age := fposmod(t*1.07+i*0.381,1.0)
		ripples[i].position = Vector3(-5.4+fposmod(i*2.462,9),waterline+0.009,0.34+fposmod(i*1.23,5.6))
		ripples[i].visible = t>3.64 and t<9.3
		ripples[i].scale = Vector3(age,0.1,age)*0.81+Vector3.ONE*0.001

func smooth(t: float,start: float,stop: float) -> float:
	return smoothstep(start,stop,t)

func frame(point: Vector3,size: float,orbit := 0.0) -> void:
	camera.position = point+Vector3(8.5,12,15.9).rotated(Vector3.UP,orbit)
	camera.look_at(point)
	camera.size = size

func skip() -> void:
	if kind==PASSAGE and swapped:
		assemble(1.0)
		a.sea.scale = Vector3.ONE
		a.detail.mist.material_override.set_shader_parameter("strength",1.0)
		a.beacon.show()
		a.sea.position.y = -1.02
	g.end_story(kind,target)

func advance_time(dt: float) -> void:
	clock += dt
	while cue<notes.size() and clock>=notes[cue][0]:
		g.sound(notes[cue][1])
		cue += 1
	match kind:
		OPENING: opening(clock)
		PASSAGE: passage(clock)
		ENDING: ending(clock)

func drift_actor(pos: Vector3,t: float,power: float) -> void:
	sailor.position = pos+Vector3.UP*sin(t*5.2)*0.056*power
	sailor.rotation = Vector3(0.13*cos(t*4)*power,0.32+0.6*sin(t*2.7)*power,0.21*sin(t*5.3)*power)
	buoy.visible = power>0.01
	buoy.scale = Vector3.ONE*maxf(0.01,power)
	for i in debris.size():
		var p := Vector3(fposmod(i*2.83+t*0.8,10.0)-5,0,(1.0+i%4*0.47)*(-1 if i%2 else 1))
		debris[i].position = Vector3(pos.x,waterline+0.04,pos.z)+p
		debris[i].rotation.y = t*0.57+i*2.48
		debris[i].visible = power>0.2
	for i in foam.size():
		var age := fposmod(t*1.52+i*0.173,1.0)
		var width := (0.27+age*0.49)*(-1 if i%2 else 1)
		foam[i].position = Vector3(pos.x-0.18-age*1.82,waterline+0.028,pos.z+width+0.09*sin(i))
		foam[i].visible = power>0.01
		foam[i].scale = Vector3(0.22,0.035,0.078)*maxf(0.001,(1-age)*power)

func opening(t: float) -> void:
	heading.text = "ПО ТЕЧЕНИЮ     /     До рассвета"
	var flood := smooth(t,2.4,4.0)
	var surge_run := smooth(t,3.55,5.6)
	var drift := smooth(t,3.62,9.9)
	var focus := smooth(t,2.9,6.12)
	var calm := smooth(t,6.0,9.9)
	var surge_z := -6.0+(t-2.26)*5.5
	waterline = -0.945+1.24*flood-0.64*calm
	a.sea.position.y = waterline-0.075
	a.sunlight.light_energy = 0.41-0.25*smooth(t,0.6,2.25)+0.21*calm
	flash.color = Color(0.7,0.85,1.0,0.4*exp(-pow((t-2.63)*9,2)))
	for i in rain.size():
		var p := Vector3(fposmod(i*2.519,12.0)-8.5,fposmod(5-i*1.73-t*7.7,5.0),fposmod(i*3.114+t*2.71,10.0)-3.5)
		rain[i].position = p
		rain[i].scale.y = maxf(0.001,smooth(t,0.3,1.8)*(1-calm))
		rain[i].visible = t>0.3 and calm<0.98
	water_effects(t,surge_z)
	var impact := exp(-pow((t-3.78)*3.95,2))
	var robot := Vector3(-2.51+drift*7.0,lerpf(0.05,waterline,focus),1.70+surge_run*2.70)
	robot.y = maxf(robot.y,waterline)+0.58*impact
	drift_actor(robot,t,smooth(t,3.44,4.12))
	sailor.rotation.z += 0.62*impact
	a.duck.position.y = maxf(0.04,waterline)+0.03*absf(sin(t*6))+0.28*impact
	a.duck.position.z = 1.35+0.38*smooth(t,3.54,4.24)
	for i in 2:
		a.wings[i].rotation.x = (1 if i==0 else -1)*(0.28+0.92*impact+0.3*surge_run)
	a.saucer.rotation.x = -0.37*impact
	a.duck.rotation.y = -0.34-0.52*surge_run
	a.duck.rotation.z = -0.11*sin(t*7)*flood
	a.drone.position = Vector3(-4.66+drift*6.6,1.05+0.09*sin(t*4)+0.5*flood,0.77+surge_run*2.48)
	a.saucer.rotation.y = t*2
	var aim := Vector3(-3.46,0.52,1.35).lerp(robot+Vector3.UP*0.32,focus)
	aim += impact*Vector3(0.038*sin(t*48),0.045*sin(t*55),0)
	frame(aim,4.15+1.66*smooth(t,1.2,3.2)-2.34*focus,-0.23+0.24*drift)
	if t<2.6: caption.text = "МАЯЧОК   Ещё один обход, и домой?"
	elif t<5.4: caption.text = "КРЯК   Дамбу прорвало! Держись!"
	elif t<8.05: caption.text = "МАЯЧОК   Меня уносит! Вы меня слышите?"
	else: caption.text = "ШАЙБА   Нужны четыре буя. Они поднимут мост в порту."
	if t>10.55: flash.color = Color(0.04,0.11,0.18,smooth(t,10.55,11))
	if t>=11.0: skip()

func collect_pieces() -> void:
	pieces.clear()
	positions.clear()
	base_angles.clear()
	for node in a.get_children():
		if node is Node3D and node!=a.sea and node!=a.detail.mist and node!=a.camera and node!=a.sunlight:
			pieces.append(node)
			positions.append(node.position)
			base_angles.append(node.rotation)

func assemble(progress: float) -> void:
	# Очерёдность сборки зависит от берега и высоты детали. Все координаты
	# восстанавливаются по исходному снимку, без накопления погрешности.
	for i in pieces.size():
		var pos := positions[i]
		# Уходящий причал движется целиком, герои остаются на палубе.
		if not swapped:
			pieces[i].position = pos+Vector3(0,-5.8,-1.7)*smooth(1-progress,0.42,1.0)
			continue
		var bank := clampf((pos.x+5.9)/11.8,0,1)
		var tier := clampf((pos.y+0.6)/2.5,0,1)
		var lag := 0.30*bank+0.17*tier
		if pieces[i] in [a.duck,a.drone,a.shadow,a.beacon]:
			# В конце сборки герои мягко приземляются на готовые площадки.
			var land := smooth(progress,0.78,0.97)
			var scale_in := maxf(0.001,smooth(progress,0.76,0.90))
			if pieces[i]!=a.shadow:
				pieces[i].position = pos+Vector3.UP*(1-land)*0.82
			pieces[i].scale = Vector3.ONE*scale_in
			continue
		var amount := smooth(progress,lag,lag+0.43)
		# Вначале входят основания, затем настилы и детали. В конце лёгкая
		# пружинящая посадка. На последнем кадре возвращаем точные координаты.
		var settle := sin((amount-0.72)*PI/0.28)*0.115 if amount>0.72 else 0.0
		var shift := (1-amount)*(2*bank-1)
		pieces[i].position = pos+Vector3(1.35*shift,(amount-1.0)*5.8+settle,0.58*shift)
		pieces[i].rotation = base_angles[i]+Vector3(0,0.16*shift,0.11*shift)
		if progress>=1:
			pieces[i].position = pos
			pieces[i].rotation = base_angles[i]

func passage(t: float) -> void:
	pulse.visible = t<1.38
	var signal_age := fposmod(t*1.52,1.0)
	pulse.scale = Vector3.ONE*(0.2+signal_age*2.7)
	pulse.position.y = 0.12+signal_age*0.68
	var follow := smooth(t,0.37,2.34)
	var reveal := smooth(t,3.18,5.94)
	if not swapped and t>=3.0:
		swapped = true
		g.load_level(target)
		a = g.art
		prepare_sea()
		collect_pieces()
		original_size = a.camera.size
		look = a.camera.position-angle+Vector3(0,0,0.1)
	if swapped:
		assemble(clampf((t-3.28)/2.57,0,1))
		a.sea.scale = Vector3.ONE.lerp(Vector3(5,1,6),1-smooth(t,5.29,6.04))
	else:
		assemble(1-clampf((t-1.41)/1.50,0,1))
	var river := follow*(1-reveal)
	var haze := 1.0-0.82*river
	if a.harbor: a.harbor.update(g.elapsed+t-6.12,reveal)
	if a.bay:
		a.bay.weather(g.elapsed+(t-6.12 if swapped else t))
		haze *= 0.48
	a.detail.mist.material_override.set_shader_parameter("strength",haze)
	var x := lerpf(-6.3,7.5,smooth(t,0.6,5.65))
	var river_pos := Vector3(x,waterline,4.31+sin(t*3)*0.15)
	var dock := 0.0
	if target==Layout.PORT and swapped:
		# В последней главе вода подносит героя прямо к настилу.
		dock = smooth(t,3.8,5.55)
		river_pos = river_pos.lerp(Vector3(g.map.goal.x,g.map.top+0.04,g.map.goal.y),dock)
		a.beacon.visible = dock>=1
		if dock>=1:
			a.beacon.position = positions[pieces.find(a.beacon)]
			a.beacon.scale = Vector3.ONE
	drift_actor(river_pos,t,1-dock)
	sailor.visible = dock<1
	if target==Layout.PORT: sailor.rotation.y *= 1-dock
	var close := river_pos+Vector3.UP*0.42
	var focus := look.lerp(close,follow*(1-reveal))
	var size := lerpf(original_size,3.98,follow*(1-reveal))
	frame(focus,size,river*(-0.55+0.45*smooth(t,1.8,4.9)))
	heading.text = "БУИ ДЛЯ МОСТА   %02d / 04" % (chapter+1) if t<3.66 else "ГЛАВА   %02d" % (target+1)
	if t<1.46: caption.text = "ШАЙБА   Буй %d из 4 подключён. Слышу Маячка!" % (chapter+1)
	elif t<4.4: caption.text = LINES[chapter]
	else: caption.text = g.map.NAMES[target]
	if t>5.85:
		sailor.hide()
		for item in debris+foam: item.hide()
	if t>=6.12: skip()

func ending(t: float) -> void:
	if a.harbor: a.harbor.update(g.elapsed+t)
	var meet := smooth(t,0.22,2.11)
	var home := Vector3(g.map.home.x,0.04,g.map.home.y)
	a.duck.position = positions[0].lerp(home+Vector3(-0.49,0,0),meet)
	a.duck.rotation.y = lerp_angle(g.facing,-0.64,meet)
	sailor.position = positions[1].lerp(home+Vector3(0.57,0,0),meet)
	sailor.rotation.y = lerp_angle(g.tow_yaw,-0.48,meet)
	a.drone.position = positions[2].lerp(home+Vector3(-0.05,1.22,-0.62),meet)+Vector3.UP*0.043*sin(t*4.3)
	a.saucer.rotation.y = t
	a.torso.rotation.z = -0.19*sin(t*5)*exp(-pow(t-3.7,2))
	a.cabin.position.y = 0.12*absf(sin(t*5))*exp(-pow(t-4.78,2))
	var near := smooth(t,0.0,2.29)
	frame(look.lerp(home+Vector3.UP*0.69,near),lerpf(original_size,3.26,near),-0.36*near)
	heading.text = "ЛУННЫЙ ПОРТ     /     На связи"
	if t<2.1: caption.text = "ШАЙБА   Трос закреплён. Все на берегу."
	elif t<4.1: caption.text = "МАЯЧОК   Вы всё-таки меня услышали."
	else: caption.text = "КРЯК   Конечно. А теперь домой. Вместе."
	if t>6.05: flash.color = Color(0.04,0.11,0.18,smooth(t,6.05,6.55))
	if t>=6.55: skip()
