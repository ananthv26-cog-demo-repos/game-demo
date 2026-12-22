extends Node3D
## Register three screens at the co-op. Only the finished edition survives streaming.
const Fitout := preload("res://scenes/interiors/fitout.gd")
const Dialogue := preload("dialogue.gd")
const Voice := preload("res://scripts/npc/voice.gd")
const PLATES := preload("res://assets/textures/soma_mission/dolores_print.jpg")
const EDITION := &"colibri_edition"
const INKS := ["Marigold", "Vermilion", "Midnight"]
const COLORS := ["ffa826", "ed4832", "112d3a"]
const MARKS := [0.36, 0.68, 0.48]
const STEEL := Fitout.METAL
const WOOD := Fitout.WALNUT
const DARK := "203e40"
const STOCK := "ffeccb"

var trim := Fitout.new(self)
var proof := StandardMaterial3D.new()
var edition: MeshInstance3D
var blade := Node3D.new()
var pull := AudioStreamPlayer3D.new()
var guide := Voice.new(Dialogue.LIDIA)
var speaking := 0.0
var coached := false
var meter := Meter.new()
var plate := -1
var phase := 0.0
var pressing := false
var missed := 0.0
@onready var site := get_parent()


func _ready() -> void:
	_shopfront()
	_street_display()
	_bench()
	trim.finish()
	pull.stream = preload("res://assets/audio/squeegee.wav")
	pull.position = blade.position
	pull.max_distance = 11
	add_child(pull)
	guide.position = Vector3(-1.02,1.5,0.36)
	add_child(guide)
	var hud := CanvasLayer.new()
	hud.layer = 4
	add_child(hud)
	hud.add_child(meter)
	meter.add_to_group(&"exclusive_interact_prompt")
	meter.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	meter.position.y -= 260 # Clear the wardrobe prompt.
	meter.hide()
	_show_plate(3 if site.city.has_meta(EDITION) else 1)


func _shopfront() -> void:
	trim.part(WOOD, Vector3(0,1.44,0.06), Vector3(4.1,3.18,0.07), DARK)
	for i in 32:
		trim.part(Fitout.OAK, Vector3(i*0.126-1.95,1.34,0.11), Vector3(0.12,2.87,0.055), "40817a")
	for side in [-1,1]:
		trim.part(STEEL, Vector3(side*2,1.45,0.16), Vector3(0.12,3.2,0.21), DARK)
		trim.part(STEEL, Vector3(side*1.88,2.71,0.77), Vector3(0.041,0.045,1.5), DARK)
		trim.part(STEEL, Vector3(side*1.88,2.43,0.78), Vector3(0.04,0.04,1.32), DARK,"box",Vector3(-0.43,0,0))
	for i in 17:
		var x := (i-8)*0.24
		var fabric := "ca4430" if i%2 else STOCK
		trim.part(Fitout.HIDE, Vector3(x,2.91,0.78), Vector3(0.24,0.05,1.5), fabric,"box",Vector3(0.23,0,0))
		trim.part(Fitout.HIDE, Vector3(x,2.68,1.507), Vector3(0.24,0.16,0.032), fabric)
		trim.part(Fitout.HIDE, Vector3(x,2.6,1.507), Vector3(0.24,0.03,0.18), fabric,"round",Vector3(PI/2,0,0))
	trim.part(STEEL, Vector3(0,3.39,0.18), Vector3(4.09,0.83,0.32), DARK)
	site.poster("colibri", position+Vector3(0,3.39,0.347),4,0.78,0.16)
	trim.part(Fitout.LIGHT, Vector3(0,2.69,1.21), Vector3(3.54,0.035,0.045), "ffd497")
	var lamp: OmniLight3D = site.lamp(position+Vector3(0,2.42,1.14),"ffe2bc",3.7,1.14)
	lamp.shadow_enabled = true
	lamp.light_specular = 0.14
	lamp.distance_fade_shadow = 15
	# A clipped proof behind the press is readable from the opposite curb.
	trim.part(WOOD, Vector3(0.98,1.68,0.19), Vector3(1.28,1.84,0.08), "cc8651")
	for x in [0.57,1.39]:
		trim.part(STEEL, Vector3(x,2.52,0.25), Vector3(0.091,0.11,0.026), DARK)
	proof.albedo_texture = PLATES
	proof.uv1_scale = Vector3(0.5,0.5,1)
	proof.normal_enabled = true
	proof.normal_texture = preload("res://assets/textures/concrete/nor_gl.png")
	proof.normal_scale = 0.16
	proof.roughness_texture = preload("res://assets/textures/concrete/rough.jpg")
	proof.metallic_texture = preload("res://assets/textures/interiors/dielectric.png")
	_paper(Vector3(0.98,1.68,0.233),1.12,0)
	for y in [1.18,1.86,2.48]:
		trim.part(WOOD, Vector3(-1.02,y,0.32), Vector3(1.62,0.047,0.39), "d5a371")
		for x in [-1.69,-0.35]:
			trim.part(STEEL, Vector3(x,y-0.08,0.31), Vector3(0.035,0.036,0.38), DARK,"box",Vector3(-0.56,0,0))
	for i in 9:
		var x := -1.69+i*0.155
		var h := 0.32+0.16*sin(i*5.0)
		trim.part(Fitout.STONE, Vector3(x,1.89+h/2,0.35), Vector3(0.13,h,0.13), STOCK,"round")
		trim.part(STEEL, Vector3(x,1.89+h,0.35), Vector3(0.098,0.003,0.098), DARK,"round")
		trim.part(Fitout.STONE, Vector3(x,1.96,0.35), Vector3(0.133,0.05,0.133), COLORS[i%3],"round")
	for i in 6:
		_tin(Vector3(-1.63+i*0.236,1.21,0.34),i%3)


func _street_display() -> void:
	# Between the counter and the rooftop lift, facing the 16th Street approach.
	trim.part(WOOD,Vector3(3.82,1.54,0.08),Vector3(2.47,1.92,0.14),"865341")
	site.poster("cartelera",position+Vector3(3.82,1.54,0.157),2.32,1.74,0.28)
	trim.part(STEEL,Vector3(3.82,2.56,0.21),Vector3(2.6,0.08,0.42),DARK)
	trim.part(Fitout.LIGHT,Vector3(3.82,2.51,0.39),Vector3(2.18,0.03,0.04),"ffbc67")
	site.lamp(position+Vector3(3.82,2.23,0.76),"ffba78",2.7,0.84)
	edition = _paper(Vector3(4.42,1.38,0.21),0.76,0)
	edition.rotation.z = 0.064
	edition.material_override = proof.duplicate()
	edition.material_override.uv1_offset = Vector3(0.5,0.5,0)
	edition.visible = site.city.has_meta(EDITION)
	var easel := Vector3(2.34,0.48,1.44)
	trim.block(easel-Vector3.UP*0.07,Vector3(0.79,1.22,0.76))
	for side in [-1,1]:
		var angle := Vector3(-side*0.27,0,0)
		var at := easel+Vector3(0,0,side*0.163)
		trim.part(WOOD,at,Vector3(0.81,1.03,0.054),"d89754","box",angle)
		for x in [-0.36,0.36]:
			trim.part(WOOD,at+Vector3(x,-0.108,0.031*side),Vector3(0.062,1.31,0.075),"df9950","box",angle)
	site.poster("open_press",position+easel+Vector3(0,0,0.206),0.715,0.94,0.25,Vector3(-0.27,0,0))


func _tin(base: Vector3, ink: int) -> void:
	trim.part(STEEL,base+Vector3.UP*0.116,Vector3(0.193,0.23,0.193),"c3c9bc","round")
	trim.part(Fitout.STONE,base+Vector3.UP*0.12,Vector3(0.197,0.175,0.197),STOCK,"round")
	trim.part(Fitout.STONE,base+Vector3.UP*0.14,Vector3(0.2,0.095,0.2),COLORS[ink],"round")
	trim.part(Fitout.STONE,base+Vector3.UP*0.232,Vector3(0.174,0.004,0.174),COLORS[ink],"round")


func _paper(at: Vector3, width: float, angle: float) -> MeshInstance3D:
	var sheet := MeshInstance3D.new()
	sheet.mesh = QuadMesh.new()
	sheet.mesh.size = Vector2(width,width*1.5)
	sheet.position = at
	sheet.rotation.x = angle
	sheet.material_override = proof
	add_child(sheet)
	return sheet


func _bench() -> void:
	trim.block(Vector3(0,0.36,0.78),Vector3(2.92,0.96,0.96))
	trim.part(WOOD, Vector3(0,0.81,0.78), Vector3(2.96,0.092,1.02))
	for x in [-1.31,1.31]:
		for z in [0.43,1.12]:
			trim.part(STEEL, Vector3(x,0.31,z),Vector3(0.086,1,0.086),DARK)
	trim.part(WOOD, Vector3(0,0.16,0.77), Vector3(2.76,0.072,0.84))
	for i in 3:
		_tin(Vector3(-1.26+i*0.25,0.86,0.85),i)
		for j in 7:
			trim.part(Fitout.STONE,Vector3(i*0.76-0.76,0.218+j*0.036,0.81),Vector3(0.66,0.035,0.68),STOCK)
	# A pot of worn brushes on the counter.
	trim.part(STEEL,Vector3(-0.89,1,0.48),Vector3(0.195,0.282,0.195),"acae94","round")
	for i in 7:
		var angle := Vector3(0.12*sin(i),0,0.36*cos(i*1.7))
		var base := Vector3(-0.89,0.96,0.48+sin(i*2.7)*0.036)
		var length := 0.38+0.095*sin(i*1.06)
		var axis := Basis.from_euler(angle).y
		trim.part(WOOD,base+axis*length*0.5,Vector3(0.016,length,0.016),STOCK,"round",angle)
		trim.part(STEEL,base+axis*length,Vector3(0.036,0.051,0.019),"caccd0","box",angle)
		trim.part(Fitout.HIDE,base+axis*(length+0.047),Vector3(0.032,0.05,0.014),COLORS[i%3],"box",angle)
	for i in 12:
		trim.part(Fitout.STONE,Vector3(-0.15,0.866+i*0.016,0.76),Vector3(0.53,0.015,0.78),STOCK,"box",Vector3(0,sin(i)*0.03,0))
	_paper(Vector3(0.59,0.864,0.78),0.52,-PI/2)
	for side in [-1,1]:
		trim.part(WOOD,Vector3(0.59+side*0.31,0.89,0.78),Vector3(0.06,0.06,0.95))
		trim.part(WOOD,Vector3(0.59,0.89,0.78+side*0.44),Vector3(0.56,0.06,0.065))
	blade.position = Vector3(0.59,0.87,0.39)
	add_child(blade)
	var tool := Fitout.new(blade)
	tool.part(Fitout.HIDE,Vector3(0,0.02,0),Vector3(0.5,0.05,0.02),DARK)
	tool.part(WOOD,Vector3(0,0.088,0),Vector3(0.52,0.09,0.039),"da8c4b")
	tool.finish()


func _show_plate(count: int) -> void:
	proof.uv1_offset = Vector3(count%2, floori(count/2.0), 0)*0.5


func _at_press() -> bool:
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if not player or not site._on_foot(player):
		return false
	if player.has_method("is_swimming") and player.is_swimming():
		return false
	var p := to_local(player.global_position)
	return p.z > 1.25 and p.distance_to(Vector3(0,-0.2,1.4)) < 2.0


func _process(delta: float) -> void:
	meter.visible = _at_press()
	if not meter.visible:
		if speaking > 0:
			guide.stop()
			speaking = 0
		if plate >= 0 and not pressing:
			plate = -1
			missed = 0
			_show_plate(3 if site.city.has_meta(EDITION) else 1)
		return
	speaking = maxf(0,speaking-delta)
	if speaking == 0:
		meter.subtitle = ""
	if plate == -1:
		meter.caption = "E    Print a Mission poster" if not site.city.has_meta(EDITION) else "E    Run another edition"
	elif plate == 3:
		meter.caption = "La Misión   /   Edition hung!    ·    E   Print again"
	elif pressing:
		meter.caption = "Pulling ink…"
	else:
		phase = fmod(phase+delta*(0.64+plate*0.12),2.0)
		missed = maxf(0,missed-delta)
		meter.pointer = pingpong(phase,1.0)
		meter.target = MARKS[plate]
		meter.ink = Color(COLORS[plate])
		meter.caption = "%d / 3    %s    ·    %s" % [plate+1,INKS[plate],
			"Missed — try again" if missed>0 else "E   when the tick is in the box"]
	meter.active = plate >= 0 and plate < 3 and not pressing
	meter.queue_redraw()


func _coach(line: String) -> void:
	if not meter.visible:
		return
	speaking = guide.say(line)
	meter.subtitle = "Lidia: " + line


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or not _at_press():
		return
	get_viewport().set_input_as_handled()
	if pressing or missed > 0:
		return
	if plate == -1 or plate == 3:
		coached = false
		if speaking == 0:
			_coach(Dialogue.LIDIA_AGAIN if site.city.has_meta(EDITION) else Dialogue.LIDIA_START)
		plate = 0
		meter.pointer = 0
		phase = 0
		missed = 0
		_show_plate(0)
	elif absf(meter.pointer-MARKS[plate]) > Meter.HALF_WIDTH:
		if not coached and speaking == 0:
			_coach(Dialogue.LIDIA_MISS)
			coached = true
		missed = 0.28
		phase = 0
	else:
		pressing = true
		pull.pitch_scale = 1.0+plate*0.04
		if DisplayServer.get_name() != "headless":
			pull.play()
		var stroke := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		stroke.tween_property(blade,"position:z",1.17,0.42)
		stroke.tween_callback(_transfer)
		stroke.tween_property(blade,"position:z",0.39,0.18)
		stroke.tween_callback(func(): pressing = false)


func _transfer() -> void:
	plate += 1
	phase = 0
	missed = 0
	_show_plate(plate)
	if plate == 3:
		_coach(Dialogue.LIDIA_REPRINT if site.city.has_meta(EDITION) else Dialogue.LIDIA_HUNG)
		site.city.set_meta(EDITION,true)
		edition.show()


class Meter extends Control:
	const FONT := preload("res://assets/fonts/roboto/Roboto-Black.ttf")
	const HALF_WIDTH := 0.12
	var active := false
	var caption := ""
	var subtitle := ""
	var pointer := 0.0
	var target := 0.0
	var ink := Color.WHITE

	func _draw() -> void:
		if not subtitle.is_empty():
			draw_rect(Rect2(-360,-55,720,51),Color("102c34f5"))
			draw_string(FONT,Vector2(-350,-21),subtitle,HORIZONTAL_ALIGNMENT_CENTER,700,24,Color.WHITE)
		draw_rect(Rect2(-328,0,656,110 if active else 58),Color("102c34f5"))
		draw_string(FONT,Vector2(-320,38),caption,HORIZONTAL_ALIGNMENT_CENTER,640,26,Color("ffecc4"))
		if active:
			draw_rect(Rect2(-296,60,592,31),Color("ffecc4"))
			for i in 41:
				var x := (i/40.0-0.5)*592
				draw_line(Vector2(x,60),Vector2(x,73 if i%5 else 81),Color("846449"),2)
			draw_rect(Rect2((target-0.5-HALF_WIDTH)*592,60,HALF_WIDTH*1184,31),ink)
			draw_rect(Rect2((target-0.5-HALF_WIDTH)*592,59,HALF_WIDTH*1184,33),Color.BLACK,false,3)
			draw_rect(Rect2((pointer-0.5)*592-6,51,12,49),Color.BLACK)
			draw_rect(Rect2((pointer-0.5)*592-3,53,6,45),Color.WHITE)
