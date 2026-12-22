extends "site.gd"

const ROOF := 8.0
const Dialogue := preload("dialogue.gd")
const LIFT := Vector3(-1,ROOF,-3)
const ASCENT := Vector3(-11,0,1)
const DEFAULT_SET := {"clip": preload("res://assets/audio/luna_set.wav"), "bpm": 120}
const ENCORE := preload("res://scenes/interiors/jukebox.gd").XAN
var _climber: CharacterBody3D
var _hint := Label3D.new()
var _beat: OmniLight3D
var _music: AudioStreamPlayer3D
var _bpm: float
var _room_db := 0.0
var _duck_db := 0.0
var _performers: Array[Resident] = []
var _roof_voices: Array[AudioStreamPlayer3D] = []


class Host extends Resident:
	signal admit(player: Node3D)

	func prompt(active: bool) -> void:
		# The lift moves the listener out of range on the same frame as the farewell.
		if not active and state == State.TALK and voice.stream == Dialogue.CLEO[_lines[1]]:
			_focus = false
			return
		super.prompt(active)

	func interact(player: Node3D) -> String:
		var familiar: bool = memory.get(player.get_instance_id(),"") == "met"
		var answer := super.interact(player)
		if familiar and not answer.is_empty() and state == State.TALK:
			if voice.stream:
				_until = maxf(1.6, voice.stream.get_length())
			admit.emit(player)
		return answer


func _ready() -> void:
	position.y += 0.43
	process_physics_priority = -1
	venue("bar",7,"Luna")
	venue("shop",-21)
	$Bar.room_loaded.connect(_listening_room)
	$Shop.room_loaded.connect(_staff_shop)
	sidewalk(-30,18)
	building(-6,0,46,29,4,ROOF,Color(0.76,0.34,0.19,0.5))
	trim.solid(STONE,Vector3(-6,1,-19),Vector3(46,6,20),"cf7360")
	preload("storefronts.gd").new().build(self)
	for pair in [[-27.5,3],[-7,18]]:
		trim.solid(STONE,Vector3(pair[0],1,-4.5),Vector3(pair[1],6,9),"c26949")
	for x in [-29,-16,-5,2,12,16.9]:
		trim.part(STEEL,Vector3(x,1.98,0.05),Vector3(0.16,4.2,0.19),INK)
	trim.part(STEEL,Vector3(-6,3.91,0.16),Vector3(46,0.22,0.68),INK)
	trim.part(LIGHT,Vector3(-6,3.8,0.44),Vector3(46,0.036,0.06),"ffae67")
	poster("mural",Vector3(17.02,3.96,-14.5),23.6,7.85,0.23,Vector3(0,PI/2,0))
	poster("mural",Vector3(-12.72,2.1,0.02),6.4,2.86,0.21)
	trim.part(STEEL,Vector3(-12.72,0.66,0.06),Vector3(6.4,0.07,0.12),INK)
	for i in 32:
		for j in 3:
			var color := "267068" if (i+j)%2 else "ffc960"
			trim.part(STONE,Vector3(-15.82+i*0.2,0.119+0.2*j,0.027),Vector3(0.194,0.194,0.04),color)
	var press := preload("print_shop.gd").new()
	press.name = "PrintShop"
	press.position.x = -7.45
	add_child(press)
	poster("party",Vector3(7,5.86,0.06),9.6,3.2,1.35)
	for y in [4.42,7.75]:
		trim.part(STEEL,Vector3(12.6,y,1.05),Vector3(0.12,0.13,2.1),INK)
	trim.part(STEEL,Vector3(12.6,6,1.7),Vector3(0.25,6.1,1.6),INK)
	for side in [-1,1]:
		poster("luna",Vector3(12.6+side*0.14,6,1.7),1.5,6,3.2,Vector3(0,side*PI/2,0))
	_access()
	_rooftop()
	lamp(Vector3(8,4,2),"ff367b",11,6)
	lamp(Vector3(-19,3,1.6),"39ebff",9,5)
	lamp(Vector3(-6,4,2),"ffb45c",10,6)
	lamp(Vector3(19,5,-9),"ffaf78",14,7)
	prop("coastal_pocket_planter",Vector3(11.97,-0.1,1.06),1.1)
	prop("neighborhood_newsrack",Vector3(-26,-0.18,1.2),0.8)
	prop("curbside_bike_dock",ground(-25,4.6),1.12)
	prop("smart_fire_hydrant",ground(15,4.7),0.56)
	prop("coastal_wayfinder_lamp",ground(19,-16),1.76)
	prop("bay_transit_bench",ground(19,-11),1.15,PI/2)
	trim.part(STEEL,ground(18,3)+Vector3.UP*1.8,Vector3(0.1,3.8,0.1),INK,"round")
	poster("mission",ground(18,3)+Vector3(0,3.2,0.1),2,0.65,0.25)
	person(["Alba","courier","restless",4,Dialogue.ALBA],Vector3(4,0,2),Vector3(8,0,0))
	person(["Dev","unhoused","steady",2,Dialogue.DEV],ground(19,-7))
	person(["Rue","unhoused","restless",1,Dialogue.RUE],ground(19,-22),Vector3(0,0,4))
	trim.finish()


func _listening_room(room: Node3D) -> void:
	poster("mural",Vector3(4.73,2.12,-2.13),3.24,1.08,0.41,Vector3(0,-PI/2,0),room)
	poster("party",Vector3(-4.73,2.12,-2.13),3.24,1.08,0.41,Vector3(0,PI/2,0),room)
	room.get_node("Jukebox").encore_changed.connect(_encore)


func _encore(active: bool) -> void:
	var record := ENCORE if active else DEFAULT_SET
	if _music.stream == record.clip:
		return
	city.set_meta(&"luna_encore",active)
	_music.stream = record.clip
	_bpm = record.bpm
	if DisplayServer.get_name() != "headless":
		_music.play()


func _staff_shop(room: Node3D) -> void:
	person(["Inez","clerk","steady",0,Dialogue.INEZ],
		room.get_node("Staff").position,Vector3.RIGHT,room)


func _access() -> void:
	for y in [0,ROOF]:
		var pos := Vector3(-1,y+1.43,0.08 if y == 0 else -1.4)
		trim.solid(STEEL,pos,Vector3(2.4,2.85,0.16),INK)
		var face := 1.0 if y == 0 else -1.0
		for side in [-1,1]:
			trim.part(LIGHT,pos+Vector3(side*1.12,0,0.09*face),Vector3(0.05,2.7,0.03),"6cffe8")
			trim.part("wood_floor",pos+Vector3(side*0.53,0,0.09*face),Vector3(1.02,2.64,0.045),"bc926e")
		if y == 0:
			poster("lift",pos+Vector3(0,1.85,0.12),2.76,0.92,1.3)
		else:
			trim.solid(STEEL,pos+Vector3(0,0,0.64),Vector3(2.4,2.85,1.12),INK)
			poster("street",pos+Vector3(0,0.7,-0.12),2,0.67,1.5,Vector3(0,PI,0))
			poster("street",pos+Vector3(1.21,0.7,0.61),1.19,0.4,1.5,Vector3(0,PI/2,0))
			lamp(pos+Vector3(0,1,-1),"44ffe3",4,2)
	poster("climb",Vector3(-11,4.56,0.06),3,1,1.6)
	for x in [-12.2,-9.8]:
		for y in 16:
			trim.part(LIGHT,Vector3(x,y*0.49+0.33,0.09),Vector3(0.05,0.19,0.05),"ffc648")
	var host := person(["Cleo","host","steady",6,Dialogue.CLEO],
		Vector3(0.67,0,1.23),Vector3.ZERO,self,PI,Host.new()) as Host
	host.admit.connect(_ride.bind(LIFT))
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.pixel_size = 0.003
	_hint.hide()
	add_child(_hint)


func _rooftop() -> void:
	_rail(Vector3(-28.85,ROOF,-0.15),Vector3.RIGHT,16.65)
	_rail(Vector3(-9.8,ROOF,-0.15),Vector3.RIGHT,26.65)
	_rail(Vector3(-28.85,ROOF,-28.85),Vector3.RIGHT,45.7)
	for x in [-28.85,16.85]:
		_rail(Vector3(x,ROOF,-28.85),Vector3.BACK,28.7)
	_lounge()
	var pad := Vector3(-19,ROOF,-18)
	poster("pad",pad+Vector3.UP*0.025,7,2.33,0.9,Vector3(-PI/2,0,0))
	for side in [-1,1]:
		trim.part(LIGHT,pad+Vector3(6*side,0.02,0),Vector3(0.1,0.04,12),"50e9ff")
		trim.part(LIGHT,pad+Vector3(0,0.02,6*side),Vector3(12,0.04,0.1),"50e9ff")
	var landing := Marker3D.new()
	landing.name = "HoverLanding"
	landing.position = pad
	landing.add_to_group("hover_landing")
	add_child(landing)
	for z in [-3,-10]:
		for x in [1,14]:
			trim.solid(STEEL,Vector3(x,9.85,z),Vector3(0.12,3.7,0.12),INK)
		for i in 28:
			var t := i/27.0
			var p := Vector3(1+t*13,11.7-sin(PI*t)*0.88,z)
			trim.part(STEEL,p,Vector3(0.52,0.026,0.026),INK,"box",Vector3(0,0,-0.21*cos(PI*t)))
			trim.part(LIGHT,p-Vector3.UP*0.09,Vector3.ONE*0.18,"ffb070" if i%3 else "ff4281","oval")
	for i in 25:
		trim.part("wood_floor",Vector3(7,8.013,-1.3-i*0.36),Vector3(10,0.026,0.354),"b3887e")
	trim.solid("wood_table_001",Vector3(7,8.52,-8),Vector3(5.6,1.04,1.16))
	trim.part(STEEL,Vector3(7,9.07,-8),Vector3(1.28,0.07,0.72),INK)
	for i in 12:
		trim.part(LIGHT,Vector3(6.44+i*0.1,9.12,-8.18),Vector3(0.057,0.024,0.07),"ff4281" if i%4 else "6cffe8")
		trim.part(STEEL,Vector3(6.44+i*0.1,9.14,-7.91+0.12*cos(i)),Vector3(0.048,0.1,0.086),"ffdfab")
	trim.solid(STEEL,Vector3(7,9.74,-10),Vector3(6.04,3.48,0.14),INK)
	poster("mural",Vector3(7,9.75,-9.91),5.9,3.32,0.75)
	poster("party",Vector3(7,10.5,-9.88),3.9,1.3,1.5)
	trim.part(LIGHT,Vector3(7,8.93,-7.39),Vector3(5.6,0.08,0.05),"ef377c")
	for x in [5.6,8.4]:
		trim.part(STEEL,Vector3(x,9.12,-8),Vector3(0.68,0.12,0.68),INK,"round")
	for x in [3,11]:
		trim.solid(STEEL,Vector3(x,9,-8),Vector3(1.15,2,0.9),INK)
		trim.part(LIGHT,Vector3(x,9.91,-7.54),Vector3(0.93,0.024,0.024),"6cffe8")
		for y in [8.57,9.45]:
			trim.part(STEEL,Vector3(x,y,-7.51),Vector3(0.82,0.1,0.82),"c2a5aa","round",Vector3(PI/2,0,0))
			trim.part(STEEL,Vector3(x,y,-7.45),Vector3(0.73,0.04,0.73),INK,"round",Vector3(PI/2,0,0))
	prop("rooftop_heat_pump",Vector3(-5,ROOF,-22),1.4)
	for x in [-8,-5,-2,1,13]:
		prop("coastal_pocket_planter",Vector3(x,ROOF,-12),1.7)
	for x in [-7,-4]:
		prop("bay_transit_bench",Vector3(x,ROOF,-10.5),1.3)
	lamp(Vector3(-5,10,-10),"ffa872",8,4)
	# The roof streams in before anyone approaches the jukebox downstairs.
	var record := ENCORE if city.get_meta(&"luna_encore",false) else DEFAULT_SET
	_bpm = record.bpm
	_music = speaker(self,record.clip,Vector3(7,9.7,-7),78)
	_music.max_db = -1.0
	_beat = lamp(Vector3(5,10,-3),"ff1565",13,8)
	lamp(Vector3(10,10,-6),"2bbaff",12,8)
	_performers.append(person(["Xan","DJ","steady",8,Dialogue.XAN],Vector3(7,8,-8.96)))
	# Leave a gap to talk to Xan across the DJ booth.
	for guest in [["Jules",0,4.55,-5.86,-0.53,Dialogue.JULES],["Mae",3,9.55,-5.5,0.43,Dialogue.MAE],
			["Paz",6,4.5,-4.1,-1.2,Dialogue.PAZ],["Ben",1,6.1,-3.7,1.27,Dialogue.BEN],
			["Kai",7,8.35,-3.4,0.26,Dialogue.KAI]]:
		_performers.append(person([guest[0],"guest","bold",guest[1],guest[5]],
			Vector3(guest[2],ROOF,guest[3]),Vector3.ZERO,self,guest[4]))
	for performer in _performers:
		_roof_voices.append(performer.voice)


func _rail(start: Vector3, axis: Vector3, length: float) -> void:
	var center := start + axis*length*0.5
	var span := axis*length + Vector3(0.062,0,0.062)
	trim.block(center+Vector3.UP*0.58,span+Vector3.UP*1.16)
	for y in [0.1,0.56,1.12]:
		trim.part(STEEL,center+Vector3.UP*y,span+Vector3.UP*0.058,INK)
	trim.part(LIGHT,center+Vector3.UP*1.16,span+Vector3.UP*0.018,"ffa872")
	var count := ceili(length/1.65)
	for i in count+1:
		trim.part(STEEL,start+axis*(length*i/count)+Vector3.UP*0.56,Vector3(0.08,1.12,0.08),INK)


func _lounge() -> void:
	for x in [12,13.15,14.3]:
		trim.solid("fabric_leather_02",Vector3(x,8.25,-1.6),Vector3(1.14,0.5,1.1),"d79e6f")
		trim.solid("fabric_leather_02",Vector3(x,8.72,-1.12),Vector3(1.14,0.52,0.28),"c89064")
	trim.solid("wood_table_001",Vector3(13,8.24,-3.2),Vector3(2.3,0.48,0.81))
	for x in [12.2,12.47,13.6,13.92]:
		trim.part(STEEL,Vector3(x,8.56,-3.16),Vector3(0.09,0.16,0.09),"f1a435","round")
		trim.part(STEEL,Vector3(x,8.64,-3.16),Vector3(0.077,0.01,0.077),"c1c4cc","round")
	trim.part(LIGHT,Vector3(13,8.62,-3.2),Vector3(0.19,0.29,0.19),"ffc984","oval")
	lamp(Vector3(13,9.14,-3.2),"ffac53",5,4)
	for x in [10.72,15.5]:
		prop("coastal_pocket_planter",Vector3(x,8,-1.5),1.45)
	for guest in [["Lou",5,12.3,-0.32,Dialogue.LOU],["Vic",1,13.95,0.29,Dialogue.VIC]]:
		_performers.append(person([guest[0],"lounger","steady",guest[1],guest[4]],
			Vector3(guest[2],8.5,-2.03),Vector3.ZERO,self,guest[3]))
	var bea := person(["Bea","guest","steady",7,Dialogue.BEA],
		Vector3(13,8,-4.26),Vector3.ZERO,self,PI)
	_roof_voices.append(bea.voice)


func _process(delta: float) -> void:
	var inside: bool = $Bar/Inside.has_overlapping_bodies()
	_room_db = move_toward(_room_db, -32.0 if inside else 0.0, 36 * delta)
	var speaking := false
	for voice in _roof_voices:
		if voice.playing:
			speaking = true
			break
	_duck_db = move_toward(_duck_db, -10.0 if speaking else 0.0, delta * (120 if speaking else 18))
	_music.volume_db = _room_db + _duck_db
	# Cap near-field gain too: the DJ stands inside the speaker's unit radius.
	_music.max_db = _duck_db - 1.0
	var beat := _music.get_playback_position()*TAU*_bpm/60.0
	_beat.light_energy = 8+sin(beat)*3
	for i in _performers.size():
		var dancer := _performers[i]
		var visual := dancer.get_node("Visual")
		var seated := dancer.role == "lounger"
		var dj := dancer.role == "DJ"
		if dancer.state != Resident.State.ROUTINE or dancer.global_position.distance_to(dancer.home) > 0.2:
			if visual.position != Vector3.ZERO:
				visual.position = Vector3.ZERO
				for side in ["Left","Right"]:
					visual._turn(side+"UpLeg",Vector3.ZERO)
					visual._turn(side+"Leg",Vector3.ZERO)
			continue
		var phase := beat*0.5 + i*1.7
		var sway := sin(phase)
		var bend := 0.18+0.14*sin(beat+i*0.3)
		visual.position.y = -0.78 if seated else -0.85*(1-cos(bend))
		visual._turn("Spine",Vector3(0.13 if dj else 0.03,0.21*sway,0.09*cos(phase)))
		visual._turn("Head",Vector3(0.22 if dj else 0.12*sin(beat),0.28*sway,0))
		for sign_x in [-1.0,1.0]:
			var side := "Right" if sign_x < 0 else "Left"
			visual._turn(side+"UpLeg",Vector3(-1.54 if seated else -bend,0,0))
			visual._turn(side+"Leg",Vector3(1.54 if seated else 2*bend,0,0))
			var overhead: bool = i in [1,5] and sign_x > 0
			var swing := -0.52 if seated or dj else -0.46+0.47*sin(phase+sign_x)
			var lift := 1.28 if seated or dj else 1.03+0.27*cos(phase+sign_x)
			if overhead:
				lift = -0.94+0.22*sway
			elif i == 3:
				swing = -1.24+0.22*sway
			visual._turn(side+"Arm",Vector3(swing,0,-lift*sign_x))
			visual._turn(side+"ForeArm",Vector3(0,-sign_x*(0.68+0.32*sway),0))
		# This pose overrides the stationary leg animation after physics.
		if seated:
			visual.contacts.hide()
		else:
			visual.update_contacts()


func _on_foot(body: Node3D) -> bool:
	return body is CharacterBody3D and body.is_in_group("player") and body.is_visible_in_tree() \
		and body.get("controls_enabled") != false and not body.has_meta("active_vehicle") \
		and (body.collision_layer & 2) != 0 and (body.collision_layer & 4) == 0 and not city.is_map_open()


func _ride(body: Node3D, stop: Vector3) -> void:
	if not _on_foot(body):
		return
	body.velocity = Vector3.ZERO
	body.global_position = to_global(stop + Vector3.UP*0.06)


func _physics_process(_delta: float) -> void:
	_hint.hide()
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if not player or not _on_foot(player):
		_climber = null
		return
	var p := to_local(player.global_position)
	var grip := bool(player.get_meta("can_climb",false))
	if _climber == player:
		if not grip or p.z < -1.3 or absf(p.x+11)>2 or p.z>2.9:
			_climber = null
		else:
			player.velocity = global_basis * (Vector3.UP*4 if p.y < ROOF+0.32 else Vector3.FORWARD*4)
			return
	var up := p.distance_to(ASCENT)<1.7 and p.z>0 and absf(p.x-ASCENT.x)<0.8
	var down := p.distance_to(LIFT)<1.6 and p.z < -1.4
	if not up and not down:
		return
	_hint.position = ASCENT+Vector3.UP*2.3 if up else Vector3(-1,ROOF+1.42,-1.65)
	_hint.text = "E  ·  Lift to street" if down else ("E  ·  Climb" if grip else "Equip a grip suit at Headlands Supply")
	_hint.show()


func _unhandled_input(event: InputEvent) -> void:
	if not _hint.visible or not event.is_action_pressed("interact"):
		return
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if not player or not _on_foot(player):
		return
	var p := to_local(player.global_position)
	if p.distance_to(LIFT)<1.6 and p.z < -1.4:
		_ride(player,Vector3(-1,0,1.1))
	elif p.distance_to(ASCENT)<1.7 and player.get_meta("can_climb",false):
		_climber = player
	get_viewport().set_input_as_handled()
