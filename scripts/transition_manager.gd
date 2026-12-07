extends CanvasLayer
## Global scene and chapter transition manager using a fullscreen shader curtain.

signal transition_started
signal transition_midpoint
signal transition_finished

const DEFAULT_DURATION: float = 1.0
const CHAPTER_TRANSITION_DURATION: float = 0.65

@onready var color_rect: ColorRect = $ColorRect

var _is_transitioning: bool = false
var _active_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if color_rect != null:
		color_rect.hide()
		color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_shader_factor(0.0)
	_sync_viewport_resolution()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_viewport_resolution):
		vp.size_changed.connect(_sync_viewport_resolution)


## Returns true while a transition animation is currently in progress.
func is_transitioning() -> bool:
	return _is_transitioning


## Closes the transition curtain, changes to `target_scene_path`, and opens the curtain.
func change_scene(target_scene_path: String, duration: float = DEFAULT_DURATION) -> void:
	if target_scene_path.is_empty():
		push_warning("TransitionManager: Ignored empty target_scene_path.")
		return
	await transition_action(func() -> void:
		var tree := get_tree()
		if tree == null:
			return
		tree.paused = false
		var err: Error = tree.change_scene_to_file(target_scene_path)
		if err != OK:
			push_error("TransitionManager: Failed to change scene to '%s' (error %d)." % [target_scene_path, err])
	, duration)


## Plays a transition curtain around `midpoint_action`, running it while the screen is fully covered.
func transition_action(midpoint_action: Callable, duration: float = CHAPTER_TRANSITION_DURATION) -> void:
	if _is_transitioning:
		return
	if color_rect == null or not is_inside_tree():
		if midpoint_action.is_valid():
			midpoint_action.call()
		return

	_is_transitioning = true
	transition_started.emit()
	_sync_viewport_resolution()

	color_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	color_rect.show()

	var half_duration: float = maxf(duration * 0.5, 0.05)

	_active_tween = create_tween()
	_active_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_active_tween.tween_method(set_shader_factor, 0.0, 1.0, half_duration).set_trans(Tween.TRANS_SINE)
	await _active_tween.finished

	set_shader_factor(1.0)
	transition_midpoint.emit()
	if midpoint_action.is_valid():
		midpoint_action.call()

	var tree := get_tree()
	if tree != null:
		await tree.process_frame

	_active_tween = create_tween()
	_active_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_active_tween.tween_method(set_shader_factor, 1.0, 0.0, half_duration).set_trans(Tween.TRANS_SINE)
	await _active_tween.finished

	set_shader_factor(0.0)
	color_rect.hide()
	color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_active_tween = null
	_is_transitioning = false
	transition_finished.emit()


## Sets the shader transition progress factor in `[0.0, 1.0]`.
func set_shader_factor(value: float) -> void:
	if color_rect == null:
		return
	var mat := color_rect.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("factor", clampf(value, 0.0, 1.0))


func _sync_viewport_resolution() -> void:
	if color_rect == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var viewport_size: Vector2 = vp.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var mat := color_rect.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("node_resolution", viewport_size)
