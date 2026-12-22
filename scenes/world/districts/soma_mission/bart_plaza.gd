extends "site.gd"
## Each entrance faces 16th. Local -Z descends, -X faces Mission.
const DEPTH := 3.84
const RUN := 7.2
const STEPS := 24
const WIDTH := 5.6
const STREET := Vector3(-5.16, 0, -5.8)
const LANDING := Vector3(-1.8, -DEPTH, -8.85)
const ZINC := "c3cbd1"
const NAVY := "153556"
const AMBER := "ffb835"
const MARBLE := "dfd9cc"

var _prompt: Label3D
var _chime: AudioStreamPlayer3D
@onready var northeast := name == &"BartNE"


func _ready() -> void:
	# The site anchor sits inside the survey pit, not on the finished pavement.
	position.y = 7.04 if northeast else 7.68
	_deck()
	_stairs()
	_entrance()
	if northeast:
		_elevator()
	else:
		set_physics_process(false)
		set_process_unhandled_input(false)
	_plaza()
	trim.finish()


func _deck() -> void:
	# A level apron with a two-metre transition down to the existing grade.
	for side in [-1, 1]:
		trim.solid(STONE, Vector3(5.4*side,-0.16,-4), Vector3(5.2,0.32,18), MARBLE)
	trim.solid(STONE, Vector3(0,-0.16,2.5), Vector3(WIDTH,0.32,5), MARBLE)
	trim.solid(STONE, Vector3(0,-0.16,-11.7), Vector3(WIDTH,0.32,2.6), MARBLE)
	var apron := Blocks.new()
	var corners := [Vector2(-8,-9),Vector2(8,-9),Vector2(8,9),Vector2(-8,9)]
	for i in 4:
		var a: Vector2 = corners[i-1]
		var b: Vector2 = corners[i]
		var count := int(a.distance_to(b)/2)
		var first := apron.vertices.size()
		for j in count+1:
			var t := float(j)/count
			var inner := a.lerp(b,t) + Vector2(0,-4)
			var outer := inner + a.sign().lerp(b.sign(),t)*2
			for point in [Vector3(inner.x,0,inner.y), ground(outer.x,outer.y)-Vector3.UP*0.035]:
				apron.vertices.append(point)
				apron.normals.append(Vector3.UP)
				apron.tangents.append_array(PackedFloat32Array([1,0,0,-1]))
				apron.colors.append(Color(MARBLE))
				apron.uv.append(Vector2(point.x,point.z))
			if j < count:
				var k := first + j*2
				apron.indices.append_array(PackedInt32Array([k,k+1,k+2,k+2,k+1,k+3]))
	add_child(apron.shell(trim._finish_material(STONE)))
	for i in range(-7,8):
		trim.part(STONE,Vector3(i,0.002,2.5),Vector3(0.014,0.006,5),"887c74")
	for z in range(-12,5):
		for s in [-1,1]:
			trim.part(STONE,Vector3(s*5.4,0.002,z),Vector3(5.2,0.006,0.014),"887c74")
		if z > 0 or z < -10:
			trim.part(STONE,Vector3(0,0.002,z),Vector3(WIDTH,0.006,0.014),"887c74")


func _stairs() -> void:
	# One continuous walking surface keeps Jolt capsules and the spring arm off riser edges.
	var slope := atan(DEPTH/RUN)
	var angle := Vector3(-slope,0,0)
	var normal := Vector3.UP.rotated(Vector3.RIGHT,-slope)
	trim.block(Vector3(0,-DEPTH/2,-RUN/2)-normal*0.1,
		Vector3(WIDTH,0.2,Vector2(RUN,DEPTH).length()),angle)
	for i in STEPS:
		var lip := Vector3(0,-(i+1)*DEPTH/STEPS,-i*RUN/STEPS)
		trim.part(STONE,lip+Vector3(0,-0.105,-0.15),Vector3(WIDTH,0.21,0.3),"c6bfaf")
		trim.part(STEEL,lip+Vector3(0,0.006,-0.04),Vector3(WIDTH,0.018,0.085),NAVY)
		if i%4 == 0:
			trim.part(LIGHT,lip+Vector3(0,-0.07,0.006),Vector3(5.48,0.026,0.01),"ffcf85")
	trim.solid(STONE,Vector3(0,-DEPTH-0.15,-8.8),Vector3(WIDTH,0.3,3.2),MARBLE)
	for z in [0.4,-7.6]:
		var warning := Vector3(0,0.008 if z > 0 else -DEPTH+0.008,z)
		trim.part(STONE,warning,Vector3(WIDTH,0.016,0.54),AMBER)
		for x in range(-26,27):
			for row in range(-2,3):
				trim.part(STEEL,warning+Vector3(x*0.1,0.009,row*0.1),Vector3(0.046,0.009,0.046),AMBER,"round")
	for s in [-1,1]:
		var x: float = 3.0*s
		trim.solid(STONE,Vector3(x,-1.58,-5.2),Vector3(0.4,5.16,10.4),MARBLE)
		trim.part(STEEL,Vector3(x,1.035,-5.2),Vector3(0.48,0.07,10.5),NAVY)
		trim.part(LIGHT,Vector3(x,0.96,-5.2),Vector3(0.45,0.035,10.4),"8ceafa")
		for y in [0.64,0.93]:
			trim.part(STEEL,Vector3(s*2.53,y-DEPTH/2,-RUN/2),Vector3(0.065,8.2,0.065),ZINC,"round",
				Vector3(PI/2-slope,0,0))
		for i in 7:
			trim.part(STEEL,Vector3(s*2.53,0.43-i*DEPTH/6,-i*RUN/6),Vector3(0.06,1,0.06),ZINC,"round")
	trim.solid(STONE,Vector3(0,-1.58,-10.6),Vector3(6.4,5.16,0.4),NAVY)
	trim.part(STEEL,Vector3(0,1.035,-10.6),Vector3(6.46,0.07,0.49),ZINC)
	poster("bart_platform",Vector3(0,-2.1,-10.36),4.4,0.825,1.2)
	lamp(Vector3(0,-1.2,-8.4),"ffdda4",6.5,3.5)


func _entrance() -> void:
	for side in [-1,1]:
		var foot := Vector3(side*3,0,0)
		trim.solid(STEEL,foot+Vector3.UP*1.83,Vector3(0.32,3.66,0.42),NAVY)
		trim.part(LIGHT,foot+Vector3(0,1.65,0.22),Vector3(0.075,2.68,0.024),"92e6ff")
		trim.part(STEEL,foot+Vector3(0,0.14,0.04),Vector3(0.48,0.28,0.54),ZINC)
	trim.solid(STEEL,Vector3(0,3.22,0),Vector3(6.44,1.04,0.44),INK)
	poster("bart_entry",Vector3(0,3.22,0.235),6.32,0.95,1.15)
	trim.part(STEEL,Vector3(0,3.82,-0.6),Vector3(7.12,0.16,3.1),NAVY)
	trim.part(LIGHT,Vector3(0,3.76,0.96),Vector3(7,0.055,0.03),"ffdb9a")
	for i in 33:
		trim.part("wood_floor",Vector3((i-16)*0.21,3.68,-0.99),Vector3(0.13,0.12,1.52),"dd9952")
	trim.part(LIGHT,Vector3(0,2.69,0),Vector3(6,0.035,0.26),"ffdb9a")
	lamp(Vector3(0,2.56,0),"ffe2bf",6,1.9)
	var base := Vector3(-6.9,0,2.4)
	trim.solid(STEEL,base+Vector3.UP*2.78,Vector3(0.55,5.56,1.86),NAVY)
	trim.solid(STONE,base+Vector3.UP*0.26,Vector3(0.82,0.52,2.12),ZINC)
	for side in [-1,1]:
		poster("bart_pylon",base+Vector3(side*0.285,3,0),1.64,4.92,1.2,Vector3(0,side*PI/2,0))
		trim.part(LIGHT,base+Vector3(0,3,side*0.94),Vector3(0.08,4.9,0.03),"88e5ff")


func _elevator() -> void:
	var shaft := Vector3(-5.16,0,-8.85)
	trim.block(shaft+Vector3.UP*2.6,Vector3(3.62,5.2,3.6))
	for s in [-1,1]:
		for t in [-1,1]:
			var post := shaft+Vector3(s*1.8,2.62,t*1.8)
			trim.part(STEEL,post,Vector3(0.18,5.24,0.18),NAVY)
			trim.part(LIGHT,post+Vector3(s*0.1,0,0),Vector3(0.025,5,0.075),"6dfaff")
		trim.part("glass",shaft+Vector3(s*1.8,2.6,0),Vector3(0.025,5.15,3.6))
		trim.part("glass",shaft+Vector3(0,2.6,s*1.8),Vector3(3.6,5.15,0.025))
		trim.part(STEEL,shaft+Vector3(s*1.03,2.5,-0.86),Vector3(0.15,5,0.24),ZINC)
		trim.part(STEEL,shaft+Vector3(s*0.4,3.7,0),Vector3(0.045,2.6,0.045),INK,"round")
	for y in [0.16,2.68,5.2]:
		trim.part(STEEL,shaft+Vector3.UP*y,Vector3(3.86,0.18,3.86),NAVY)
		trim.part(LIGHT,shaft+Vector3.UP*(y-0.1),Vector3(3.83,0.045,3.83),"85e4ff")
	trim.part(STEEL,shaft+Vector3.UP*5.41,Vector3(4.38,0.24,4.38),ZINC)
	trim.part(STEEL,shaft+Vector3(0,4.5,1.86),Vector3(3.65,0.64,0.1),NAVY)
	poster("bart_elevator",shaft+Vector3(0,4.5,1.925),3.58,0.57,1.1)
	_door(shaft+Vector3.BACK*1.86,0)
	_door(Vector3(-2.78,-DEPTH,-8.85),PI/2)
	lamp(shaft+Vector3.UP*3.8,"5ad6ff",6,3)
	_prompt = Label3D.new()
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.pixel_size = 0.0028
	_prompt.hide()
	add_child(_prompt)
	_chime = AudioStreamPlayer3D.new()
	_chime.stream = preload("res://assets/audio/bart_lift.wav")
	_chime.max_distance = 11
	add_child(_chime)


func _door(at: Vector3, yaw: float) -> void:
	var face := Transform3D(Basis(Vector3.UP,yaw),at)
	var angles := Vector3(0,yaw,0)
	for s in [-1,1]:
		trim.part(STEEL,face*Vector3(s*0.51,1.18,0.045),Vector3(0.99,2.36,0.07),ZINC,"box",angles)
		trim.part(STEEL,face*Vector3(s*1.08,1.23,0.07),Vector3(0.14,2.46,0.14),NAVY,"box",angles)
	trim.part(LIGHT,face*Vector3(0,2.45,0.085),Vector3(2.24,0.07,0.08),"90ffcc","box",angles)
	trim.part(STEEL,face*Vector3(1.31,1.16,0.05),Vector3(0.26,0.46,0.09),INK,"box",angles)
	trim.part(LIGHT,face*Vector3(1.31,1.16,0.1),Vector3(0.12,0.12,0.025),"ffcb64","box",angles)


func _stop(player: CharacterBody3D) -> Vector3:
	if not player or not player.is_visible_in_tree() or player.has_meta("active_vehicle") \
			or player.get("controls_enabled") == false or city.is_map_open():
		return Vector3.INF
	var p := to_local(player.global_position)
	for stop in [STREET,LANDING]:
		if p.distance_to(stop) < 1.45 and absf(stop.y-p.y) < 0.42:
			return stop
	return Vector3.INF


func _physics_process(_delta: float) -> void:
	var stop := _stop(get_tree().get_first_node_in_group("player") as CharacterBody3D)
	_prompt.visible = stop.is_finite()
	if _prompt.visible:
		_prompt.position = stop+Vector3.UP*2.15
		_prompt.text = "E  ·  Elevator to BART" if stop == STREET else "E  ·  Elevator to street"


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	var stop := _stop(player)
	if not stop.is_finite():
		return
	var exit := LANDING if stop == STREET else STREET
	player.velocity = Vector3.ZERO
	player.global_position = to_global(exit + Vector3.UP*0.06)
	preload("res://scripts/core/drawn_pose.gd").reset(player)
	_chime.position = exit + Vector3.UP
	_chime.play()
	get_viewport().set_input_as_handled()


func _plaza() -> void:
	var art := "bart_bay" if northeast else "bart_sol"
	poster(art,Vector3(0,-0.24,-10.38),5.58,2.09,0.32)
	for side in [-1,1]:
		poster(art,Vector3(side*2.78,-0.98,-5.19),10.36,3.86,0.23,Vector3(0,-side*PI/2,0))
		for i in 4:
			poster(art,Vector3(side*3.21,0.51,-1.3-i*2.6),2.55,0.92,0.14,Vector3(0,side*PI/2,0))
		for row in 3:
			for j in 49:
				var tint: String = [NAVY,"19b3b5",AMBER,"c4361e"][posmod(j/2+row,4)]
				trim.part(STONE,Vector3(side*(3.4+row*0.21),0.007,-j*0.21),
					Vector3(0.2,0.015,0.2),tint)
	# A tiled windbreak and waiting bench on the SW side, opposite the lift.
	if not northeast:
		trim.solid(STONE,Vector3(-5.56,1.52,-6.4),Vector3(4.6,3.04,0.38),NAVY)
		trim.part(STEEL,Vector3(-5.56,3.12,-6.4),Vector3(4.8,0.16,0.7),ZINC)
		poster(art,Vector3(-5.56,1.94,-6.19),4.52,1.7,0.42)
		trim.part(LIGHT,Vector3(-5.56,3,-6.1),Vector3(4.46,0.04,0.07),"ffda8b")
		prop("bay_transit_bench",Vector3(-5.55,0,-5.5),1.3)
		lamp(Vector3(-5.4,2.5,-4.5),"ffca76",5,1.6)
	var trees := preload("res://scenes/props/street_tree.gd").new()
	var planters := {
		Vector3(6.65,0,1.2): &"TransitSpreading",
		Vector3(6.5,0,-9.3): &"Vase",
		Vector3(-6.4,0,-11.9): &"Compact",
	}
	for pos: Vector3 in planters:
		trim.solid(STONE,pos+Vector3.UP*0.19,Vector3(2.22,0.38,2.22),NAVY)
		trim.part("wood_floor",pos+Vector3.UP*0.415,Vector3(2.34,0.095,2.34),"c98954")
		trim.part(STONE,pos+Vector3.UP*0.47,Vector3(1.83,0.06,1.83),"49352a")
		var tree := trees.create(planters[pos])
		tree.position = pos + Vector3.UP*0.5
		tree.scale *= 1.13
		tree.rotation.y = pos.z
		add_child(tree)
		trim.block(pos+Vector3.UP*2,Vector3(0.46,4,0.46))
	prop("coastal_pocket_planter",Vector3(6.7,0,-1.1),1.36,PI/2)
	prop("curbside_bike_dock",Vector3(6.7,0,-5.6),1.12,PI/2)
	prop("coastal_pocket_planter",Vector3(-6.87,0,-0.3),1.24,PI/2)
	_commuters()


func _commuters() -> void:
	var arrivals := ["Marisol","commuter","steady",7,"The elevator's on this side.","Try the stairs for the view."] if northeast else \
		["Amir","commuter","restless",3,"Which way to Dolores?","I'll cut across to Valencia."]
	var departures := ["Nell","commuter","restless",4,"Three minutes to make my train!","I need the Antioch line."] if northeast else \
		["Mateo","commuter","steady",5,"I'm headed to the East Bay.","Catch you on the way back."]
	person(arrivals,Vector3(1.66,-DEPTH,-8.92),Vector3(0,DEPTH,13.12))
	person(departures,Vector3(-1.45,0,3.8),Vector3(0,-DEPTH,-11.68),self,0)
	if northeast:
		person(["Ines","commuter","steady",6,"Last bike in the rack.","The train beats traffic."],
			Vector3(4.92,0,-4.75),Vector3(0,0,7.6),self,-PI/2)
	else:
		person(["Cruz","commuter","wary",8,"We always meet by the sunset tiles.","You seen my sister?"],
			Vector3(-5,0,-3.8),Vector3(0,0,5.1))
