class_name EnvironmentPresets
extends RefCounted

const ROAD_WETNESS := &"_sf_road_wetness"
const ORIGINAL_SKY := &"_sf_preset_original_sky"
const NIGHT_SKY := preload("res://shaders/coastal_night.gdshader")
const DAY_SUN := [Color("#ffe7c4"), 3.1, Vector3(-0.88, -0.35, 0.0)]
const DAYLIGHT := {
	"ambient_light_energy": 0.84,
	"ambient_light_color": Color("#b4d2ff"),
	"glow_bloom": 0.045,
	"volumetric_fog_density": 0.0026,
	"volumetric_fog_emission_energy": 0.045,
	"volumetric_fog_emission": Color("#a1c6f0"),
	"volumetric_fog_albedo": Color("#edf3ff"),
}
const SUNLIGHT := {
	&"sf_dusk_rain": [Color("#99b8ff"), 0.58, Vector3(-0.47, -0.78, -0.13)],
	&"sf_midnight_neon": [Color("#a2bce4"), 0.24, Vector3(-0.47, -0.78, -0.13)],
	&"sf_coastal_fog": [Color("#acc7ec"), 0.52, Vector3(-0.39, -0.78, -0.13)],
	# Rake down the hill between the buildings so sunlight reaches both rows of trees.
	&"sf_golden_optimism": [Color("#ffcb83"), 4.1, Vector3(-0.49, -0.095, 0.0)],
}
const PRESETS := {
	&"sf_dusk_rain": {
		"tonemap_exposure": 1.1,
		"ambient_light_energy": 0.42,
		"ambient_light_color": Color(0.38, 0.51, 0.74),
		"glow_bloom": 0.07,
		"volumetric_fog_density": 0.021,
		"volumetric_fog_emission_energy": 0.12,
		"volumetric_fog_emission": Color(0.12, 0.2, 0.39),
		"volumetric_fog_albedo": Color(0.4, 0.51, 0.72),
	},
	&"sf_midnight_neon": {
		"tonemap_exposure": 0.87,
		"ambient_light_energy": 0.54,
		"ambient_light_color": Color("#637894"),
		"glow_bloom": 0.085,
		"volumetric_fog_density": 0.008,
		"volumetric_fog_emission_energy": 0.022,
		"volumetric_fog_emission": Color(0.12, 0.2, 0.39),
		"volumetric_fog_albedo": Color("#768baa"),
	},
	&"sf_coastal_fog": {
		"tonemap_exposure": 1.03,
		"ambient_light_energy": 0.73,
		"ambient_light_color": Color(0.46, 0.58, 0.7),
		"glow_bloom": 0.1,
		"volumetric_fog_density": 0.043,
		"volumetric_fog_emission_energy": 0.085,
		"volumetric_fog_emission": Color(0.12, 0.2, 0.39),
		"volumetric_fog_albedo": Color(0.53, 0.64, 0.72),
	},
	&"sf_golden_optimism": {
		"tonemap_exposure": 1.1,
		"ambient_light_energy": 0.55,
		"ambient_light_color": Color(0.57, 0.68, 0.89),
		"glow_bloom": 0.065,
		"volumetric_fog_density": 0.009,
		"volumetric_fog_emission_energy": 0.055,
		"volumetric_fog_emission": Color(0.84, 0.61, 0.52),
		"volumetric_fog_albedo": Color("#ffedd8"),
	},
}


static func apply(
	world: WorldEnvironment, preset: StringName, sun: DirectionalLight3D = null
) -> bool:
	if not is_instance_valid(world) or world.environment == null or not PRESETS.has(preset):
		return false
	var environment := world.environment.duplicate() as Environment
	environment.set_meta(ROAD_WETNESS, 1.0 if preset == &"sf_dusk_rain" else 0.0)
	for property in PRESETS[preset]:
		environment.set(property, PRESETS[preset][property])
	if environment.has_meta(ORIGINAL_SKY):
		environment.sky = environment.get_meta(ORIGINAL_SKY)[0]
		environment.remove_meta(ORIGINAL_SKY)
	var golden_hour := preset == &"sf_golden_optimism"
	# The sunlit road is often off-screen when looking at a shaded building.
	environment.sdfgi_enabled = golden_hour
	environment.ssil_enabled = not golden_hour
	if golden_hour:
		var colors := ProceduralSkyMaterial.new()
		colors.sky_top_color = Color("#47719a")
		colors.sky_horizon_color = Color("#efb08e")
		colors.ground_horizon_color = Color("#d18e72")
		colors.ground_bottom_color = Color("#293449")
		_replace_sky(environment, colors)
	elif preset == &"sf_midnight_neon":
		var clouds := ShaderMaterial.new()
		clouds.shader = NIGHT_SKY
		clouds.set_shader_parameter("night", 1.0)
		var dusk := environment.sky.sky_material as PanoramaSkyMaterial if environment.sky else null
		if dusk:
			clouds.set_shader_parameter("panorama", dusk.panorama)
			clouds.set_shader_parameter("dusk_energy", dusk.energy_multiplier)
		_replace_sky(environment, clouds)
	world.environment = environment
	if is_instance_valid(sun):
		var lighting: Array = SUNLIGHT[preset]
		sun.light_color = lighting[0]
		sun.light_energy = lighting[1]
		sun.rotation = lighting[2]
		sun.light_indirect_energy = 1.5 if golden_hour else 1.0
		sun.light_volumetric_fog_energy = 0.65 if golden_hour else 0.36
		sun.light_angular_distance = 0.12 if golden_hour else 0.0
	return true


static func _replace_sky(environment: Environment, material: Material) -> void:
	var sky := Sky.new()
	sky.sky_material = material
	environment.set_meta(ORIGINAL_SKY, [environment.sky])
	environment.sky = sky


## Dawn and dusk share an endpoint. Neither blend changes camera exposure.
static func twilight(environment: Environment, sun: DirectionalLight3D, night: float, daylight: float) -> void:
	var material := environment.sky.sky_material as ShaderMaterial
	material.set_shader_parameter("night", night)
	material.set_shader_parameter("daylight", daylight)
	var dusk: Dictionary = PRESETS[&"sf_dusk_rain"]
	var target: Dictionary = DAYLIGHT if daylight > 0.0 else PRESETS[&"sf_midnight_neon"]
	var weight := maxf(daylight, night)
	for property in dusk:
		if property != "tonemap_exposure":
			environment.set(property, lerp(dusk[property], target[property], weight))
	var sunset: Array = SUNLIGHT[&"sf_dusk_rain"]
	var light: Array = DAY_SUN if daylight > 0.0 else SUNLIGHT[&"sf_midnight_neon"]
	sun.light_color = sunset[0].lerp(light[0], weight)
	sun.light_energy = lerpf(sunset[1], light[1], weight)
	sun.rotation = sunset[2].lerp(light[2], weight)
