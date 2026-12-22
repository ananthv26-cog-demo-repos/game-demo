extends RigidBody3D

const Presets := preload("res://scripts/core/environment_presets.gd")

# The chassis origin is on the road at design load. Jolt resolves body impacts;
# the four contact patches supply suspension and tire forces at ground level.
const TRACK := 0.89
const FRONT := -1.604
const REAR := 1.42
const RADIUS := 0.414
const DROOP := 0.145
const WHEELBASE := REAR - FRONT
const REST := [
	Vector3(-TRACK, 0, FRONT), Vector3(TRACK, 0, FRONT),
	Vector3(-TRACK, 0, REAR), Vector3(TRACK, 0, REAR),
]

var throttle := 0.0
var brake := false
var boost := false
var handbrake := false
var steer := 0.0
var steering_angle := 0.0
var wetness := 1.0
var water := PackedFloat32Array([0, 0, 0, 0])
var loads := PackedFloat32Array([0, 0, 0, 0])
var travel := PackedFloat32Array([0, 0, 0, 0])
var clearance := PackedFloat32Array([0, 0, 0, 0])
var spin := PackedFloat32Array([0, 0, 0, 0])
var slip := 0.0
var lateral_slip := PackedFloat32Array([0, 0, 0, 0])
var _road_wetness := 1.0
var _spring := 50000.0
var _drift_grip := 1.0
var _boost_force := 2500.0
var _ray := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	_ray.collision_mask = 1
	var lab := get_node("/root/TuningLab")
	lab.tuning_changed.connect(_tune)
	_tune(lab.get_state())
	_road_wetness = Presets.road_wetness(get_world_3d().environment)
	wetness = _road_wetness


# Follow changes only, so a caller can still pin wetness for a test drive.
func _process(_delta: float) -> void:
	var road := Presets.road_wetness(get_world_3d().environment)
	if road != _road_wetness:
		_road_wetness = road
		wetness = road


func _tune(state: Dictionary) -> void:
	_spring = maxf(state.vehicle.suspension_stiffness * 1000.0, 10000.0)
	_drift_grip = state.vehicle.drift_grip
	_boost_force = state.vehicle.boost_force


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var pose := state.transform
	var speed := state.linear_velocity.length()
	# Turn in with most of the tires' grip at any speed. As yaw nears what grip
	# can hold, ease the lock so the car doesn't slide past it and resist a reversal.
	var grip := lerpf(1.09, 0.72, wetness)
	var grip_yaw := 9.81 * grip / maxf(speed, 1.0)
	var held := 0.55 / (1.0 + speed * speed * 0.009)
	var lock := maxf(held, 0.054 * grip)
	held = minf(held, 1.12 * grip_yaw * WHEELBASE / maxf(speed, 1.0))
	# The same lock yaws the car the other way when it rolls backwards.
	var travel_sign := signf(-pose.basis.z.dot(state.linear_velocity))
	var turning := state.angular_velocity.dot(pose.basis.y) * signf(steer) * travel_sign / grip_yaw
	lock = lerpf(lock, held, clampf(turning * 2.0 - 1.0, 0.0, 1.0))
	steering_angle = move_toward(steering_angle, steer * lock, state.step * (lock * 8.0 + 0.3))
	var force := -state.linear_velocity * (speed * 0.48 + 12.0)
	var torque := Vector3.ZERO
	var quarter := mass * 0.25
	var damping := 1.32 * sqrt(_spring * quarter)
	var up := pose.basis.y
	slip = 0.0
	for i in 4:
		var rest: Vector3 = pose * REST[i]
		_ray.from = rest + up * 0.62
		_ray.to = rest - up * DROOP
		var hit := state.get_space_state().intersect_ray(_ray)
		loads[i] = 0.0
		lateral_slip[i] = 0.0
		water[i] = 0.0
		# A falling road can outrun the damper. Extend at the unloaded strut
		# velocity until the tire reaches pavement again; never pull it down.
		var extension := (quarter * 9.81 + _spring * travel[i]) / maxf(damping, 1.0)
		travel[i] = maxf(-DROOP, travel[i] - maxf(0.0, extension) * state.step)
		clearance[i] = INF
		if hit.is_empty() or hit.normal.dot(up) < 0.55:
			continue
		var normal: Vector3 = hit.normal
		var arm: Vector3 = hit.position - pose.origin - state.center_of_mass
		var velocity := state.linear_velocity + state.angular_velocity.cross(arm)
		var compression := up.dot(hit.position - rest)
		clearance[i] = maxf(0.0, travel[i] - compression)
		if clearance[i] > 0.0:
			continue
		travel[i] = minf(compression, 0.14)
		# Preloaded magnetic struts with progressive bump stops and rebound damping.
		var spring := quarter * 9.81 + _spring * compression
		spring += 165000.0 * maxf(0.0, compression - 0.085)
		var load_n := clampf(spring - damping * velocity.dot(normal), 0.0, quarter * 55.0)
		loads[i] = load_n
		if load_n <= 0:
			continue
		if wetness > 0.0:
			var surface: Node = hit.collider
			water[i] = wetness * (surface.water_depth(hit.position) if surface.has_method("water_depth") else 0.5)
		var forward := -pose.basis.z.slide(normal).normalized()
		if i < 2:
			forward = forward.rotated(normal, steering_angle)
		var right := forward.cross(normal)
		var longitudinal := velocity.dot(forward)
		var lateral := velocity.dot(right)
		lateral_slip[i] = lateral
		var locked := handbrake and i >= 2
		if not locked:
			spin[i] = wrapf(spin[i] - longitudinal * state.step / RADIUS, -PI, PI)
		var lateral_force := -quarter * lateral * minf(23.0, 145.0 / maxf(absf(longitudinal), 1.0))
		if brake and speed < 1.0:
			lateral_force -= quarter * state.total_gravity.dot(right)
		var drive := throttle * (2950.0 + (_boost_force * 0.25 if boost else 0.0))
		drive *= clampf(1.4 - speed / (44.0 if throttle > 0 else 9.0), 0.0, 1.0)
		if brake or locked:
			drive = -quarter * (longitudinal * 24.0 + state.total_gravity.dot(forward))
			drive = clampf(drive, -load_n * 1.12, load_n * 1.12)
		elif is_zero_approx(throttle):
			drive = -quarter * clampf(longitudinal * 1.2, -1.45, 1.45)
		# Combined grip budget: hard braking costs steering authority. Sliding
		# rear tires free the tail while the front tires can still countersteer.
		var hold := grip - (water[i] - wetness * 0.5) * 0.14
		if locked:
			hold *= 0.48 * _drift_grip
		var tire := (forward * drive + right * lateral_force).limit_length(load_n * hold)
		var reaction := normal * load_n + tire
		force += reaction
		torque += arm.cross(reaction)
		slip = maxf(slip, absf(lateral))
	state.apply_central_force(force)
	state.apply_torque(torque)
