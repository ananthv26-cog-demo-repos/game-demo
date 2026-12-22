extends Node3D

const Fitout := preload("fitout.gd")
const METAL := Fitout.METAL
const LIGHT := Fitout.LIGHT
const DARK := "364754"
const RAIL := "ff9b33"
const DECK := 3.4
const FRONT := -11.5
const BACK := -19.5
var trim := Fitout.new(self)
var kit := preload("res://scenes/world/districts/soma_mission/spool_kit.gd").new()


func _ready() -> void:
	trim.solid(Fitout.STONE,Vector3(0,-0.65,-12.5),Vector3(16,1.3,25),"b8a393")
	_stair()
	for z in [FRONT,BACK]:
		trim.solid(METAL,Vector3(0,DECK-0.1,z),Vector3(8,0.2,2),"bfcad8")
		for side in [-1,1]:
			trim.part(LIGHT,Vector3(0,DECK+0.006,z+side*0.85),Vector3(8,0.01,0.027),"5df6de")
		_rail(Vector3(-4,DECK,z-1),Vector3(8,0,0))
		if z == FRONT:
			for s in [-1,1]:
				_rail(Vector3(s*1.2,DECK,z+1),Vector3(s*2.8,0,0))
		else:
			_rail(Vector3(-4,DECK,z+1),Vector3(8,0,0))
	for s in [-1,1]:
		_gallery(s)
	kit.place("UnitTags",Vector3.ZERO)
	_sleepers()
	_rigging()
	kit.finish(self,95)
	trim.finish()


func _stair() -> void:
	# One continuous walking plane under twenty salvaged treads.
	var slope := Vector3(0,DECK,-8)
	var angle := Vector3(atan(DECK/8),0,0)
	trim.block(Vector3(0,0,-2.5)+slope/2-Vector3.UP.rotated(Vector3.RIGHT,angle.x)*0.09,
		Vector3(2.4,0.18,slope.length()),angle)
	for i in 20:
		var p := Vector3(0,0,-2.5)+slope*((i+0.5)/20.0)
		trim.part(METAL,p-Vector3.UP*0.06,Vector3(2.39,0.12,0.41),"8795a1")
		trim.part(LIGHT,p+Vector3(0,-0.04,0.21),Vector3(2.22,0.021,0.018),"ffb451")
	for s in [-1,1]:
		_rail(Vector3(s*1.2,0,-2.5),slope)


func _rail(start: Vector3, span: Vector3) -> void:
	var across := span.x != 0
	var angle := Vector3(atan2(span.y,-span.z),0,0) if not across else Vector3.ZERO
	var size := Vector3(span.length(),1,0.082) if across else Vector3(0.082,1,span.length())
	var mid := start+span/2
	trim.block(mid+Vector3.UP*0.53,size,angle)
	for y in [0,0.5,1.03]:
		trim.part(METAL,mid+Vector3.UP*y,size*Vector3(1,0.086 if y else 0.24,1),
			RAIL if y else DARK,"box",angle)
	var count := ceili(span.length()/1.35)
	for i in count+1:
		trim.part(METAL,start+span*(float(i)/count)+Vector3.UP*0.48,Vector3(0.075,1.18,0.075),DARK)


func _gallery(s: int) -> void:
	var yaw := -s*PI/2
	var index := 0 if s<0 else 1
	trim.solid(Fitout.OAK,Vector3(s*6,DECK-0.1,-15.5),Vector3(4,0.2,14),"b89f89")
	for z in [-8.5,-22.5]:
		_rail(Vector3(s*4,DECK,z),Vector3(s*4,0,0))
	for ends in [[-8.5,-10.5],[-12.5,-18.5],[-20.5,-22.5]]:
		_rail(Vector3(s*4,DECK,ends[0]),Vector3(0,0,ends[1]-ends[0]))
	for i in 7:
		var z := -2-i*3.3
		trim.part(Fitout.STONE,Vector3(s*5.6,0.004,z),Vector3(0.08,0.008,2.87),RAIL)
		if (i+index)%3 != 0:
			trim.part(Fitout.OAK,Vector3(s*6.91,0.009,z-s*0.32),Vector3(0.82,0.018,1.51),
				["876954","36727b","75404c"][i%3])
		kit.place("Hatch%d" % ((i+index*3)%6),Vector3(s*8,0,z),yaw)
		_door_collision(s,0,z,101+i*2+index)
	for z in [-10.4,-20.6]:
		kit.place("Hatch%d" % (index + (2 if z<-15 else 4)),Vector3(s*8,DECK,z),yaw)
		_door_collision(s,DECK,z,(201 if z>-15 else 203)+index)
	kit.place("Kitchen%d" % index,Vector3(s*8,DECK,-15.5),yaw)
	trim.block(Vector3(s*4.2,DECK+0.57,-15.5),Vector3(0.6,1.14,3.46))
	trim.block(Vector3(s*7.57,DECK+0.49,-15.5),Vector3(0.86,0.98,5.32))
	trim.block(Vector3(s*7.7,DECK+2.36,-15.5),Vector3(0.6,1.14,5.31))
	var plate := Vector3(s*7.26,DECK+2.54,-15.5)
	trim.part(METAL,plate,Vector3(0.1,0.71,2.22),DARK)
	for i in 4:
		trim.part(Fitout.STONE,Vector3(s*5.45,0.006,-3-i*5.2),Vector3(2.44,0.012,0.025),"655546")
	for z in [-9,-15.5,-22]:
		trim.solid(METAL,Vector3(s*4.12,1.6,z),Vector3(0.19,3.2,0.19),DARK)
		trim.part(LIGHT,Vector3(s*5.4,3.16,z),Vector3(1.9,0.04,0.07),"ffcf8a")


func _door_collision(s: int, floor_y: float, z: float, unit: int) -> void:
	trim.block(Vector3(s*7.8,floor_y+1.48,z),Vector3(0.4,2.96,3.2))
	# UnitTags includes the possessions beside each hatch. Only block their footprints.
	var latch := Vector3(s*8,floor_y,z)
	match unit:
		101,111,202: # Shoes
			_belonging(latch,s,0.99,0.88,0.70,0.85 if unit == 111 else 0.56)
		103,110,201: # Parcels
			var boxes := 3 if unit == 201 else (1 if unit == 110 else 2)
			_belonging(latch,s,0.99,0.74,0.78,boxes*0.4)
		105,114: # Suitcase and board
			_belonging(latch,s,1.08,0.6,0.61,0.98)
			_belonging(latch,s,0.69,0.24,0.83,1.0)
		104:
			_belonging(latch,s,0.88,0.24,0.83,1.0)
		107,203,204: # Herb shelves and pot
			_belonging(latch,s,1.06,0.78,0.58,0.97)
			_belonging(latch,s,0.69,0.37,0.88,0.32)
		109,108: # Laundry
			_belonging(latch,s,0.99,0.61,0.80,0.61)
		102,112,113: # Tool chests
			_belonging(latch,s,1.0,0.86,0.64,0.72)


func _belonging(latch: Vector3, s: int, offset: float, width: float, depth: float, height: float) -> void:
	var front := 0.4 # Hatch face relative to the brickwork
	var center := latch + Vector3(-s*(depth+front)*0.5,height*0.5,s*offset)
	trim.block(center,Vector3(depth-front,height,width))


func _sleepers() -> void:
	for s in [-1,1]:
		var x: float = s*2.12
		kit.place("Bunk%d" % int(s>0),Vector3(x,0,-21.39))
		for dx in [-2.04,2.04]:
			trim.block(Vector3(x+dx,1.55,-23.19),Vector3(0.11,3.1,3.6))
		trim.block(Vector3(x-1.21,1.5,-23),Vector3(1.77,3,2.7))
		trim.block(Vector3(x+0.89,0.4,-24.37),Vector3(2.16,0.8,0.96))
		trim.block(Vector3(x+1,0.3,-23.4),Vector3(0.58,0.6,0.58))
		trim.block(Vector3(x,3.05,-23.19),Vector3(4.2,0.16,3.6))
		trim.part("art/kilim",Vector3(x+0.85,0.012,-22.44),Vector3(1.98,1.94,1),
			"ffffff","quad",Vector3(-PI/2,0,0))


func _rigging() -> void:
	for z in [-2,-8,-14,-20,-24]:
		trim.part(METAL,Vector3(0,6.48,z),Vector3(16,0.27,0.28),DARK)
		for i in 16:
			trim.part(METAL,Vector3(i-7.5,6.7,z),Vector3(1.2,0.09,0.08),RAIL,"box",Vector3(0,0,0.55*(-1 if i%2 else 1)))
	for x in [-3.2,3.2]:
		trim.part(LIGHT,Vector3(x,6.31,-13),Vector3(0.12,0.06,22),"67fff4")
		trim.part(METAL,Vector3(x+0.34,6.24,-13),Vector3(0.32,23,0.32),RAIL,"round",Vector3(PI/2,0,0))
	for i in 3:
		var z: int = [-5,-16,-22][i]
		for x in [-5,5]:
			trim.part(METAL,Vector3(x,6.29,z-0.48),Vector3(0.08,1.16,0.12),DARK)
			trim.part(METAL,Vector3(x,6.21,z-0.48),Vector3(0.09,0.12,1.18),DARK)
		kit.place("Wash%d" % i,Vector3(0,6.4,z))
		kit.place("Flex",Vector3(0,6.18,z-1))
