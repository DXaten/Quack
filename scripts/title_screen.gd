extends CanvasLayer
## Собственный мир меню не изменяет положение героев и запись текущего уровня.
const Harbor = preload("res://scripts/title_harbor.gd")
const Layout = preload("res://scripts/diorama_layout.gd")
const GOLD := Color("#ffcd68")
const IVORY := Color("#fff4d8")
const PALE := Color("#c4d6d7")
const PREFS := "user://quack_display.cfg"
var game: Node
var view := SubViewport.new()
var harbor: Node3D
var entries: Array[Button] = []
var selected := 0
var page := "main"
var list := Control.new()
var cursor := Control.new()
var subtitle: Label
var heading: Label
var saved := ConfigFile.new()
var volume := 80
var animated := true
var fullscreen := false
var shade := ColorRect.new()

func build(owner_game: Node) -> void:
	game = owner_game
	layer = 12
	var screen := Control.new()
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.size = Vector2i(1056,594)
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	add_child(view)
	harbor = Harbor.new()
	view.add_child(harbor)
	var canvas := TextureRect.new()
	canvas.texture = view.get_texture()
	canvas.size = Vector2(1056,594)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(canvas)
	screen.add_child(shade)
	shade.size = canvas.size
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type canvas_item;
void fragment(){
	float left=1.-smoothstep(.07,.59,UV.x);
	float edge=smoothstep(.35,.76,length(UV-vec2(.55,.48)));
	float bottom=smoothstep(.75,1.08,UV.y);
	COLOR=vec4(.011,.049,.077,clamp(.91*left+.36*edge+.37*bottom,0.,.982));
}
"""
	shade.material = mat
	var logo := Control.new()
	logo.position = Vector2(77,83)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(logo)
	logo.draw.connect(draw_logo.bind(logo))
	subtitle = game.make_label(screen,"ПО ТЕЧЕНИЮ",Vector2(79,170),16,GOLD)
	subtitle.size = Vector2(324,28)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var spaced := FontVariation.new()
	spaced.base_font = ThemeDB.fallback_font
	spaced.spacing_glyph = 6
	spaced.variation_embolden = 0.6
	subtitle.add_theme_font_override("font",spaced)
	heading = game.make_label(screen,"",Vector2(83,211),14,Color("#92b5b9"))
	screen.add_child(list)
	screen.add_child(cursor)
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor.draw.connect(mark)
	if saved.load(PREFS)==OK:
		volume = clampi(saved.get_value("sound","volume",80),0,100)
		animated = saved.get_value("menu","animated",true)
		fullscreen = saved.get_value("window","full",false)
	apply_options(false)
	dismiss()

func draw_logo(node: Control) -> void:
	# Собственный рубленый логотип с хвостом буквы Q и волнами по бокам.
	var shapes := [
		[Vector2(11,0),Vector2(44,0),Vector2(55,11),Vector2(55,54),Vector2(44,65),Vector2(11,65),Vector2(0,54),Vector2(0,11)],
		[Vector2(65,0),Vector2(82,0),Vector2(82,48),Vector2(103,48),Vector2(103,0),Vector2(120,0),Vector2(120,54),Vector2(109,65),Vector2(76,65),Vector2(65,54)],
		[Vector2(145,0),Vector2(171,0),Vector2(192,65),Vector2(173,65),Vector2(170,54),Vector2(146,54),Vector2(143,65),Vector2(125,65)],
		[Vector2(207,0),Vector2(240,0),Vector2(251,11),Vector2(251,24),Vector2(233,24),Vector2(233,16),Vector2(213,16),Vector2(213,49),Vector2(233,49),Vector2(233,41),Vector2(251,41),Vector2(251,54),Vector2(240,65),Vector2(207,65),Vector2(196,54),Vector2(196,11)],
		[Vector2(261,0),Vector2(279,0),Vector2(279,26),Vector2(300,0),Vector2(323,0),Vector2(296,31),Vector2(324,65),Vector2(301,65),Vector2(284,43),Vector2(279,49),Vector2(279,65),Vector2(261,65)]
	]
	for layer_id in [0,1]:
		node.draw_set_transform(Vector2(0,4 if layer_id==0 else 0))
		for shape in shapes:
			node.draw_colored_polygon(PackedVector2Array(shape),Color("#327073") if layer_id==0 else IVORY)
	var deep := Color("#0a202b")
	node.draw_rect(Rect2(17,16,21,33),deep)
	node.draw_colored_polygon(PackedVector2Array([Vector2(158,14),Vector2(166,40),Vector2(150,40)]),deep)
	node.draw_colored_polygon(PackedVector2Array([Vector2(28,41),Vector2(44,41),Vector2(61,74),Vector2(44,74)]),GOLD)
	for x in [0,259]:
		for y in [95,101]:
			var pts := PackedVector2Array()
			for i in 65:
				pts.append(Vector2(x+i,y+1.6*sin(i*TAU/22.0)))
			node.draw_polyline(pts,Color("#72c3ba"),1.8,true)

func mark() -> void:
	cursor.draw_colored_polygon(PackedVector2Array([Vector2(-19,-7),Vector2(-8,0),Vector2(-19,7)]),GOLD)

func apply_options(write := true) -> void:
	AudioServer.set_bus_mute(0,volume==0)
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(0.01,volume/80.0)))
	if DisplayServer.get_name()!="headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if fullscreen or DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(mode)
	if write:
		saved.set_value("sound","volume",volume)
		saved.set_value("menu","animated",animated)
		saved.set_value("window","full",fullscreen)
		saved.save(PREFS)
	refresh_motion()

func refresh_motion() -> void:
	harbor.set_process(visible and animated)
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED if not visible else (SubViewport.UPDATE_ALWAYS if animated else SubViewport.UPDATE_ONCE)

func dismiss() -> void:
	hide()
	refresh_motion()

func present() -> void:
	show()
	refresh_motion()
	open("main")

func row(title: String,action: Callable,locked := false) -> void:
	var b := Button.new()
	var index := entries.size()
	b.position = Vector2(68,245+index*47)
	b.size = Vector2(357,43)
	b.flat = true
	b.text = title
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = locked
	var blank := StyleBoxEmpty.new()
	for state in ["normal","hover","pressed","disabled","focus"]:
		b.add_theme_stylebox_override(state,blank)
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.52
	font.spacing_glyph = 1
	b.add_theme_font_override("font",font)
	b.add_theme_font_size_override("font_size",22 if page=="main" else 19)
	b.add_theme_color_override("font_disabled_color",Color("#93a8ae"))
	b.pressed.connect(action)
	b.mouse_entered.connect(func():
		if not b.disabled and visible: select(index))
	list.add_child(b)
	entries.append(b)

func open(which: String) -> void:
	page = which
	for b in entries:
		list.remove_child(b)
		b.queue_free()
	entries.clear()
	heading.text = ""
	var focus := 0
	match page:
		"main":
			row("Продолжить" if game.has_run or game.completed>=0 else "Играть",game.play_title)
			if game.completed>=0: row("С начала",game.replay_campaign)
			row("Выбор главы",open.bind("chapters"))
			if game.seen: row("Смотреть пролог",game.watch_prologue)
			row("Настройки",open.bind("settings"))
			row("Выйти из игры",func(): get_tree().quit())
		"chapters":
			heading.text = "ВЫБОР ГЛАВЫ"
			for i in Layout.NAMES.size():
				var suffix := "    ✓" if i<=game.completed else ("   ·   закрыто" if i>game.unlocked else "")
				row("%02d     %s%s" % [i+1,Layout.NAMES[i],suffix],game.start_chapter.bind(i),i>game.unlocked)
			row("Назад",open.bind("main"))
			focus = game.map.id
		"settings":
			heading.text = "НАСТРОЙКИ"
			row("",volume_click)
			row("",adjust.bind(1,1))
			row("",adjust.bind(2,1))
			row("Назад",open.bind("main"))
			option_labels()
	select(focus)

func option_labels() -> void:
	entries[0].text = "Громкость     ‹  %d%%  ›" % volume
	entries[1].text = "Во весь экран     "+("Вкл" if fullscreen else "Выкл")
	entries[2].text = "Анимация меню     "+("Вкл" if animated else "Выкл")

func volume_click() -> void:
	var local_x := entries[0].get_local_mouse_position().x
	adjust(0,-1 if local_x>142 and local_x<184 else 1)

func adjust(index: int,step: int) -> void:
	match index:
		0:
			volume = wrapi(volume+step*10,0,110)
		1: fullscreen = not fullscreen
		2: animated = not animated
		_: return
	apply_options()
	option_labels()
	game.sound(622)

func select(index: int) -> void:
	selected = index
	for i in entries.size():
		var b := entries[i]
		var active := selected==i
		for state in ["font_color","font_hover_color","font_pressed_color"]:
			b.add_theme_color_override(state,GOLD if active else PALE)
		b.get_theme_stylebox("normal").content_margin_left = 27.0 if active else 12.0
	cursor.position = Vector2(94,entries[selected].position.y+22)

func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed): return
	var key: Key = event.physical_keycode
	match key:
		KEY_UP,KEY_W,KEY_DOWN,KEY_S:
			var step := -1 if key in [KEY_UP,KEY_W] else 1
			var index := wrapi(selected+step,0,entries.size())
			while entries[index].disabled: index = wrapi(index+step,0,entries.size())
			select(index)
		KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D:
			if page=="settings": adjust(selected,-1 if key in [KEY_LEFT,KEY_A] else 1)
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
			if not event.echo:
				if page=="settings" and selected==0: adjust(0,1)
				else: entries[selected].pressed.emit()
		KEY_ESCAPE,KEY_BACKSPACE:
			if page!="main": open("main")
			elif game.has_run: game.play_title()
		_: return
	get_viewport().set_input_as_handled()
