extends Node3D
## Один физический тик и один набор правил обслуживают живую запись и повтор.
## В записи мост доступен для репетиции. В повторе его готовит игрок за Шайбу.
const Story = preload("res://scripts/flood_story.gd")
var story: Node3D
var hud := CanvasLayer.new()
const Title = preload("res://scripts/title_screen.gd")
var title := Title.new()
var has_run := false
var play_after_intro := false
var seen := false
const Art = preload("res://scripts/diorama_art.gd")
enum Phase { READY, RECORD, ARMED, REPLAY, EVAC, WON, LOST }
const Layout = preload("res://scripts/diorama_layout.gd")
const SAVE := "user://quack_3d.cfg"
var map := Layout.new(0)
var unlocked := 0
var completed := -1
var subtitle: Label
var gait := 0.0
var walking := false
var glide := Vector2.ZERO
var link_hold := 0.0
const ICE_ACCEL := 5.2
var wheel_angle := 0.0
var tow_yaw := 0.0
var rolling := false
var tow_length := 0.58
var tow_pitch := 0.0
const DUCK_SPEED := 2.2
const DRONE_SPEED := 3.0
const RECORD_SECONDS := 5.0
const PLATE_RADIUS := 0.53
const BRIDGE_SECONDS := 0.12
const TURN_SECONDS := 0.12
var phase := Phase.READY
var duck := map.start
var drone := map.spawn
var passenger := map.goal
var commands := PackedVector2Array()
var tape := PackedVector2Array()
var frame := 0
var turned := false
var held := false
var turn_charge := 0.0
var attached := false
var return_open := false
var fall_y := 0.0
var facing := 0.0
var elapsed := 0.0
var paused := false
var intro := true
var failure_evac := false
var problem := ""
var art := Art.new()
var status: Label
var bubble: Label
var progress := ProgressBar.new()
var overlay := ColorRect.new()
var overlay_title: Label
var overlay_copy: Label
var start_button: Button
var note_age := 0.0
var last_note := ""
var chime := AudioStreamPlayer.new()
var duck_body: CharacterBody3D
var drone_body: CharacterBody3D
var destination := Vector2.ZERO
var has_destination := false
var bridge_angle := 0.0
var bridge_height := 0.0

func _ready() -> void:
	Campaign.set_playing(false)
	register_keys()
	var profile := ConfigFile.new()
	if profile.load(SAVE)==OK:
		seen = profile.get_value("3d","flood_seen",false)
		completed = clampi(int(profile.get_value("3d","completed",-1)),-1,Layout.NAMES.size()-1)
	unlocked = mini(completed+1,Layout.NAMES.size()-1)
	duck_body = actor_body(0.38,1.04)
	drone_body = actor_body(0.52,0.30)
	add_child(chime)
	chime.volume_db = -17
	build_ui()
	add_child(title)
	title.build(self)
	load_level(unlocked)
	show_intro()

func load_level(index: int) -> void:
	if index>unlocked or index<0: return
	if art.is_inside_tree():
		remove_child(art)
		art.queue_free()
		art = Art.new()
	map = Layout.new(index)
	map.relays = clampi(completed+1,0,4)
	add_child(art)
	art.build(map)
	subtitle.text = "%02d  ·  %s" % [index+1,Layout.NAMES[index]]
	reset_level()
	art.update_view(self,1)
	close_overlay()

func win() -> void:
	phase = Phase.WON
	sound(988)
	completed = maxi(completed,map.id)
	unlocked = mini(completed+1,Layout.NAMES.size()-1)
	save_progress()
	begin_story(Story.ENDING if map.id==Layout.PORT else Story.PASSAGE)

func begin_story(kind: int) -> void:
	if story!=null: return
	hud.hide()
	story = Story.new()
	add_child(story)
	story.begin(self,kind)

func end_story(kind: int,target: int) -> void:
	var old := story
	story = null
	remove_child(old)
	old.queue_free()
	if kind==Story.OPENING:
		seen = true
		save_progress()
		art.show()
		art.camera.current = true
		if play_after_intro:
			play_after_intro = false
			has_run = true
			close_overlay()
		else:
			show_intro()
		return
	# В середине перехода следующий уровень уже собран за кадром.
	if kind!=Story.PASSAGE or map.id!=target:
		load_level(target)
	else:
		art.camera.current = true
		art.update_view(self,1)
	hud.show()
	if kind!=Story.PASSAGE:
		has_run = false
		show_intro()

func save_progress() -> void:
	var profile := ConfigFile.new()
	profile.set_value("3d","flood_seen",seen)
	profile.set_value("3d","completed",completed)
	if profile.save(SAVE)!=OK: push_warning("Не удалось сохранить прохождение")

func actor_body(radius: float,height: float) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	return body

func move_actor(body: CharacterBody3D,at: Vector2,step: Vector2,height: float) -> Vector2:
	# Обе машины скользят вдоль препятствий. Меши архитектуры имеют
	# статические коллайдеры, поэтому пройти сквозь колонну нельзя.
	body.position = Vector3(at.x,height,at.y)
	var remaining := Vector3(step.x,0,step.y)
	for attempt in 2:
		if remaining.length_squared()<0.0000001:
			break
		var hit := body.move_and_collide(remaining)
		if hit==null:
			break
		remaining = hit.get_remainder().slide(hit.get_normal())
		remaining.y = 0
	return Vector2(body.position.x,body.position.z)

func register_keys() -> void:
	for binding in [["left",KEY_A,KEY_LEFT],["right",KEY_D,KEY_RIGHT],
			["up",KEY_W,KEY_UP],["down",KEY_S,KEY_DOWN],
			["action",KEY_SPACE],["reset_tape",KEY_R],["interact",KEY_E]]:
		var action := StringName(binding[0])
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		for code in binding.slice(1):
			var key := InputEventKey.new()
			key.physical_keycode = code
			InputMap.action_add_event(action,key)

func _unhandled_input(event: InputEvent) -> void:
	if story!=null:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ESCAPE,KEY_SPACE]:
			get_viewport().set_input_as_handled()
			story.skip()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if not intro:
			toggle_pause()
		return
	if intro or paused:
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		if phase in [Phase.RECORD,Phase.REPLAY,Phase.EVAC]:
			var origin := art.camera.project_ray_origin(event.position)
			var ray := art.camera.project_ray_normal(event.position)
			if phase==Phase.REPLAY:
				var ground := origin-ray*(origin.y/ray.y)
				destination = Vector2(ground.x,ground.z)
				# Клик по верхней грани пульта направляет дрон точно в центр.
				var top := origin+ray*((0.17-origin.y)/ray.y)
				for pad: Vector2 in [map.pad_a,map.pad_b]:
					if Vector2(top.x,top.z).distance_to(pad)<0.53:
						destination = pad
						break
				if map.id>0:
					destination.x = minf(destination.x,-Layout.EDGE-0.42)
			else:
				destination = map.pick(origin,ray,return_open)
			has_destination = true
		return
	if event.is_action_pressed("action"):
		advance()
	elif event.is_action_pressed("reset_tape"):
		reset_level()
	elif event.is_action_pressed("interact") and phase==Phase.EVAC:
		toggle_tow()

func reset_level() -> void:
	phase = Phase.READY
	commands.clear()
	tape.clear()
	attached = false
	return_open = false
	passenger = map.goal
	problem = ""
	reset_actors()
	art.path_preview(tape)
	last_note = ""

func reset_actors() -> void:
	map.reset(false)
	link_hold = 0
	glide = Vector2.ZERO
	walking = false
	rolling = false
	gait = 0
	tow_length = 0.58
	tow_pitch = 0
	wheel_angle = 0
	tow_yaw = 0
	duck = map.start
	drone = map.spawn
	turned = false
	held = false
	turn_charge = 0
	frame = 0
	fall_y = 0
	facing = -0.75
	has_destination = false
	bridge_angle = 0
	bridge_height = 0

func advance() -> void:
	match phase:
		Phase.READY:
			start_recording()
		Phase.RECORD:
			if duck.distance_to(map.goal)<0.55:
				finish_recording()
		Phase.ARMED:
			reset_actors()
			map.reset(true)
			phase = Phase.REPLAY
			bridge_angle = PI/2
			bridge_height = -0.75
			art.update_view(self,0)
			sound(440)
		Phase.LOST:
			if failure_evac:
				duck = map.goal-Vector2(0.55,0)
				tow_pitch = 0
				tow_yaw = 0
				passenger = map.goal
				attached = false
				return_open = false
				fall_y = 0
				phase = Phase.EVAC
				map.rescue_time = 0
				art.dots.hide()
				has_destination = false
			elif commands.is_empty():
				start_recording()
			else:
				reset_actors()
				phase = Phase.ARMED

func start_recording() -> void:
	reset_level()
	phase = Phase.RECORD
	tape.append(duck)
	sound(523)

func finish_recording() -> void:
	if duck.distance_to(map.goal)>0.55:
		commands.clear()
		fail("Не дошёл до цели. Пробел — новая запись.",false)
		return
	phase = Phase.ARMED
	reset_actors()
	art.path_preview(tape)
	art.dots.show()
	sound(660)

func movement_direction(dt: float) -> Vector2:
	# D/вправо ведёт вдоль моста. В изометрической камере игроку
	# больше не нужно подбирать две клавиши для прямого прохода.
	var input := Input.get_vector("left","right","up","down")
	if not input.is_zero_approx():
		has_destination = false
		return input
	if not has_destination:
		return Vector2.ZERO
	var at := drone if phase==Phase.REPLAY else duck
	var offset := destination-at
	var speed := DRONE_SPEED if phase==Phase.REPLAY else (1.65 if attached else DUCK_SPEED)
	if offset.length()<0.035:
		has_destination = false
		return Vector2.ZERO
	if map.id==Layout.ICE and phase==Phase.RECORD and absf(duck.x)<Layout.EDGE:
		# При движении мышью начинаем торможение с учётом тормозного пути.
		var brake_speed := sqrt(2*ICE_ACCEL*offset.length())
		return offset.normalized()*minf(1,brake_speed/speed)
	return offset.normalized()*minf(1,offset.length()/(speed*dt))

func _physics_process(dt: float) -> void:
	if story!=null or paused or intro:
		return
	walking = false
	rolling = false
	var direction := movement_direction(dt)
	match phase:
		Phase.RECORD:
			if direction.is_zero_approx():
				if map.id==2: update_lift(dt)
				elif map.id==Layout.PORT: sail(dt)
			commands.append(direction)
			move_duck(direction,dt)
			frame += 1
			tape.append(duck)
			if phase==Phase.RECORD:
				if duck.distance_to(map.goal)<0.5 or frame>=roundi(RECORD_SECONDS*Engine.physics_ticks_per_second):
					finish_recording()
		Phase.REPLAY:
			# Шайба и очередная команда Кряка обновляются в одном тике.
			var step := direction*DRONE_SPEED*dt
			drone = move_actor(drone_body,drone,step,0.85).clamp(Vector2(-5.8,-3.15),Vector2(5.8,2.9))
			if map.id==0:
				update_plates(dt)
				update_bridge(dt)
			else:
				# Шайба остаётся над пультами нижнего этажа.
				drone.x = minf(drone.x,-Layout.EDGE-0.42)
				update_spans(dt)
			move_duck(commands[frame],dt)
			frame += 1
			if phase==Phase.REPLAY and frame>=commands.size():
				if duck.distance_to(map.goal)<0.55:
					phase = Phase.EVAC
					art.dots.hide()
					held = false
					if map.id>0: turned = false
					has_destination = false
					sound(784)
				else:
					fail("Не дошёл до берега. R — перезаписать.",false)
		Phase.EVAC:
			if map.id==Layout.PORT and return_open:
				var previous_time := map.rescue_time
				map.rescue_time = minf(1.0,map.rescue_time+dt)
				for i in map.relays:
					var end := Layout.RISE+i*Layout.RELAY_DELAY
					if previous_time<end and map.rescue_time>=end: sound(523+i*110)
			move_duck(direction,dt)
			# В пути оставляем зазор между героями. На финише лебёдка сматывает трос.
			if attached:
				tow_length = move_toward(tow_length,0.57 if duck.distance_to(map.home)<0.52 else 0.94,dt*1.35)
			if attached and passenger.distance_to(duck)>tow_length:
				var previous := passenger
				passenger = duck+(passenger-duck).normalized()*tow_length
				var delta_pos := passenger-previous
				rolling = delta_pos.length_squared()>0.000001
				if rolling:
					# Перед модели направлен по +Z. Вращение колёс зависит от пути.
					tow_yaw = atan2(delta_pos.x,delta_pos.y)
					tow_pitch = -atan2(map.height(passenger)-map.height(previous),delta_pos.length())
					wheel_angle += Vector3(delta_pos.x,map.height(passenger)-map.height(previous),delta_pos.y).length()/0.15
			if phase==Phase.EVAC and attached:
				if not supported(passenger):
					fail("Трос сорвался. Пробел — к берегу.")
				elif duck.distance_to(map.home)<0.52 and passenger.distance_to(map.home)<0.72:
					win()

func update_lift(dt: float) -> void:
	# На репетиции лифт реагирует на Кряка. При повторе питание даёт Шайба.
	if absf(duck.x)<=0.72 and (phase==Phase.RECORD or held):
		if map.lift<1:
			map.lift = minf(1,map.lift+dt/Layout.LIFT_TIME)
			if map.lift>=1: sound(831)

# На репетиции паром везёт стоящего Кряка. При повторе Шайба
# питает мотор с пульта II. Если уйти раньше, паром остановится.
func sail(dt: float) -> void:
	if map.lift>=1.0 or absf(duck.x)>0.72 or absf(duck.y-map.ferry_z())>0.60: return
	var old_z := map.ferry_z()
	var stop := 0.5 if phase==Phase.REPLAY and map.lift<0.5 else 1.0
	map.lift = minf(stop,map.lift+dt/Layout.CROSSING)
	if map.lift==0.5: sound(659)
	duck.y += map.ferry_z()-old_z
	if map.lift>=1.0: sound(831)

func update_spans(dt: float) -> void:
	var a := drone.distance_to(map.pad_a)<PLATE_RADIUS
	var b := drone.distance_to(map.pad_b)<PLATE_RADIUS
	if (a and not turned) or (b and not held): sound(698 if b else 587)
	turned = a
	held = b
	var first := a
	var last := a
	if map.split_path():
		# Вход и выход питаются от I, перемычка посередине — от II.
		# Механическая защёлка отпускает пролёт с небольшой задержкой.
		link_hold = 0.12 if b else maxf(0,link_hold-dt)
		map.link = move_toward(map.link,1 if link_hold>0 else 0,dt/BRIDGE_SECONDS)
	elif map.id==2:
		update_lift(dt)
		first = a and map.lift==0
		last = a and map.lift>=1
	elif map.id==Layout.PORT:
		if (map.lift<0.5 and b) or (map.lift>=0.5 and a): sail(dt)
		first = a and map.lift==0
		last = b and map.lift>=1
	map.spans.x = move_toward(map.spans.x,1 if first else 0,dt/BRIDGE_SECONDS)
	map.spans.y = move_toward(map.spans.y,1 if last else 0,dt/BRIDGE_SECONDS)

func update_plates(dt: float) -> void:
	if not turned:
		if drone.distance_to(map.pad_a)<PLATE_RADIUS:
			turn_charge += dt
		else:
			turn_charge = 0
		if turn_charge>=TURN_SECONDS:
			turned = true
			sound(587)
	var was_held := held
	held = turned and drone.distance_to(map.pad_b)<PLATE_RADIUS
	if held and not was_held:
		sound(698)

func update_bridge(dt: float) -> void:
	# Опора и видимый мост используют одно состояние физического тика.
	# Полный подъём занимает 0,12 с, поворот идёт параллельно перелёту.
	bridge_angle = move_toward(bridge_angle,0 if turned else PI/2,(PI/2)*dt/BRIDGE_SECONDS)
	bridge_height = move_toward(bridge_height,0 if turned and held else -0.75,0.75*dt/BRIDGE_SECONDS)

func rehearsing() -> bool:
	return phase in [Phase.READY,Phase.RECORD,Phase.ARMED]

func supported(pos: Vector2) -> bool:
	if map.id>0: return map.supported(pos,return_open)
	# Проверяем центр лап с запасом от края. Рисунок настила и правила
	# используют одинаковые размеры, включая обратный мост.
	if absf(pos.x)>=1.42 and absf(pos.x)<=5.7 and absf(pos.y)<=2.9:
		return true
	if absf(pos.x)<=1.5 and absf(pos.y)<0.39:
		return rehearsing() or (phase==Phase.REPLAY and absf(bridge_angle)<0.04 and bridge_height>=-0.04)
	return return_open and absf(pos.x)<=1.55 and absf(pos.y-2.3)<0.32

func move_duck(direction: Vector2,dt: float) -> void:
	var speed := 1.65 if attached else DUCK_SPEED
	var velocity := direction*speed
	if map.id==Layout.ICE and phase in [Phase.RECORD,Phase.REPLAY]:
		# Инерция вычисляется из команд в том же порядке и на повторе.
		if absf(duck.x)<Layout.EDGE:
			glide = glide.move_toward(velocity,ICE_ACCEL*dt)
			velocity = glide
		else:
			glide = velocity
	var next := duck+velocity*dt
	# Вход на сложенный обратный пандус закрыт физическим ограничителем.
	if map.id>0 and (not return_open or (map.id==Layout.PORT and map.panel(0)<0.99)) and map.on_return(next):
		if absf(duck.x)>=Layout.EDGE: next.x = signf(duck.x)*maxf(Layout.EDGE,absf(next.x))
	elif map.id==0 and not return_open and absf(next.y-2.3)<0.55:
		if duck.x<-1.42: next.x = minf(next.x,-1.42)
		elif duck.x>1.42: next.x = maxf(next.x,1.42)
	if not direction.is_zero_approx():
		facing = -direction.angle()
	var previous := duck
	duck = move_actor(duck_body,duck,next-duck,map.height(duck)+0.53)
	var distance := duck.distance_to(previous)
	walking = distance>0.0001
	gait += distance*TAU/0.75
	if not supported(duck):
		var why := "Ой, вода! Пробел — повторить."
		if phase==Phase.REPLAY:
			why = "Шайба, сначала разверни мост!" if not turned else "Держи фиксатор, пока я на мосту!"
		if map.id>0:
			why = "Пролёт опустился. Смени пульт на средней площадке."
			if map.id==2 and duck.x>map.half and map.lift<0.99:
				why = "Не успел наверх. Держи II до сигнала."
			if phase==Phase.EVAC: why = "Мимо спуска! Пробел — к берегу."
			elif phase==Phase.REPLAY: why += " Пробел — повтор."
		if phase==Phase.RECORD:
			commands.clear()
			why = "Запишем путь по настилу. Пробел — ещё раз."
			if map.id==2 and duck.x>map.half and map.lift<0.99:
				why = "На круге отпусти движение до зелёного сигнала. Пробел — ещё раз."
		if map.id==Layout.ICE and phase==Phase.RECORD:
			why = "На льду отпусти движение чуть раньше. Пробел — ещё раз."
		if map.id==Layout.PORT and phase==Phase.RECORD:
			why = "Остановись на пароме до прибытия. Пробел — ещё раз."
		if phase==Phase.REPLAY and map.id>0:
			if map.split_path():
				why = "На перемычке нужен II. Пробел — повтор." if absf(duck.x)<=map.half else "Оба боковых моста держит I. Пробел — повтор."
			elif map.id==2 and map.lift>=1:
				why = "Наверху вернись на I. Пробел — повтор."
			elif map.id==Layout.PORT and duck.x>0:
				if map.lift<0.5: why = "До середины держи II. Пробел — повтор."
				elif map.lift<1: why = "С середины держи I. R — записать паузу подольше."
				else: why = "На выходе нужен II. Пробел — повтор."
		fail(why)

func fail(message: String,in_water := true) -> void:
	failure_evac = phase==Phase.EVAC
	problem = message
	phase = Phase.LOST
	has_destination = false
	fall_y = -0.65 if in_water else 0
	sound(196)

func toggle_tow() -> void:
	if attached:
		attached = false
	elif duck.distance_to(passenger)<0.85:
		tow_length = minf(0.94,duck.distance_to(passenger))
		attached = true
		return_open = true
		sound(880)

func _process(dt: float) -> void:
	if story!=null:
		story.advance_time(dt)
		return
	if intro: return
	if not paused:
		elapsed += dt
		art.update_view(self,dt)
	update_ui(dt)

func make_label(parent: Node,text: String,pos: Vector2,size: int,color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.position = pos
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

func button(parent: Node,text: String,pos: Vector2,action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.custom_minimum_size = Vector2(44,40)
	b.focus_mode = Control.FOCUS_NONE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#142e43")
	style.set_corner_radius_all(8)
	style.content_margin_left = 14
	style.content_margin_right = 14
	for state in ["normal","hover","pressed"]:
		b.add_theme_stylebox_override(state,style)
	b.add_theme_color_override("font_color",Color("#e3edf3"))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func build_ui() -> void:
	var ui := hud
	add_child(ui)
	make_label(ui,"QUACK",Vector2(28,16),26,Color("#e1ebf3"))
	subtitle = make_label(ui,"Тихая насосная",Vector2(30,49),14,Color("#abc0d3"))
	status = make_label(ui,"",Vector2(30,78),15,Color("#efb92f"))
	progress.position = Vector2(30,104)
	progress.size = Vector2(130,5)
	progress.show_percentage = false
	for kind in ["background","fill"]:
		var bar_style := StyleBoxFlat.new()
		bar_style.bg_color = Color("#41d9d4") if kind=="fill" else Color("#263e52")
		bar_style.set_corner_radius_all(3)
		progress.add_theme_stylebox_override(kind,bar_style)
	ui.add_child(progress)
	button(ui,"Ⅱ",Vector2(925,18),toggle_pause)
	button(ui,"☰",Vector2(980,18),show_intro)
	bubble = make_label(ui,"",Vector2(30,505),17,Color("#e3edf3"))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#102b3e")
	style.set_corner_radius_all(9)
	style.content_margin_left = 13
	style.content_margin_right = 13
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	bubble.add_theme_stylebox_override("normal",style)
	ui.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color("#102638e8")
	overlay_title = make_label(overlay,"QUACK",Vector2(80,115),62,Art.AMBER)
	overlay_copy = make_label(overlay,"",Vector2(84,211),22,Color("#dce8f2"))
	start_button = button(overlay,"Начать",Vector2(84,382),close_overlay)
	button(overlay,"Заново",Vector2(245,382),restart)
	button(overlay,"Главное меню",Vector2(374,382),show_intro)

func show_intro() -> void:
	intro = true
	paused = false
	overlay.hide()
	hud.hide()
	title.present()

func play_title() -> void:
	title.dismiss()
	if not seen:
		play_after_intro = true
		begin_story(Story.OPENING)
	else:
		has_run = true
		close_overlay()

func start_chapter(index: int) -> void:
	if index<0 or index>unlocked: return
	load_level(index)
	play_title()

func replay_campaign() -> void:
	# Повтор истории оставляет все открытые главы доступными.
	title.dismiss()
	load_level(0)
	play_after_intro = true
	begin_story(Story.OPENING)

func watch_prologue() -> void:
	title.dismiss()
	play_after_intro = false
	begin_story(Story.OPENING)

func close_overlay() -> void:
	if story==null: hud.show()
	intro = false
	paused = false
	overlay.hide()

func restart() -> void:
	reset_level()
	close_overlay()

func toggle_pause() -> void:
	if intro:
		return
	paused = not paused
	overlay.visible = paused
	overlay_title.text = "Пауза"
	overlay_copy.text = "ЛКМ — к точке · D — вдоль моста · E — буксир · R — заново\n\nШайба разворачивает мост дальним пультом,\nзатем держит фиксатор у края левой платформы."
	if map.id>0:
		overlay_copy.text = "ЛКМ — к точке · WASD — шаг · E — трос · R — заново\n\n"+("Перейди на среднюю террасу и сверни к верхнему пролёту.\nI — вход, II — перемычка посередине, I — выход." if map.id==1 else "Запиши остановку на лифте на 1,4 секунды.\nI — вход, II — лифт, I — верхний мост.")
	if map.id==Layout.ICE:
		overlay_copy.text = "На льду Кряк скользит после отпускания клавиши.\nНачни поворот до середины и выровняйся у второго моста.\n\nI — вход, II — между льдинами, I — выход."
	elif map.id==Layout.PORT:
		overlay_copy.text = "Запиши остановку на пароме. Стой 1,8 секунды.\nНа середине пути переключи мотор с II на I.\n\nI — вход     II → I — мотор     II — выход"
	start_button.text = "Продолжить"

func update_ui(dt: float) -> void:
	var note := ""
	match phase:
		Phase.READY: note = "КРЯК   Пробел — запись. D — прямо по мосту. ЛКМ — к точке."
		Phase.RECORD: note = "КРЯК   У края немного постою. Пауза тоже запишется."
		Phase.ARMED: note = "ШАЙБА   Пробел — вместе! Пульт со стрелкой, затем фиксатор у края."
		Phase.REPLAY:
			if held: note = "ШАЙБА   Держу! Кряк идёт по твоей записи."
			elif turned: note = "ШАЙБА   Мост развёрнут. Теперь фиксатор у края платформы!"
			else: note = "ШАЙБА   Я к пульту со стрелкой. Кряк повторяет путь!"
		Phase.EVAC:
			note = "КРЯК   Обратный мост открыт. Вернёмся на светящийся круг." if attached else "КРЯК   Подойди к Маячку. E — зацепить трос."
		Phase.LOST: note = problem
		Phase.WON: note = ""
	if map.id>0:
		match phase:
			Phase.READY,Phase.RECORD:
				note = "КРЯК   D до террасы, S к следующему мосту, затем D." if map.id==1 else "КРЯК   На лифте постою 1,4 секунды."
				if phase==Phase.READY:
					note = "КРЯК   Пробел — запись. "+note.trim_prefix("КРЯК   ")
				elif map.id==2 and absf(duck.x)<=0.72:
					note = "КРЯК   Наверху! Ещё полсекунды и иду к бую." if map.lift>=1 else "КРЯК   Остановлюсь на круге до зелёного сигнала."
			Phase.ARMED:
				note = "ШАЙБА   Пробел — повтор. I → II → I. На середине меняю пульт."
			Phase.REPLAY:
				if map.split_path():
					var passed := duck.y>0.06 if map.id==1 else duck.y< -0.06
					if duck.x< -map.half: note = "ШАЙБА   I — вход на террасу."
					elif passed: note = "ШАЙБА   Назад на I! Держу до берега."
					else: note = "ШАЙБА   Теперь II — перемычка!"
				elif map.id==2:
					if duck.x< -map.half: note = "ШАЙБА   I — вход на лифт."
					elif map.lift<1: note = "ШАЙБА   Держу II до верха."
					else: note = "ШАЙБА   Назад на I! Открою выход."
			Phase.EVAC:
				if attached: note = "КРЯК   По переднему спуску — к кругу спасения."
	if map.id==Layout.ICE:
		match phase:
			Phase.READY: note = "КРЯК   Пробел — запись. На льду я скольжу по инерции."
			Phase.RECORD: note = "КРЯК   D → W → D. Начну каждый поворот чуть раньше."
			Phase.ARMED: note = "ШАЙБА   Пробел — повтор. I → II → I. Средний пролёт держит II."
	elif map.id==Layout.PORT:
		match phase:
			Phase.READY: note = "КРЯК   Пробел — запись. Постою на пароме 1,8 секунды."
			Phase.RECORD:
				if map.lift>=1: note = "КРЯК   Причал! Ещё чуть-чуть подожду Шайбу."
				elif absf(duck.x)<0.73: note = "КРЯК   Жду швартовки."
				else: note = "КРЯК   Иду к кругу на пароме и отпускаю движение."
			Phase.ARMED: note = "ШАЙБА   Пробел — повтор. I → II → I → II. Смена на полпути."
			Phase.REPLAY:
				if duck.x < -0.72: note = "ШАЙБА   Держу I до посадки."
				elif map.lift<0.5: note = "ШАЙБА   На II до середины!"
				elif map.lift<1: note = "ШАЙБА   На I до причала!"
				else: note = "ШАЙБА   На II! Держу выход до берега."
			Phase.EVAC:
				if not attached: note = "КРЯК   E — зацепить Маячка и включить четыре буя."
				elif map.rescue_time<1: note = "ШАЙБА   Буи поднимают мост!"
				else: note = "КРЯК   Все четыре секции на месте. Домой!"
	if map.id!=Layout.PORT:
		if phase==Phase.READY: note = note.replace("Пробел — запись.","Пробел — запись пути к бую.")
		if phase==Phase.EVAC: note = "КРЯК   Везу буй на круг. Он поднимет часть моста в порту." if attached else "ШАЙБА   E — прицепи буй для моста в порту."
	if note!=last_note:
		last_note = note
		note_age = 0
	else:
		note_age += dt
	bubble.text = note
	bubble.visible = not intro and not paused and (note_age<6 or phase in [Phase.LOST,Phase.WON,Phase.READY,Phase.ARMED])
	status.text = {Phase.READY:"Репетиция",Phase.RECORD:"Запись · %.1f с" % (frame/60.0),
			Phase.ARMED:"Маршрут готов",Phase.REPLAY:"Ты управляешь Шайбой",Phase.EVAC:"Ты управляешь Кряком",
			Phase.LOST:"Ещё одна попытка",Phase.WON:"Сигнал принят"}[phase]
	progress.visible = phase in [Phase.RECORD,Phase.REPLAY]
	progress.value = 100.0*frame/maxi(1,300 if phase==Phase.RECORD else commands.size())

func sound(hz: float) -> void:
	# Простые собственные сигналы для кнопки, фиксатора, падения и спасения.
	var data := PackedByteArray()
	var count := 3300
	data.resize(count*2)
	for i in count:
		var sample := sin(TAU*hz*i/22050.0)*pow(1.0-float(i)/count,2)*0.22
		data.encode_s16(i*2,roundi(sample*32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.data = data
	chime.stream = wav
	chime.play()
