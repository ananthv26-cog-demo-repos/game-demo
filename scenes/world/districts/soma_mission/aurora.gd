extends "site.gd"
## North sidewalk of 16th, east of the station plaza. Keep the surveyed shell,
## loft windows and the two recessed entries of lot 201006.0001293.

const OAK := "wood_table_001"
const CREAM := "ffe4b1"
const CHILE := "ad3022"
const JADE := "146052"
const MURAL := Rect2(0,768,768,1280)
const BLADE := Rect2(768,768,320,1280)
const GIG := Rect2(1088,768,480,720)
const MENU := Rect2(1568,768,480,720)


func _ready() -> void:
	_bakery(ground(13.6,0))
	_records(ground(21.6,0))
	_florist(ground(33.15,0.53))
	_curb()
	trim.finish()


func _fascia(p: Vector3, width: float, row: int, paint: String) -> void:
	trim.part(STEEL,p,Vector3(width,0.94,0.16),paint)
	poster("rotulos",p+Vector3.BACK*0.085,width-0.1,0.83,0.46,Vector3.ZERO,self,Rect2(0,row*256,2048,256))
	for y in [-0.46,0.46]:
		trim.part(STEEL,p+Vector3(0,y,0.08),Vector3(width+0.08,0.045,0.09),CREAM)


func _bakery(p: Vector3) -> void:
	# A painted pier wraps the two western loft bays, clear of the parapet.
	trim.part(STONE,p+Vector3(-1.28,7.13,0.09),Vector3(5.18,6.78,0.22),JADE)
	poster("rotulos",p+Vector3(-1.28,7.13,0.207),5.12,6.71,0.08,Vector3.ZERO,self,MURAL)
	for x in [-3.92,1.36,3.9]:
		trim.part(STONE,p+Vector3(x,7.13,0.18),Vector3(0.16,6.82,0.22),CREAM)
	for y in [3.82,10.53,10.81]:
		trim.part(STONE,p+Vector3(0,y,0.21),Vector3(8.04,0.19,0.56),CHILE)
	for y in [4.35,7.52]:
		trim.part(STEEL,p+Vector3(-3.48,y,0.94),Vector3(0.09,0.13,1.85),INK)
	trim.part(STEEL,p+Vector3(-3.48,5.93,1.44),Vector3(0.26,4.0,1.06),CHILE)
	for side in [-1,1]:
		poster("rotulos",p+Vector3(-3.48+side*0.134,5.93,1.44),1,3.94,1.7,Vector3(0,side*PI/2,0),self,BLADE)
	_fascia(p+Vector3(0,3.28,0.29),7.66,0,CHILE)
	# A glass pastry case in front of the old roll-down grille.
	var bay := p+Vector3(0.54,0,0.19)
	trim.part(OAK,bay+Vector3(0,1.33,0),Vector3(6.1,2.82,0.12),"563130")
	trim.part(STONE,bay+Vector3(0,0.22,0.42),Vector3(6.1,0.75,0.86),JADE)
	trim.part("glass",bay+Vector3(0,1.59,0.83),Vector3(6.08,2,1),"ffffff","quad")
	trim.block(bay+Vector3(0,1.26,0.39),Vector3(6.14,2.8,0.94))
	for i in 5:
		trim.part(OAK,bay+Vector3(-3.02+i*1.51,1.53,0.84),Vector3(0.085,2.1,0.1),CREAM)
	for end in [-3.05,3.05]:
		trim.part(OAK,bay+Vector3(end,1.5,0.41),Vector3(0.11,2.13,0.86),CHILE)
	for row in 3:
		var shelf := bay+Vector3(0,0.64+row*0.42,0.52)
		trim.part(OAK,shelf,Vector3(6,0.062,0.58),"d98641")
		trim.part(LIGHT,shelf+Vector3(0,-0.04,0.16),Vector3(5.89,0.018,0.025),"ffb25e")
		for j in 16:
			if j+row in [3,4,13]:
				continue
			var loaf := shelf+Vector3((j-7.5)*0.37,0.1,0.04*sin(j))
			var crust: String = ["e39142","ffe1a4","c97632"][row]
			trim.part(STONE,loaf,Vector3(0.32,0.14,0.26),crust,"oval")
			for dx in [-0.06,0,0.06]:
				trim.part(STONE,loaf+Vector3(dx,0.052,0.021),Vector3(0.034,0.04,0.15),
					CREAM,"oval",Vector3(0.25,-0.32,0))
	for j in 23:
		var tint: String = CHILE if j%2 else CREAM
		var edge := p+Vector3((j-11)*0.33,2.68,0.96)
		trim.part("fabric_leather_02",edge,Vector3(0.33,0.055,1.73),tint,"box",Vector3(0.23,0,0))
		trim.part("fabric_leather_02",edge+Vector3(0,-0.29,0.83),Vector3(0.33,0.21,0.04),tint)
	for x in [-3.59,3.59]:
		trim.part(STEEL,p+Vector3(x,2.35,1),Vector3(0.045,0.045,1.7),INK,"round",Vector3(1.38,0,0))
	lamp(p+Vector3(0.4,2,1.42),"ffddad",5,1.55)
	var board := ground(11.6,1.95)+Vector3.UP*0.55
	for side in [-1,1]:
		var face := board+Vector3(0,0,0.16*side)
		var tilt := Vector3(-0.28*side,0,0)
		trim.part(OAK,face,Vector3(0.72,1.17,0.06),CREAM,"box",tilt)
		if side == 1:
			poster("rotulos",face+Vector3.BACK*0.04,0.64,1.02,0.18,tilt,self,MENU)
	trim.block(board,Vector3(0.72,1.1,0.53))
	person(["Nela","baker","steady",6,"Last tray of conchas before we close.","I saved two for the band."],
		ground(10.47,1.36),Vector3.ZERO,self,-2.7)
	person(["Rafa","neighbor","steady",3,"My dad used to bake here.","The oven's older than I am."],
		ground(12.86,1.8),Vector3(3.32,0,0),self,0.12)


func _records(p: Vector3) -> void:
	_fascia(p+Vector3(0,3.1,1.04),7.26,1,INK)
	for x in [-3.5,3.5]:
		trim.part(STEEL,p+Vector3(x,3.46,0.51),Vector3(0.09,0.12,1.06),INK)
	trim.part(LIGHT,p+Vector3(0,2.63,1.02),Vector3(7.22,0.031,0.08),"59ffed")
	lamp(p+Vector3(-1,2.33,1.12),"7affec",4,1.8)
	# Narrow balcony with a return at each end and a planter at the rail.
	for y in [4.03,7.48]:
		var deck := p+Vector3(0,y,0.62)
		trim.solid(STEEL,deck,Vector3(5.5,0.12,1.24),INK)
		for i in 26:
			trim.part(STEEL,deck+Vector3(-2.7+i*0.216,0.51,0.57),Vector3(0.032,1,0.032),INK)
		for h in [0.14,1]:
			trim.part(STEEL,deck+Vector3(0,h,0.57),Vector3(5.47,0.056,0.06),INK)
			for side in [-2.7,2.7]:
				trim.part(STEEL,deck+Vector3(side,h,0),Vector3(0.04,0.06,1.15),INK)
		prop("coastal_pocket_planter",deck+Vector3(1.6 if y>5 else -1.6,0.06,0),0.68)
	var bin := ground(20.2,1.14)
	trim.solid("wood_floor",bin+Vector3.UP*0.41,Vector3(2.5,0.88,0.65),"cf9f75")
	for x in [-1.22,0,1.22]:
		trim.part(STEEL,bin+Vector3(x,0.43,0.33),Vector3(0.052,0.85,0.025),INK)
	for j in 6:
		var crate := bin+Vector3((j-2.5)*0.405,0.86,0)
		for i in 8:
			trim.part("fabric_leather_02",crate+Vector3(0,0.1+i*0.009,0.21-i*0.06),
				Vector3(0.36,0.35,0.045),[INK,CREAM,CHILE,JADE][(i+j)%4])
		poster("rotulos",crate+Vector3(0,0.1,0.237),0.35,0.35,0.22,Vector3.ZERO,self,
			Rect2(1088+480*(j%2),1488,480,560))
	trim.part(OAK,bin+Vector3(0,0.91,0.31),Vector3(2.48,0.16,0.04),"ce8743")
	poster("rotulos",p+Vector3(1.5,1.72,0.17),0.86,1.29,0.17,Vector3.ZERO,self,GIG)
	person(["Isa","collector","steady",7,"Looking for Luna's first pressing.","They still play it upstairs."],
		ground(20.5,2.12),Vector3.ZERO,self,0.26)


func _florist(p: Vector3) -> void:
	_fascia(p+Vector3(0,3.08,1.05),9.61,2,JADE)
	for x in [-4.62,0,4.62]:
		trim.part(STEEL,p+Vector3(x,3.45,0.55),Vector3(0.09,0.12,1.1),JADE)
	for x in [31.0,33.1,36.8]:
		var stand := ground(x,1.52)
		trim.solid(OAK,stand+Vector3.UP*0.22,Vector3(1.58,0.52,0.69),JADE)
		for i in 4:
			var pot := stand+Vector3((i-1.5)*0.37,0.68,0)
			trim.part(STEEL,pot,Vector3(0.36,0.42,0.36),"b9b9ab","pot")
			for k in 7:
				var tip := Vector3(0.17,0,0).rotated(Vector3.UP,k*2.4)
				var stem := Vector3.UP*(0.38+0.15*sin(i+k+x))+tip
				trim.part(STONE,pot+stem*0.5,Vector3(0.014,stem.length(),0.014),"43752a","box",
					Quaternion(Vector3.UP,stem.normalized()).get_euler())
				trim.part(STONE,pot+stem*0.74+tip*0.3,Vector3(0.084,0.024,0.22),
					"649635","oval",Vector3(-0.54,k*2.4+PI/2,0))
				var color: String = ["ffbe22","ff493a","fd739b",CREAM][i]
				trim.part(STONE,pot+stem,Vector3(0.059,0.067,0.059),"8a4517","oval")
				for petal in 6:
					var angle := petal*TAU/6
					var offset := Vector3(0,0,0.045).rotated(Vector3.UP,angle)
					trim.part("fabric_leather_02",pot+stem+offset,Vector3(0.052,0.038,0.09),
						color,"oval",Vector3(-0.47,angle,0))
	lamp(p+Vector3(0,2.38,1.16),"ffda93",5,2.1)
	person(["Mari","florist","steady",8,"Those are for the show at Luna.","Rafa's bringing the bread."],
		ground(34.96,1.77),Vector3.ZERO,self,2.5)


func _curb() -> void:
	# The streamed walking line is at z=3.8, the westbound parking line at 7.5.
	for x in range(10,46,2):
		var start := ground(x,5.94)
		var end := ground(x+2,5.94)
		var rot := Vector3(0,0,atan2(end.y-start.y,2))
		var mid := (start+end)*0.5
		trim.part(STONE,mid,Vector3(1.986,0.12,0.27),"d9cbb2" if x>14 else CHILE,"box",rot)
		trim.block(mid,Vector3(2,0.12,0.27),rot)
	prop("neighborhood_newsrack",ground(12.3,5.26),1.0,PI)
	prop("curbside_bike_dock",ground(14.6,5.35),1.08)
	prop("curbside_bike_dock",ground(15.78,5.35),1.08)
	prop("bay_transit_bench",ground(23.7,5.28),1,PI)
	prop("coastal_wayfinder_lamp",ground(26.7,5.25),1,PI/2)
	prop("three_stream_recycling_station",ground(35.4,5.25),1,PI)
	prop("curbside_ev_charger",ground(41.1,5.24),1)
	var trees := preload("res://scenes/props/street_tree.gd").new()
	var profiles := {17.8: &"Compact", 30.4: &"Vase", 43.8: &"Windswept"}
	for x in profiles:
		var tree := trees.create(profiles[x])
		tree.position = ground(x,5.32)
		tree.rotation.y = x
		tree.scale *= 0.89 if x < 20 else 1.18
		add_child(tree)
		trim.block(tree.position+Vector3.UP*1.35,Vector3(0.41,2.76,0.41))
		trim.part(STEEL,tree.position,Vector3(1,0.08,1),INK,"round")
