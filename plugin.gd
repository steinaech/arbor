@tool
extends EditorPlugin

## Registers the global shader parameters the tree shaders need, so the addon works as soon
## as it is enabled. The node and resource types register themselves through class_name.

const SHADER_GLOBALS := {
	"arbor_wind_direction": {"type": "vec3", "value": Vector3(0.87, 0.0, 0.5)},
	"arbor_wind_strength": {"type": "float", "value": 0.5},
	"arbor_wind_drift": {"type": "vec3", "value": Vector3(0.0, 0.0, 1.0)},
}
const SETTING_PREFIX := "shader_globals/"


func _enter_tree() -> void:
	var added := false
	for parameter: String in SHADER_GLOBALS:
		var setting := SETTING_PREFIX + parameter
		if ProjectSettings.has_setting(setting):
			continue
		ProjectSettings.set_setting(setting, SHADER_GLOBALS[parameter])
		added = true
	if added:
		ProjectSettings.save()
		push_warning("Arbor: added wind shader globals to Project Settings. Reload the project if trees show shader errors.")
