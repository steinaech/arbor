@tool
class_name ArborCells
extends Node3D

## Splits the ground into square cells and keeps the ones near the camera filled, nearest
## first, within a time limit per frame. Cell nodes are reused as the camera moves. A field
## node owns one as a child, passes its settings on and says how to make and fill a cell;
## this knows nothing about what grows in it.

## Shared per-frame time budget across all ArborCells in the scene, microseconds.
const FRAME_BUDGET_USEC := 1200
## Physics bodies can only be hit by rays once the physics server has stepped.
const PHYSICS_FRAMES_BEFORE_START := 2
const MAX_CELLS_WITHOUT_CAMERA := 4096

static var _budget_frame := -1
static var _budget_used_usec := 0

## False while the owner has nothing to fill cells with.
var has_content := false:
	set(value):
		has_content = value
		queue_restart()

var placement: ArborPlacement:
	set(value):
		watch(placement, value)
		placement = value
		queue_restart()

## 0 fills the whole area at once, which needs an area with a size.
var view_distance := 0.0:
	set(value):
		view_distance = value
		queue_restart()

## () -> Node3D
var _create_cell: Callable
## (cell node, cell coordinates, its rectangle of ground, ArborGround)
var _fill_cell: Callable
var _cell_size: float
var _restart_queued := false
var _centre := Vector3.ZERO
var _area := Rect2()
var _terrain: Node3D
var _terrain_data: Object
var _terrain_checked := false
var _live: Dictionary[Vector2i, Node3D] = {}
var _pool: Array[Node3D] = []
var _queue: Array[Vector2i] = []
var _eye_cell := Vector2i.ZERO
var _plan_stale := true
var _start_frame := 0


func _init(cell_size: float, create_cell: Callable, fill_cell: Callable) -> void:
	_cell_size = cell_size
	_create_cell = create_cell
	_fill_cell = fill_cell
	# Cells sit on the world grid whatever the owner's rotation and scale.
	top_level = true


func _enter_tree() -> void:
	_start_frame = Engine.get_physics_frames() + PHYSICS_FRAMES_BEFORE_START
	queue_restart()


func _exit_tree() -> void:
	_watch_terrain(null)
	_terrain_checked = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for cell_node in _pool:
			cell_node.free()


## Starts over whenever a resource changes: call it with the old and new value of a setting.
func watch(old: Resource, new: Resource) -> void:
	if old and old.changed.is_connected(queue_restart):
		old.changed.disconnect(queue_restart)
	if new and not new.changed.is_connected(queue_restart):
		new.changed.connect(queue_restart)


## Refills everything with the current settings, once, however many change this frame.
func queue_restart() -> void:
	if _restart_queued or not is_inside_tree():
		return
	_restart_queued = true
	_restart.call_deferred()


func _restart() -> void:
	_restart_queued = false
	if not is_inside_tree():
		return
	var can_fill := has_content and placement != null
	set_process(can_fill)
	if not can_fill:
		clear()
		return
	_centre = _field_position()
	_area = placement.area_around(_centre)
	refill()


func _field_position() -> Vector3:
	return (get_parent() as Node3D).global_position


## Fills every live cell again, in place, after looking for a terrain again.
func refill() -> void:
	_terrain_checked = false
	_queue.assign(_live.keys())
	_plan_stale = true


## Fills the cells touching a rectangle of ground again, after the ground there changed.
func refill_area(rect: Rect2) -> void:
	for cell in _live:
		if cell not in _queue and _cell_rect(cell).intersects(rect):
			_queue.push_front(cell)


func clear() -> void:
	for cell in _live.keys():
		_release(cell)
	_queue.clear()
	_plan_stale = true


## True when no cell is waiting to be filled.
func is_settled() -> bool:
	return not _restart_queued and not _plan_stale and _queue.is_empty()


func _process(_delta: float) -> void:
	if _restart_queued or Engine.get_physics_frames() < _start_frame:
		return
	# Only an area with a size follows the node.
	if _area.has_area() and _field_position() != _centre:
		queue_restart()
		return
	var camera := ArborEditor.viewport_camera(self)
	if camera == null and view_distance > 0.0:
		return
	var eye := camera.global_position if camera else Vector3.ZERO
	var eye_2d := Vector2(eye.x, eye.z)
	# Skip planning completely for bounded fields that are out of view range.
	if view_distance > 0.0 and _area.has_area() and _live.is_empty() and _queue.is_empty():
		if _distance(eye_2d, _area) > view_distance + _cell_size:
			return
	var eye_cell := Vector2i((eye_2d / _cell_size).floor())
	if _plan_stale or (eye_cell != _eye_cell and view_distance > 0.0):
		_eye_cell = eye_cell
		_plan(eye_2d)
	if not _queue.is_empty():
		_fill_queue()


## Decides which cells should be live and queues the missing ones, nearest first.
func _plan(eye: Vector2) -> void:
	_plan_stale = false
	var wanted: Dictionary[Vector2i, float] = {}
	for cell in _candidate_cells(eye):
		var distance := _distance(eye, _cell_rect(cell))
		# One spare cell all round, so new ones are ready before they come into view.
		if view_distance == 0.0 or distance < view_distance + _cell_size:
			wanted[cell] = distance
	for cell in _live.keys():
		if cell not in wanted:
			_release(cell)
	var waiting: Array[Vector2i] = []
	for cell in wanted:
		if cell not in _live or cell in _queue:
			waiting.append(cell)
	waiting.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return wanted[a] < wanted[b])
	_queue = waiting


func _candidate_cells(eye: Vector2) -> Array[Vector2i]:
	var bounds := _area
	if view_distance > 0.0:
		var reach := Vector2.ONE * (view_distance + _cell_size)
		var visible_rect := Rect2(eye - reach, reach * 2.0)
		bounds = _area.intersection(visible_rect) if _area.has_area() else visible_rect
	var cells: Array[Vector2i] = []
	if not bounds.has_area():
		return cells
	var first := Vector2i((bounds.position / _cell_size).floor())
	var last := Vector2i((bounds.end / _cell_size).ceil())
	if view_distance == 0.0 and (last.x - first.x) * (last.y - first.y) > MAX_CELLS_WITHOUT_CAMERA:
		push_warning("Arbor: the area is too large to fill all at once. Set a view distance.")
		return cells
	for z in range(first.y, last.y):
		for x in range(first.x, last.x):
			cells.append(Vector2i(x, z))
	return cells


func _fill_queue() -> void:
	var frame := Engine.get_process_frames()
	if frame != _budget_frame:
		_budget_frame = frame
		_budget_used_usec = 0
	if _budget_used_usec >= FRAME_BUDGET_USEC:
		return
	if not _terrain_checked or (_terrain and not is_instance_valid(_terrain_data)):
		_terrain_checked = true
		_watch_terrain(ArborGround.find_terrain(self))
	var ground := ArborGround.new(self, _terrain, placement.ground_layers, _field_position().y)
	var started := Time.get_ticks_usec()
	var deadline := started + (FRAME_BUDGET_USEC - _budget_used_usec)
	while not _queue.is_empty() and Time.get_ticks_usec() < deadline:
		var cell: Vector2i = _queue.pop_front()
		var rect := _cell_rect(cell)
		var centre := rect.get_center()
		# Filled outside the tree: Jolt rebuilds a body in the tree for every shape it gains.
		var cell_node := _detached_cell_node(cell)
		cell_node.position = Vector3(centre.x, 0.0, centre.y)
		_fill_cell.call(cell_node, cell, rect.intersection(_area) if _area.has_area() else rect, ground)
		add_child(cell_node)
	_budget_used_usec += Time.get_ticks_usec() - started


## The cell's node, new or reused if it has none yet, taken out of the tree.
func _detached_cell_node(cell: Vector2i) -> Node3D:
	if cell in _live:
		remove_child(_live[cell])
	else:
		_live[cell] = _pool.pop_back() if not _pool.is_empty() else _create_cell.call()
	return _live[cell]


func _release(cell: Vector2i) -> void:
	var cell_node := _live[cell]
	_live.erase(cell)
	remove_child(cell_node)
	_pool.append(cell_node)


func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell) * _cell_size, Vector2.ONE * _cell_size)


static func _distance(point: Vector2, rect: Rect2) -> float:
	return point.distance_to(point.clamp(rect.position, rect.end))


## Refills cells when the terrain under them is sculpted, painted or removed.
func _watch_terrain(terrain: Node3D) -> void:
	if _terrain:
		_terrain.tree_exiting.disconnect(_on_terrain_exiting)
	if is_instance_valid(_terrain_data):
		_terrain_data.disconnect(&"maps_edited", _on_terrain_edited)
		_terrain_data.disconnect(&"region_map_changed", refill)
	_terrain = terrain
	_terrain_data = terrain.get(&"data") if terrain else null
	if _terrain:
		_terrain.tree_exiting.connect(_on_terrain_exiting)
	if _terrain_data:
		_terrain_data.connect(&"maps_edited", _on_terrain_edited)
		_terrain_data.connect(&"region_map_changed", refill)


## Lets go of the terrain before it can be freed.
func _on_terrain_exiting() -> void:
	_watch_terrain(null)
	refill()


func _on_terrain_edited(edited_area: AABB) -> void:
	refill_area(Rect2(edited_area.position.x, edited_area.position.z, edited_area.size.x, edited_area.size.z))
