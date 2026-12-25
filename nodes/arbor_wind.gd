@tool
@icon("res://addons/arbor/icons/arbor_wind.svg")
class_name ArborWind
extends Node

## Drives the wind for every Arbor tree: sets the global shader parameters the tree shaders
## read, with slow gusts on top. Put one in a scene; without it, trees use the project's
## defaults (Project Settings > Shader Globals), which this node puts back when it leaves.
## Use one per scene: two would fight over the same globals.

const DIRECTION_PARAMETER := &"arbor_wind_direction"
const STRENGTH_PARAMETER := &"arbor_wind_strength"
const DRIFT_PARAMETER := &"arbor_wind_drift"
const SETTING_PREFIX := "shader_globals/"
## Two slow waves at unrelated speeds, so gusts never repeat in an obvious rhythm.
const GUST_WAVE_RATIO := 0.37
const SECONDS_PER_MINUTE := 60.0

## Compass direction the wind blows toward, in degrees (0 is +Z, 90 is +X).
@export_range(0.0, 360.0, 0.5, "suffix:°") var direction_degrees := 60.0
## Steady wind, from 0 (calm) to 1 (strong breeze). Above 1 is a storm.
@export_range(0.0, 3.0, 0.01) var strength := 0.5
## How far gusts raise and lower the strength, as a share of it.
@export_range(0.0, 1.0, 0.01) var gust_amount := 0.35
## Gusts per minute, roughly.
@export_range(0.0, 30.0, 0.1) var gusts_per_minute := 4.0
## How far gusts swing the direction, in degrees.
@export_range(0.0, 90.0, 0.5, "suffix:°") var gust_swing_degrees := 10.0

var _time := 0.0
## Seconds of travel downwind so far, as x and z.
var _drift := Vector2.ZERO


func _exit_tree() -> void:
	for parameter in [DIRECTION_PARAMETER, STRENGTH_PARAMETER, DRIFT_PARAMETER]:
		var setting: Variant = ProjectSettings.get_setting(SETTING_PREFIX + parameter)
		if setting is Dictionary:
			RenderingServer.global_shader_parameter_set(parameter, setting.value)


func _process(delta: float) -> void:
	_time += delta
	var rate := gusts_per_minute / SECONDS_PER_MINUTE * TAU
	var wave := sin(_time * rate) * sin(_time * rate * GUST_WAVE_RATIO + 1.0)
	var heading := deg_to_rad(direction_degrees + gust_swing_degrees * sin(_time * rate * GUST_WAVE_RATIO))
	var direction := Vector2(sin(heading), cos(heading))
	_drift += direction * delta
	RenderingServer.global_shader_parameter_set(DIRECTION_PARAMETER, Vector3(direction.x, 0.0, direction.y))
	RenderingServer.global_shader_parameter_set(DRIFT_PARAMETER, Vector3(_drift.x, _drift.y, 0.0))
	RenderingServer.global_shader_parameter_set(STRENGTH_PARAMETER, maxf(0.0, strength * (1.0 + gust_amount * wave)))
