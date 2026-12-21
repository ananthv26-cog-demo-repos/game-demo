extends Node3D

const Presets := preload("res://scripts/core/environment_presets.gd")


func _ready() -> void:
	Presets.apply($Environment, &"sf_golden_optimism", $Sun)
	$Environment.environment.volumetric_fog_density = 0.001
	$Camera.look_at(Vector3(60, 0, -60))
	$SFWorld/DistrictMap/Atlas.toggle()
