extends "site.gd"
## A textile warehouse retrofitted with banks of salvaged sleeper cars.
const Kit := preload("spool_kit.gd")
const MINT := "48ffea"
const RUST := "cf5832"
var kit := Kit.new()
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	position.y += 0.43
	rng.seed = 2084
	sidewalk(-16,16,4)
	_shell()
	_bank(Vector3.ZERO,0,[5,7,7,4,6,10,9,8],true)
	_bank(Vector3(0,0,-54),PI,[6,6,5,4,5,7,7,4])
	_bank(Vector3(-16,0,-27),-PI/2,[5,4,4,6,7,5,4,5,6,6,7])
	_bank(Vector3(16,0,-27),PI/2,[8,8,6,5,5,4,7,7,4,5,6])
	_signs()
	for s in [-1,1]:
		lamp(Vector3(s*5.7,5.55,-15.5),"ffdba2",7,6)
		lamp(Vector3(s*2.12,2.4,-22.3),"99e9ff",3.8,2.2)
		lamp(Vector3(s*3.2,2.7,-21),"ffa567",6,2.1)
		lamp(Vector3(s*5.4,2.8,-8),"ff9c54",7,2.1)
	lamp(Vector3(0,5.8,-7),"92fff4",10,7)
	lamp(Vector3(0,4.9,-18),"76bbff",9,5)
	for z in [-11.5,-19.5]:
		lamp(Vector3(0,6.1,z),"ffcd8a",7.5,6)
	lamp(Vector3(0,3,-3),"a1d9ff",6,4).shadow_enabled = true
	kit.finish(self,520)
	city.clock.minute_changed.connect(_lighting)
	_lighting(city.clock.weekday,city.clock.minute)
	trim.finish()
	var hall := preload("res://scenes/interiors/soma_mission_spool.tscn").instantiate()
	add_child(hall)
	for s in [-1,1]:
		poster("spool_k%d" % int(s>0),Vector3(s*7.2,hall.DECK+2.54,-15.5),2.16,0.675,1.2,Vector3(0,-s*PI/2,0),hall)
	person(["Tess","tenant","steady",2,"They cut the looms out to put the stairs in. Still feel the floor shake.",
		"Kitchen two's got hot water today."],Vector3(-3.2,0,-5),Vector3(0,0,-6),hall)
	person(["Nico","tenant","wary",4,"Keep the bridge clear. We pass soup across at six.",
		"One burner for thirty doors. You learn to share."],Vector3(6.42,3.4,-12.7),Vector3(0,0,-3.7),hall,PI/2)


func _lighting(_day: int, _minute: int) -> void:
	kit.finish_material.set_shader_parameter("night",city.clock.night_fraction())


func _shell() -> void:
	# Preserve the old brick loading bays around a 16 m wide open mill hall.
	for s in [-1,1]:
		trim.solid("spool_brick",Vector3(s*12,2.45,-27),Vector3(8,8.9,54),"ffffff")
		trim.solid("spool_brick",Vector3(s*5.5,2.45,-0.21),Vector3(5,8.9,0.42),"ffffff")
	trim.solid("spool_brick",Vector3(0,2.45,-39.5),Vector3(16,8.9,29),"ffffff")
	trim.solid(STEEL,Vector3(0,5.45,-0.21),Vector3(6,2.9,0.42),INK)
	trim.solid(STEEL,Vector3(0,7.45,-27),Vector3(32,1.1,54),"5f7b83")
	trim.solid(STONE,Vector3(0,11.9,-27),Vector3(25,7.8,47),"6e7682")
	for s in [-1,1]:
		trim.solid(STEEL,Vector3(s*7,19,-25),Vector3(7,6.4,39),INK)
		for z in [-7,-21,-36,-43]:
			var h := rng.randf_range(7,15)
			var p := Vector3(s*8,22.2+h/2,z)
			trim.solid(STEEL,p,Vector3(2.25,h,2.25),INK)
			trim.part(LIGHT,p+Vector3.UP*h/2,Vector3(2.3,0.12,2.3),"ff3525")
			for dx in [-1,1]:
				trim.part(STEEL,p+Vector3(dx,0,1.2),Vector3(0.45,h,0.45),RUST,"round")
	if Fitout.materials.has("spool_brick"):
		return
	var brick := ORMMaterial3D.new()
	brick.uv1_triplanar = true
	brick.uv1_world_triplanar = true
	brick.uv1_scale *= 0.46
	brick.albedo_texture = preload("res://assets/textures/factory_brick/diff.jpg")
	brick.normal_enabled = true
	brick.normal_texture = preload("res://assets/textures/factory_brick/nor_gl.jpg")
	brick.orm_texture = preload("res://assets/textures/factory_brick/arm.jpg")
	Fitout.materials["spool_brick"] = brick


func _bank(origin: Vector3, yaw: float, floors: Array, entrance := false) -> void:
	var frame := Basis(Vector3.UP,yaw)
	var width := floors.size()*4
	var beam := origin + Vector3.UP*5.64
	for offset in [-0.31,0.31]:
		lamp(beam+frame.x*width*offset+frame.z*4.5+Vector3.UP*5,
			"47bcff" if offset<0 else "ff8445",14,10)
	for j in 5:
		trim.part(STEEL,beam+Vector3.UP*(0.4+j*0.18)+frame.z*0.18,Vector3(width,0.09,0.5),RUST,"box",Vector3(0,yaw,0))
	kit.place("Flex",beam+frame.z*3.06+Vector3.UP*4,yaw)
	kit.place("Wash0",beam+frame.z*3.06+Vector3.UP*9,yaw)
	for x in [-5,5]:
		trim.part(STEEL,beam+frame.x*x+frame.z*3.06+Vector3.UP*5,Vector3(0.13,10,0.13),INK,"round")
		for y in [0,9]:
			trim.part(STEEL,beam+frame.x*x+frame.z*1.53+Vector3.UP*y,Vector3(0.13,0.13,3.16),RUST,"box",Vector3(0,yaw,0))
	trim.part(STEEL,beam,Vector3(width,0.42,1.84),INK,"box",Vector3(0,yaw,0))
	trim.part(LIGHT,beam+frame.z*0.94,Vector3(width,0.064,0.06),MINT,"box",Vector3(0,yaw,0))
	for i in floors.size():
		var x := 4*i - width*0.5 + 2
		var foot := origin + frame.x*x
		if not entrance or absf(x)>3:
			kit.place("Bay%d" % (i%2),foot,yaw)
			trim.block(foot+frame.z*0.14+Vector3.UP*2.35,Vector3(3.6,4.7,0.38),Vector3(0,yaw,0))
		var lean := rng.randf_range(-0.16,0.16)
		for row in floors[i]:
			var extension := rng.randf_range(-0.24,2.28)
			var angle := yaw + lean * (1 if row%3 else -1)
			var p: Vector3 = foot + frame.z*extension + Vector3.UP*(8.02+row*2.88)
			kit.place("Pod%d" % rng.randi_range(0,7),p,angle)
			trim.block(p+Basis(Vector3.UP,angle)*Vector3(0,1.4,-2),Vector3(3.74,2.8,4.6),Vector3(0,angle,0))
		var h: float = floors[i]*2.88
		trim.solid(STEEL,foot-frame.z*3.7+Vector3.UP*(8+h/2),Vector3(1.8,h,1.8),INK)
		if i%3 == 1:
			var pipe := foot + frame.x*2 + frame.z*0.94
			h = minf(h,floors[mini(i+1,floors.size()-1)]*2.88)
			trim.part(STEEL,pipe+Vector3.UP*(8+h/2),Vector3(0.19,h,0.19),RUST,"round")
			trim.part(LIGHT,pipe+Vector3.UP*(8+h/2)+frame.z*0.12,Vector3(0.055,h,0.055),"ff6441","round")


func _signs() -> void:
	for s in [-1,1]:
		trim.part(STEEL,Vector3(s*2.96,1.98,0.09),Vector3(0.28,4.1,0.48),RUST)
		trim.part(LIGHT,Vector3(s*2.91,1.98,0.35),Vector3(0.087,4.1,0.05),MINT)
		lamp(Vector3(s*4,3,2.1),"ff803a" if s<0 else "92fff4",10,7)
		poster("spool_blade",Vector3(-4+s*0.2,11,3.56),2.2,13.2,2.5,Vector3(0,s*PI/2,0))
		kit.place("Flex",Vector3(s*8,5.3,1.03))
	trim.part(STEEL,Vector3(-4,11,3.56),Vector3(0.38,13.4,2.26),INK)
	for y in [5.65,11.8,16.9]:
		trim.part(STEEL,Vector3(-4,y,1.1),Vector3(0.28,0.29,3.7),RUST)
	poster("spool_door",Vector3(0,4.61,0.44),6.4,1.2,2.1)
	poster("spool_index",Vector3(3.63,1.54,0.1),1.02,1.53,1.3)
	prop("three_stream_recycling_station",Vector3(-6,-0.16,1.24),0.88)
	prop("neighborhood_newsrack",Vector3(10,-0.18,1.12),0.82)
