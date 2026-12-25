@tool
class_name ArborEditor
extends RefCounted

## Small editor helpers that are safe to call from game code: they do nothing outside the
## editor, and never name editor-only classes directly, so exported games still compile.


## Inspector buttons change properties from code, which the editor doesn't count as an
## edit. Call this after one so the scene asks to be saved.
static func mark_scene_unsaved() -> void:
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		Engine.get_singleton(&"EditorInterface").mark_scene_as_unsaved()


## Call this after writing files, so new ones show up in the FileSystem dock.
static func refresh_file_system() -> void:
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		Engine.get_singleton(&"EditorInterface").get_resource_filesystem().scan()
