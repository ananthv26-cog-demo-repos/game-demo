extends Node
## Two blocks along the Tidal bus line. The residents walk between stops;
## their shared story lives in Paloma's regulars entry across site reloads.

const Site := preload("site.gd")
const Resident := preload("res://scripts/npc/resident.gd")
const SONG := preload("res://scenes/interiors/jukebox.gd").FOG

@onready var site: Site = get_parent()
var paloma: Neighbor
var bee: Neighbor
var cal: Neighbor
var radio := AudioStreamPlayer3D.new()
var dial: OmniLight3D


class RadioPose extends Resident.Pose:
	var lead_hand: String
	var body: MeshInstance3D

	func dress(scene: PackedScene) -> void:
		super.dress(scene)
		body = _rig.get_node("Mesh_0")

	func _stance() -> void:
		super._stance()
		# Melee temporarily swaps in a closed-fist mesh without morphs.
		if _strike > 0 or body.get_blend_shape_count() == 0:
			return
		var beat := sin(_phase * 2.1)
		for side in ["Left","Right"]:
			var lead: bool = side == lead_hand
			var sign_x := 1.0 if side == "Left" else -1.0
			var emphasis := _talk * (0.84 + 0.16 * beat if lead else 0.32 - 0.21 * beat)
			var swing := 0.16 + 0.08 * sin(_phase) * sign_x - 0.42 * emphasis
			var bend := (0.96 if lead else 0.55) + 0.09 * cos(_phase) + 0.66 * emphasis
			_turn(side+"Arm", Vector3(swing,0,-sign_x*(1.15-0.18*emphasis)))
			_turn(side+"ForeArm", Vector3(-sign_x*0.48*emphasis,-sign_x*bend,-sign_x*0.21))
			# The rig ends at the wrists. Each hand has its own knuckle curl.
			body.set_blend_shape_value(body.find_blend_shape_by_name(side+"Curl"),0.85-0.34*emphasis)


class Neighbor extends Resident:
	var friend: Neighbor
	var meeting := false

	func _init(lead_hand := "") -> void:
		if not lead_hand.is_empty():
			# Contacts are not parented to the default pose until _ready.
			_visual.contacts.free()
			_visual.free()
			_visual = RadioPose.new()
			_visual.lead_hand = lead_hand

	func wear(item: PackedScene, joint: String) -> void:
		var rig := _visual.find_child("Skeleton3D",true,false) as Skeleton3D
		var strap := BoneAttachment3D.new()
		rig.add_child(strap)
		strap.bone_name = joint
		# Both pieces were fitted in Blender in the character's bind pose.
		var gear: Node3D = item.instantiate()
		gear.transform = rig.get_bone_global_rest(strap.bone_idx).affine_inverse()
		strap.add_child(gear)

	func _routine(delta: float) -> Vector3:
		var motion := super._routine(delta)
		if meeting and motion.is_zero_approx() and global_position.distance_to(friend.global_position) < 2.5:
			_face(friend.global_position - global_position)
		return motion


func _ready() -> void:
	name = "Shortwave"
	_set_up_camp()
	paloma = site.person(["Paloma","unhoused","steady",preload("res://assets/models/characters/tidal_paloma.glb"),
		"Lost my brother's station. Ask Cal, one block past my tent?",
		"Look for his cart outside Luz Óptica. Same sidewalk."],
		site.ground(-20.55,-25),Vector3.ZERO,site,0.98,Neighbor.new("Left"))
	bee = site.person(["Bee","unhoused","restless",4,
		"I stash my bedroll with Paloma while I'm out on deliveries.",
		"Look for her blue tent just past the bus stop."],
		site.ground(-19.35,-7),Vector3.ZERO,site,PI/2,Neighbor.new())
	paloma.friend = bee
	bee.friend = paloma
	cal = site.person(["Cal","unhoused","wary",preload("res://assets/models/characters/tidal_cal.glb"),
		"I sleep near this bench. My sister's down by the bus stop.",
		"Paloma used to spin records. I sneak her sets onto the air."],
		site.ground(-20.3,-109),Vector3.ZERO,site,1.91,Neighbor.new("Right"))
	paloma.wear(preload("res://assets/models/props/paloma_monitors.glb"),"mixamorig_Head")
	cal.wear(preload("res://assets/models/props/cal_transmitter.glb"),"mixamorig_Spine2")
	for neighbor in [paloma,bee,cal]:
		neighbor.conversation = _talk
	site.city.clock.minute_changed.connect(_schedule)
	_schedule(site.city.clock.weekday,site.city.clock.minute)
	_tune()


func _set_up_camp() -> void:
	var tent := site.ground(-19.08,-27)
	site.prop("tidal_bivouac",tent,1,-PI/2)
	_local_light(tent+Vector3(-0.45,0.85,0.28),"ffaf64",4.6,2.3)
	_local_light(Vector3(-19.28,2.56,-22.43),"ffcd94",6,3.2)
	site.lamp(Vector3(-21.1,2.8,-24.38),"59dfff",3.6,0.78)
	site.lamp(Vector3(-22.8,2.26,-26.55),"ffbc92",5.4,1.3)
	var crate := site.ground(-19.25,-25.35)
	site.trim.solid(Site.STEEL,crate+Vector3.UP*0.19,Vector3(0.43,0.38,0.68),"334544")
	for y in [0.04,0.35]:
		site.trim.part(Site.STEEL,crate+Vector3.UP*y,Vector3(0.46,0.05,0.71),"9ea994")
	var receiver := site.prop("tidal_receiver",crate+Vector3.UP*0.38,1,-PI/2)
	radio.stream = SONG.clip
	radio.unit_size = 3
	radio.max_distance = 18
	radio.max_db = -6
	radio.position.y = 0.16
	receiver.add_child(radio)
	dial = site.lamp(crate+Vector3(-0.42,0.73,0),"5ffff1",3.6,0.4)
	dial.light_specular = 0
	var cart := site.ground(-19.45,-110.5)
	site.prop("tidal_cart",cart,1,-1.15)
	_local_light(Vector3(-19,3.32,-111.5),"ffc58d",6,4.2)
	site.lamp(Vector3(-19.4,3.4,-108.6),"70c5ff",5,1.45)
	site.lamp(Vector3(-22.85,2.49,-110.85),"ffcf9a",6,1.75)
	site.lamp(site.ground(-21,-9.5)+Vector3.UP*2.6,"bce8ff",6,1.4)


func _local_light(at: Vector3, color: Color, radius: float, energy: float) -> void:
	var light := site.lamp(at,color,radius,energy)
	light.shadow_enabled = true
	light.light_size = 0.12
	light.distance_fade_shadow = 16
	light.distance_fade_begin = 25


func _schedule(_day: int, minute: int) -> void:
	# Paloma meets Bee after the lunch run. Cal checks the bench at
	# first and last service; he doesn't cross the avenue to get there.
	var lunch := minute >= 12*60 and minute < 14*60
	var service := minute >= 6*60 and minute < 9*60 or minute >= 17*60 and minute < 20*60
	paloma.meeting = lunch
	bee.meeting = lunch
	_route(paloma,-19.4 if lunch else -20.55,-17.3 if lunch else -25,0)
	_route(bee,-19.35,-15.8 if lunch else -7,0 if lunch else -5)
	_route(cal,-20.3,-98 if service else -109,-2.5 if service else -1)


func _route(person: Resident, x: float, z: float, distance: float) -> void:
	person.home = site.to_global(site.ground(x,z))
	person.destination = person.home + site.global_basis.z * distance


func _talk(id: StringName, line: String) -> String:
	var story := paloma.memory
	match id:
		&"Paloma":
			if story.get("frequency",false):
				if not story.get("tuned",false):
					story.tuned = true
					_tune()
					return "88.3! That's my old set. Cal kept the tapes!"
				return "Hear that hiss? We recorded it in the fog at Ocean Beach."
			story.asked = true
		&"Cal":
			if story.get("tuned",false):
				return "She recognized it? Wait till she hears side B."
			if story.get("asked",false):
				story.frequency = true
				return "Tell Paloma it's 88.3. Don't spoil the surprise."
		&"Bee":
			if story.get("tuned",false):
				return "Paloma's back on the air! That's my ride home sorted."
	return line


func _tune() -> void:
	var tuned: bool = paloma.memory.get("tuned",false)
	set_process(tuned)
	if tuned and DisplayServer.get_name() != "headless":
		radio.play()


func _process(_delta: float) -> void:
	var beat := radio.get_playback_position() * SONG.bpm / 60.0
	dial.light_energy = 1.7 + 0.65*cos(TAU*beat)
