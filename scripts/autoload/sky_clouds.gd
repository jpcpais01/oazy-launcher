extends Node
## Horizon's clouds (wallpaper style 9). They're real volumes, marched in 3D
## with light gathered toward the sun, which is too heavy to run for every
## screen pixel. So this renders them into a small offscreen texture, a
## half the screen each way, and publishes it as the `sky_clouds`
## global sampler that sky.gdshaderinc reads: the wallpaper, its reflection
## in the lake and any glass mirroring it all share one cheap lookup.
##
## It only runs while something shows Horizon: the desktop wallpaper, or a
## Horizon preview card in Settings (they call hold/release).

const SHADER := preload("res://shaders/sky_clouds.gdshader")
const STYLE := 9
## Offscreen size as a share of the screen.
const SCALE := 0.5

var _vp: SubViewport
var _rect: ColorRect
var _mat: ShaderMaterial
var _holds := 0
var _on := false
## Frames left to draw whole before blending resumes.
var _fresh := 2


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.transparent_bg = false
	_vp.disable_3d = true
	# Each frame is blended into the last (see sky_clouds.gdshader).
	_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.size = Vector2i(16, 9)
	_rect = ColorRect.new()
	_rect.color = Color.WHITE
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("wall_style", STYLE)
	_rect.material = _mat
	_vp.add_child(_rect)
	add_child(_vp)
	RenderingServer.global_shader_parameter_set("sky_clouds", _vp.get_texture())
	get_tree().root.size_changed.connect(_resize)
	Settings.changed.connect(func(key: String, _v: Variant) -> void:
		if key in ["wallpaper", "wallpaper_light", "effects"]:
			_refresh()
	)
	Music.toggled.connect(func(_on_: bool) -> void: _refresh())
	_resize()
	_refresh()


## A Horizon preview is showing: keep the clouds running.
func hold() -> void:
	_holds += 1
	_refresh()


func release() -> void:
	_holds = maxi(_holds - 1, 0)
	_refresh()


func _refresh() -> void:
	var want := _holds > 0 or (not Music.on and Wallpaper.style_index(str(Settings.get_value("wallpaper"))) == STYLE)
	_on = want
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if want else SubViewport.UPDATE_DISABLED
	set_process(want)
	if want:
		_fresh = 2
		_sync_light()


func _process(delta: float) -> void:
	_sync_light()
	# Start each run (and each new size) from a whole frame, then let the
	# frames average: about the last eight count.
	# Blend by elapsed time, not by frame: a slow frame keeps less of the
	# old picture, so drifting clouds never leave trails.
	_mat.set_shader_parameter("accum", 1.0 if _fresh > 0 else clampf(delta * 8.5, 0.14, 1.0))
	_fresh = maxi(_fresh - 1, 0)


func _resize() -> void:
	var s := Vector2(get_tree().root.size)
	if s.x < 2.0 or s.y < 2.0:
		s = Vector2(1920, 1080)
	_vp.size = Vector2i(maxi(int(s.x * SCALE), 64), maxi(int(s.y * SCALE), 36))
	_rect.size = Vector2(_vp.size)
	_mat.set_shader_parameter("aspect", s.x / s.y)
	_fresh = 2


## The same light as the wallpaper: the desktop's, once it's up.
func _sync_light() -> void:
	if not Wallpaper.shared.is_empty():
		for k in ["speed"] + Wallpaper.PARAMS:
			if Wallpaper.shared.has(k):
				_mat.set_shader_parameter(k, Wallpaper.shared[k])
		return
	var t := Time.get_time_dict_from_system()
	var p := Wallpaper.palette_for(str(Settings.get_value("wallpaper_light")), float(t["hour"]) + float(t["minute"]) / 60.0)
	for i in Wallpaper.PARAMS.size():
		_mat.set_shader_parameter(Wallpaper.PARAMS[i], p[i])
	_mat.set_shader_parameter("speed", 0.35 if Settings.get_value("effects") == "eco" else 1.0)
