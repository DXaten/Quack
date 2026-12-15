extends RefCounted
## Единое описание высот для моделей, маркеров, записи и проверки опоры.
const NAMES := ["Тихая насосная", "Висячие сады", "Часовая башня", "Ледяная бухта", "Лунный порт"]
const ICE := 3
const PORT := 4
const CROSSING := 0.96
const EDGE := 2.0
const RETURN := 2.45
const LIFT_TIME := 0.75
var id: int
var entry := 0.0
var exit_z := 0.0
var half := 0.0
var top := 0.0
var middle := 0.0
var pad_a := Vector2(-3.8,-1.35)
var pad_b := Vector2(-1.95,-0.85)
var spawn := Vector2(-4.8,-1.35)
var start := Vector2(-4,0)
var goal := Vector2(4,0)
var home := Vector2(-3.9,1.8)
var lift := 0.0
var spans := Vector2.ONE
var link := 1.0
var relays := 0
var rescue_time := 0.0
const RELAY_DELAY := 0.18
const RISE := 0.39

func panel(index: int) -> float:
	if index>=relays: return 0
	return smoothstep(0,RISE,rescue_time-index*RELAY_DELAY)

func split_path() -> bool:
	return id in [1,ICE]

func _init(index: int) -> void:
	id = index
	if id==1:
		entry = -0.95
		exit_z = 0.95
		half = 0.72
		top = 1.8
		middle = 0.9
		pad_a = Vector2(-4.05,0.42)
		pad_b = Vector2(-2.63,0.42)
		spawn = Vector2(-5.18,0.42)
	elif id==2:
		half = 1.05
		start.x = -3.65
		goal.x = 3.65
		top = 2.15
		pad_a = Vector2(-4.33,-1.22)
		pad_b = Vector2(-2.64,-1.22)
		spawn = Vector2(-5.28,-1.22)
	elif id==ICE:
		half = 0.86
		entry = 0.90
		exit_z = -0.90
		top = 0.84
		middle = top/2
		start.x = -3.48
		goal.x = 3.48
		pad_a = Vector2(-4.18,-0.87)
		pad_b = Vector2(-2.78,-0.87)
		spawn = Vector2(-5.32,-0.87)
	elif id==PORT:
		half = 0.94
		entry = -1.04
		exit_z = 0.90
		top = 1.52
		start.x = -3.45
		goal.x = 3.45
		pad_a = Vector2(-4.14,0.64)
		pad_b = Vector2(-2.71,0.64)
		spawn = Vector2(-5.25,0.64)
	start.y = entry
	goal.y = exit_z
	if id>0:
		home.y = RETURN

func reset(replay: bool) -> void:
	spans = Vector2.ZERO if replay else Vector2.ONE
	link = 0 if replay else 1
	rescue_time = 0
	lift = 0

func center_height() -> float:
	return lift*top if id in [2,PORT] else middle

func ferry_z() -> float:
	return lerpf(entry,exit_z,lift)

func ramp_height(x: float,second: bool) -> float:
	if id in [2,PORT]:
		return top if second else 0.0
	var t := clampf((absf(x)-half)/(EDGE-half),0,1)
	return lerpf(middle,top if second else 0.0,t)

func on_return(p: Vector2) -> bool:
	return absf(p.y-RETURN)<0.42

func height(p: Vector2) -> float:
	if id==0: return 0
	if absf(p.x)>=EDGE: return top if p.x>0 else 0.0
	if on_return(p): return top*(p.x+EDGE)/(2*EDGE)
	if absf(p.x)<=half: return center_height()
	return ramp_height(p.x,p.x>0)

func supported(p: Vector2,back: bool) -> bool:
	if absf(p.x)>=EDGE:
		return absf(p.x)<=5.75 and absf(p.y)<=2.95
	if on_return(p):
		if id!=PORT: return back
		var segment := clampi(floori(EDGE-p.x),0,3)
		return back and panel(segment)>=0.99
	if back: return false
	if absf(p.x)<=half:
		if split_path() and absf(p.y)<0.28: return link>=0.99
		if id==PORT: return absf(p.y-ferry_z())<=0.72
		return absf(p.y)<(1.55 if id in [1,ICE] else 0.94)
	if p.x<0:
		return absf(p.y-entry)<0.47 and spans.x>=0.99 and lift<0.01
	return absf(p.y-exit_z)<0.47 and spans.y>=0.99 and (id not in [2,PORT] or lift>=0.99)

# Луч пересекает плоскость каждого этажа и наклонные настилы.
# Ближайшая видимая поверхность определяет точку назначения.
func pick(origin: Vector3,ray: Vector3,back: bool) -> Vector2:
	var ground := origin-ray*(origin.y/ray.y)
	var fallback := Vector2(ground.x,ground.z)
	if id==0: return fallback
	var surfaces := [Vector2.ZERO,Vector2(0,top),Vector2(0,center_height())]
	if back:
		surfaces.append(Vector2(top/(2*EDGE),top/2))
	elif id in [1,ICE]:
		var slope := middle/(EDGE-half)
		surfaces.append(Vector2(slope,EDGE*slope))
		surfaces.append(Vector2(slope,top-EDGE*slope))
	var best := INF
	var point := fallback
	for line: Vector2 in surfaces:
		var t := (line.x*origin.x+line.y-origin.y)/(ray.y-line.x*ray.x)
		var hit := origin+t*ray
		var p := Vector2(hit.x,hit.z)
		if t<best and absf(height(p)-hit.y)<0.01 and supported(p,back):
			point = p
			best = t
	return point
