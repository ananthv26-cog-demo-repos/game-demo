extends Node3D

const Blocks := preload("blocks.gd")
const Fitout := preload("res://scenes/interiors/fitout.gd")
const Resident := preload("res://scripts/npc/resident.gd")
const Crowd := preload("res://scripts/npc/crowd.gd")
const TEXTURES := "res://assets/textures/soma_mission/"
const STEEL := "metal"
const STONE := "concrete"
const LIGHT := "diffuser"
const INK := "272738"

var trim := Fitout.new(self)
@onready var district := get_parent()
@onready var city: Node = district.world


func ground(x: float, z: float) -> Vector3:
	var p := to_global(Vector3(x,0,z))
	return Vector3(x,city.ground_height(Vector2(p.x,p.z))-global_position.y,z)


func building(x: float, front: float, width: float, depth: float, low: float, high: float, tint: Color) -> void:
	var shell := Blocks.new()
	var left := x - width/2
	var right := x + width/2
	shell.extrude(PackedVector2Array([Vector2(left,front-depth),Vector2(right,front-depth),
		Vector2(right,front),Vector2(left,front)]),low,high,tint)
	add_child(shell.shell(district.facade))
	trim.part(STEEL,Vector3(x,high-0.17,front-depth/2),Vector3(width+0.22,0.3,depth+0.22),INK)


func venue(kind: String, x: float, title := "") -> void:
	var door: Node3D = load("res://scenes/interiors/"+kind+".tscn").instantiate()
	if not title.is_empty():
		door.venue_name = title
	door.position.x = x
	add_child(door)
	trim.solid(STONE,Vector3(x,-0.59,-4.5),Vector3(10,0.8,9),INK)


func sidewalk(left: int, right: int, depth := 4.0) -> void:
	# Each slab meets the same indoor floor, grading down into the terrain at the curb.
	for x in range(left,right,2):
		var drop := maxf(0.04,-ground(x+1,depth).y+0.08)
		var rot := Vector3(atan(drop/depth),0,0)
		var size := Vector3(2,0.22,Vector2(depth,drop).length())
		var p := Vector3(x+1,-drop*0.5,depth/2) - Vector3.UP.rotated(Vector3.RIGHT,rot.x)*0.11
		trim.part(STONE,p,size,"dedace","box",rot)
		trim.block(p,size)
		trim.solids.get_child(-1).rotation = rot


func poster(id: String, p: Vector3, width: float, height: float, glow: float,
		angles := Vector3.ZERO, parent: Node3D = self, region := Rect2()) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(TEXTURES+id+".jpg")
	if region.has_area():
		var size := mat.albedo_texture.get_size()
		var crop := region.grow(-6)
		mat.uv1_offset = Vector3(crop.position.x / size.x, crop.position.y / size.y, 0)
		mat.uv1_scale = Vector3(crop.size.x / size.x, crop.size.y / size.y, 1)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.normal_enabled = true
	mat.normal_texture = preload("res://assets/textures/concrete/nor_gl.png")
	mat.normal_scale = 0.38
	mat.roughness_texture = preload("res://assets/textures/concrete/rough.jpg")
	mat.metallic_texture = preload("res://assets/textures/interiors/dielectric.png")
	mat.emission_enabled = true
	mat.emission_texture = mat.albedo_texture
	mat.emission_energy_multiplier = glow
	var sheet := MeshInstance3D.new()
	sheet.mesh = QuadMesh.new()
	sheet.mesh.size = Vector2(width,height)
	sheet.material_override = mat
	sheet.position = p
	sheet.rotation = angles
	parent.add_child(sheet)
	return mat


func _on_foot(body: Node3D) -> bool:
	return body is CharacterBody3D and body.is_in_group("player") and body.is_visible_in_tree() \
		and body.get("controls_enabled") != false and not body.has_meta("active_vehicle") \
		and (body.collision_layer & 2) != 0 and (body.collision_layer & 4) == 0 and not city.is_map_open()


func lamp(p: Vector3, color: Color, radius: float, energy: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = p
	light.light_color = color
	light.light_energy = energy
	light.omni_range = radius
	light.distance_fade_enabled = true
	light.distance_fade_begin = 95
	add_child(light)
	return light


func prop(id: String, p: Vector3, scale_factor: float, yaw := 0.0) -> Node3D:
	var model: Node3D = load("res://assets/models/props/"+id+".glb").instantiate()
	model.rotation.y = yaw
	model.scale *= scale_factor
	model.position = p
	add_child(model)
	# Include the GLB's child scales and offsets before fitting the yawed box.
	var frame := global_transform * Transform3D(Basis(Vector3.UP,yaw),p)
	var bounds := AABB()
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D"):
		var part := (frame.affine_inverse()*mesh.global_transform)*mesh.get_aabb()
		bounds = bounds.merge(part) if bounds.has_volume() else part
	model.position.y -= bounds.position.y
	# The lamp's off-center shaft and the shelter's open canopy aren't solid boxes.
	if id in ["coastal_wayfinder_lamp","coastal_transit_shelter"]:
		for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D"):
			mesh.create_trimesh_collision()
		return model
	var center := model.position + bounds.get_center().rotated(Vector3.UP,yaw)
	var size := bounds.size*Vector3(0.84,1,0.8)
	trim.block(center,size)
	trim.solids.get_child(-1).rotation.y = yaw
	return model


func person(profile: Array, p: Vector3, route := Vector3.ZERO, parent: Node3D = self, yaw := PI, npc := Resident.new()) -> Resident:
	# Named characters may supply their own rig instead of a wardrobe index.
	if profile[3] is PackedScene:
		npc.configure(profile)
	else:
		var wardrobe: Array = Crowd.STREET + Crowd.BAR.values()
		var look: Array = wardrobe[profile[3]]
		npc.configure(profile.slice(0,3) + look.slice(3,-2) + profile.slice(4))
	npc.position = p + Vector3.UP*0.05
	npc.rotation.y = yaw
	if not city.has_meta("soma_regulars"):
		city.set_meta("soma_regulars",{})
	npc.memory = city.get_meta("soma_regulars").get_or_add(profile[0],{})
	parent.add_child(npc)
	npc.destination += global_basis * route
	return npc


func speaker(parent: Node3D, clip: AudioStream, p: Vector3, radius: float) -> AudioStreamPlayer3D:
	var sound := AudioStreamPlayer3D.new()
	sound.stream = clip
	sound.position = p
	sound.unit_size = 5
	sound.max_distance = radius
	sound.attenuation_filter_cutoff_hz = 2800
	parent.add_child(sound)
	if DisplayServer.get_name() != "headless":
		sound.play()
	return sound
