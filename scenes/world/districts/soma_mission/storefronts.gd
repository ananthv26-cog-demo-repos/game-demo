extends RefCounted

const Site := preload("site.gd")
const Fitout := preload("res://scenes/interiors/fitout.gd")
const Luz := preload("luz.gd")
const METAL := Fitout.METAL
const LIGHT := Fitout.LIGHT
const DARK := "17323b"
const ENAMEL := "28736d"
const COPPER := "e69152"
const MINT := "61ffda"
const FACE := Vector3(PI/2,0,0)

var site: Site
var trim: Fitout


class Mechanic extends Site.Resident:
	var drone: Luz
	var subtitle := Label.new()
	var panel := PanelContainer.new()

	func _ready() -> void:
		super._ready()
		add_to_group(&"counter_staff")
		var layer := CanvasLayer.new()
		add_child(layer)
		layer.add_child(panel)
		panel.theme = preload("res://themes/sf_cyberpunk_theme.tres")
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(subtitle)
		subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		subtitle.add_theme_font_size_override("font_size",30)
		panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		panel.offset_top -= 175
		panel.offset_bottom -= 175
		panel.hide()

	func prompt(active: bool) -> void:
		super.prompt(active)
		if state == State.ROUTINE:
			_caption.hide()
			subtitle.text = _caption.text
			panel.visible = active

	func _say(mode: State, line: String, seconds: float) -> void:
		super._say(mode,line,seconds)
		panel.visible = mode == State.TALK
		if panel.visible:
			_caption.hide()
			subtitle.text = _caption.text

	func can_talk(player: Node3D) -> bool:
		return super.can_talk(player) and get_parent()._on_foot(player)

	func interact(player: Node3D) -> String:
		var test_flight: bool = memory.get(player.get_instance_id()) == "met" and state != State.RECOVER
		var line := super.interact(player)
		if test_flight and not line.is_empty():
			if drone.is_physics_processing():
				line = "Luz is out on a run. She'll be back soon."
				_say(State.TALK,line,2.6)
				return line
			drone.launch()
		return line


func build(block: Site) -> void:
	site = block
	trim = site.trim
	_photo_studio()
	_corner_ramp()
	_workshop()
	_bench()
	_tools()
	var mechanic := Mechanic.new()
	mechanic.drone = Luz.new()
	site.add_child(mechanic.drone)
	site.person(["Teo","mechanic","steady",7,"Dad fixed radios. I fix drones. E to test Luz?",
		"Follow Luz to the climb. Get a grip suit at Headlands."],Vector3(14.06,0,-1.28),Vector3.ZERO,site,PI,mechanic)


func _corner_ramp() -> void:
	# Continue the last slab's crossfall while easing its exposed edge into Mission.
	var drop := maxf(0.04,-site.ground(17,4).y+0.08)
	var slope := Basis(Vector3.RIGHT,atan(drop/4))
	var fall := maxf(0.04,-site.ground(19.6,0).y+0.08)
	var ramp := slope * Basis(Vector3.BACK,-atan(fall/1.6))
	var size := Vector3(Vector2(1.6,fall).length(),0.22,Vector2(4,drop).length())
	var center := Vector3(18,-drop/2,2) + ramp*Vector3(size.x/2,-0.11,0)
	trim.part(Fitout.STONE,center,size,"dedace","box",ramp.get_euler())
	trim.block(center,size,ramp.get_euler())


func _photo_studio() -> void:
	trim.part(Fitout.WALNUT,Vector3(-27.5,3.24,0.13),Vector3(2.83,0.85,0.25))
	site.poster("foto_iris",Vector3(-27.5,3.24,0.26),2.73,0.72,0.23)
	trim.part(METAL,Vector3(-27.5,2.77,0.24),Vector3(2.84,0.11,0.56),DARK)
	trim.part(LIGHT,Vector3(-27.5,2.7,0.43),Vector3(1.27,0.03,0.056),"ffcc89")
	site.lamp(Vector3(-27.5,2.47,0.87),"ffd9a7",3.9,2.3)
	trim.solid(METAL,Vector3(-27.5,1.38,0.055),Vector3(2.72,2.84,0.11),"9b8a7d")
	for i in 29:
		trim.part(METAL,Vector3(-27.5,0.09+i*0.095,0.12),Vector3(2.72,0.028,0.038),"baaa95")
	for x in [-28.86,-26.14]:
		trim.part(METAL,Vector3(x,1.41,0.1),Vector3(0.12,2.86,0.17),"51312c")
	for x in [-28.25,-26.75]:
		trim.part(METAL,Vector3(x,0.29,0.15),Vector3(0.25,0.08,0.075),DARK)
		trim.part(METAL,Vector3(x,0.29,0.19),Vector3(0.16,0.036,0.02),"b2af9c")
	trim.part(METAL,Vector3(-27.5,0.07,0.14),Vector3(2.78,0.14,0.11),"53392c")
	trim.part(METAL,Vector3(-27.5,0.2,0.18),Vector3(0.09,0.35,0.06),DARK)
	trim.part(METAL,Vector3(-27.5,0.23,0.24),Vector3(0.11,0.13,0.06),COPPER)
	var tilt := Vector3(0,0,0.055)
	site.poster("iris_notice",Vector3(-27.8,1.54,0.15),0.64,0.84,0.23,tilt)
	for side in [-1,1]:
		trim.part(Fitout.STONE,Vector3(-27.82+side*0.27,1.94+side*0.015,0.153),
			Vector3(0.17,0.044,0.004),"dca36a","box",Vector3(0,0,-side*0.51))


func _workshop() -> void:
	# Cut back the original solid lot just far enough for a street-facing service hatch.
	trim.solid(Fitout.STONE,Vector3(14.5,1,-5.9),Vector3(5,6,6.2),"b96543")
	trim.solid(Fitout.STONE,Vector3(14.5,-0.3,-1.4),Vector3(5,0.6,2.8),DARK)
	trim.solid(Fitout.STONE,Vector3(14.5,3.14,-1.4),Vector3(5,1.72,2.8),"d98e52")
	for x in [12.12,16.88]:
		trim.solid(Fitout.STONE,Vector3(x,1,-1.4),Vector3(0.24,6,2.8),"c26949")
		trim.part(METAL,Vector3(x,1.33,0.11),Vector3(0.23,2.68,0.16),ENAMEL)
		trim.part(METAL,Vector3(x,1.34,0.2),Vector3(0.033,2.68,0.025),COPPER)
	site.poster("radio_luz",Vector3(14.5,3.18,0.024),4.76,1.23,0.28)
	trim.part(METAL,Vector3(14.5,2.48,0.28),Vector3(4.75,0.64,0.65),DARK)
	site.poster("chispa",Vector3(14.5,2.48,0.614),4.36,0.59,1.52)
	trim.part(LIGHT,Vector3(14.5,2.15,0.53),Vector3(4.53,0.027,0.04),MINT)
	for y in [2.54,3.35]:
		trim.part(METAL,Vector3(16.77,y,0.58),Vector3(0.08,0.078,1.21),DARK)
	trim.part(METAL,Vector3(16.77,2.95,1.34),Vector3(0.145,1.18,0.9),ENAMEL)
	for side in [-1,1]:
		site.poster("repair_blade",Vector3(16.77+side*0.076,2.95,1.34),0.84,1.12,1.7,Vector3(0,side*PI/2,0))
	trim.solid(Fitout.WALNUT,Vector3(14.5,0.45,-0.34),Vector3(4.54,0.9,0.76))
	site.poster("chispa_tile",Vector3(14.5,0.48,0.05),4.54,0.71,0.13)
	trim.part(METAL,Vector3(14.5,0.08,0.065),Vector3(4.56,0.14,0.065),DARK)
	trim.part(METAL,Vector3(14.5,0.87,0.07),Vector3(4.56,0.06,0.07),COPPER)
	trim.solid(Fitout.WALNUT,Vector3(14.5,0.95,-0.31),Vector3(4.62,0.1,0.94))
	trim.part(LIGHT,Vector3(14.5,0.89,0.13),Vector3(4.49,0.015,0.022),"ffb864")
	site.lamp(Vector3(14.78,1.97,-0.16),"ffcf96",3.4,1.45)
	site.lamp(Vector3(15.55,2.3,1.14),MINT,3.9,1.6)


func _bench() -> void:
	trim.part(METAL,Vector3(14.5,1.23,-2.74),Vector3(4.52,2.1,0.09),DARK)
	trim.solid(Fitout.WALNUT,Vector3(14.5,0.49,-2.42),Vector3(4.52,0.98,0.72))
	for x in [12.65,13.53,15.55,16.35]:
		for row in 4:
			var y := 1.1+row*0.23
			trim.part(METAL,Vector3(x,y-0.11,-2.44),Vector3(0.83,0.025,0.5),DARK)
			for col in 3:
				if (int(x)+row+col)%7 == 0:
					continue
				var p := Vector3(x+(col-1)*0.258,y,-2.46+0.028*sin(x+col*row))
				var color: String = [ENAMEL,"d25d28","cdad79","53646b"][(int(x)+row*3+col)%4]
				trim.part(Fitout.STONE,p,Vector3(0.24,0.184,0.42),color)
				trim.part(Fitout.STONE,p+Vector3(0,0.04,0.214),Vector3(0.14,0.046,0.008))
				trim.part(METAL,p+Vector3(0,-0.027,0.222),Vector3(0.11,0.026,0.03),DARK)
	trim.part(METAL,Vector3(14.54,1.57,-2.59),Vector3(1.12,0.72,0.26),"606762")
	site.poster("luz_scope",Vector3(14.54,1.57,-2.45),1.04,0.65,1.1)
	for x in [13,16]:
		trim.part(METAL,Vector3(x,2.23,-1.92),Vector3(1.15,0.11,0.2),DARK)
		trim.part(LIGHT,Vector3(x,2.16,-1.92),Vector3(1.08,0.04,0.14),"ffdfaa")
	site.lamp(Vector3(13.34,1.82,-1.9),"ffd098",2.9,1.55)
	trim.part(METAL,Vector3(15.24,1.03,-0.29),Vector3(0.89,0.06,0.59),DARK)
	trim.part(LIGHT,Vector3(15.24,1.035,0.01),Vector3(0.64,0.015,0.01),MINT)
	trim.part(Fitout.WALNUT,Vector3(12.89,1.23,-0.29),Vector3(0.8,0.46,0.32))
	site.poster("luz_dial",Vector3(12.89,1.23,-0.124),0.75,0.38,0.24)
	for x in [13.04,13.18]:
		trim.part(METAL,Vector3(x,1.12,-0.1),Vector3(0.085,0.065,0.085),COPPER,"round",FACE)
	trim.part(METAL,Vector3(12.75,1.68,-0.39),Vector3(0.013,0.51,0.013),"cec4af","round",Vector3(0,0,0.37))


func _tools() -> void:
	trim.part(Fitout.HIDE,Vector3(14.05,1.006,-0.27),Vector3(1.02,0.012,0.59),DARK)
	site.poster("luz_mat",Vector3(14.05,1.014,-0.27),1.0,0.56,0.15,-FACE)
	for i in 3:
		var p := Vector3(14.39+i*0.053,1.035,-0.14-i*0.05)
		trim.part(Fitout.STONE,p,Vector3(0.033,0.11,0.033),"f98035" if i==0 else DARK,"round",FACE)
		trim.part(METAL,p+Vector3.FORWARD*0.11,Vector3(0.009,0.11,0.009),"f7dcc6","round",FACE)
	for i in 4:
		var x := 16.16+i*0.15
		for y in [1.025,1.217]:
			trim.part(METAL,Vector3(x,y,-0.24),Vector3(0.14,0.032,0.14),DARK,"round")
		trim.part(METAL,Vector3(x,1.12,-0.24),Vector3(0.119,0.169,0.119),[COPPER,"bd4023",ENAMEL,"e7cc94"][i],"round")
	# Coiled leads on hooks against the end wall.
	for i in 3:
		var hook := Vector3(16.64,1.92,-0.46-i*0.48)
		trim.part(METAL,hook,Vector3(0.25,0.026,0.026),"ccb99f")
		var radius := 0.22+i*0.052
		for j in 24:
			var a := TAU*j/24
			var p := hook+Vector3(0,radius*(cos(a)-1),0.147*sin(a))
			var angle := atan2(radius*sin(a),0.147*cos(a))
			trim.part(Fitout.HIDE,p,Vector3(0.054,0.031,0.086),[DARK,COPPER,ENAMEL][i],"box",Vector3(angle,0,0))
