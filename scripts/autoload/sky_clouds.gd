extends Node
## Horizon (wallpaper style 9), drawn offscreen so the wallpaper itself, and
## every glass panel that mirrors it, only read textures.
##
## The clouds are real volumes, marched in 3D with light gathered toward the
## sun: too heavy for every screen pixel, so they render at half the screen
## each way, at most 30 times a second, into the `sky_clouds` global sampler.
##
## The land never moves (only the light on it does), so it's baked: the
## bare meadow as seen (`sky_ground`, full size), as the lake mirrors it
## (`sky_mirror`), how far away each is (`sky_depth`) and where grass grows
## (`sky_growth`). A full bake runs once at start and on resize; when the
## time of day shifts the palette it re-bakes a strip a frame, so it never
## costs a hitch.
##
## The grass is alive: with every cloud frame its blades are drawn swaying
## in the wind over the baked meadow, with the clouds' shadows, into
## `sky_sway` (full size), so the wallpaper and glass panels only read it.
##
## It only runs while something shows Horizon: the desktop wallpaper, or a
## Horizon preview card in Settings (they call hold/release).

const SHADER := preload("res://shaders/sky_clouds.gdshader")
const BAKE_SHADER := preload("res://shaders/sky_land.gdshader")
const SWAY_SHADER := preload("res://shaders/sky_sway.gdshader")
const STYLE := 9
## Offscreen cloud size as a share of the screen, and cloud frames a
## second at most; eco effects go smaller and slower.
const SCALE := 0.5
const ECO_SCALE := 0.36
const CLOUD_HZ := 30.0
const ECO_HZ := 20.0
## Strips a light change is re-baked in, one a frame.
const STRIPS := 12
## How far the palette may drift before the land is re-baked.
const DRIFT := 0.006

var _vp: SubViewport
var _rect: ColorRect
var _mat: ShaderMaterial
var _sway_vp: SubViewport
var _sway_rect: ColorRect
var _sway_mat: ShaderMaterial
## mode 0 land, 1 mirror, 2 depth, 3 growth: each {vp, rect, mat, scale}.
var _bakes: Array[Dictionary] = []
var _holds := 0
var _on := false
## Frames left to draw whole before blending resumes.
var _fresh := 2
var _since := 0.0
## Next strip to bake, or -1 when the bake is up to date.
var _strip := -1
## Bake everything in one frame (start, resize).
var _full := true
var _baked := PackedFloat32Array()
var _check := 0.0
var _screen := Vector2(1920, 1080)
var _light_t := 0.0
## Horizon's own palette (see _horizon_light), as last published.
var _hz: Array = []

const HZ_NAMES := ["hz_base", "hz_a", "hz_b", "hz_c", "hz_glow"]
## Each light's mood: noon, golden hour, night.
const MOODS := {"day": Vector3(1, 0, 0), "dawn": Vector3(0, 1, 0), "dusk": Vector3(0, 1, 0), "night": Vector3(0, 0, 1)}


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
	var names := ["sky_ground", "sky_mirror", "sky_depth", "sky_growth"]
	for mode in 4:
		# The mirror is blurred by ripples, so half size does; distances
		# must be sharp, or cloud shadows go blocky.
		var b := {"scale": 0.5 if mode == 1 else 1.0}
		var vp := SubViewport.new()
		# Alpha carries coverage, so keep it.
		vp.transparent_bg = true
		vp.disable_3d = true
		# Strips paint over the last bake.
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.size = Vector2i(16, 9)
		var rect := ColorRect.new()
		rect.color = Color.WHITE
		var mat := ShaderMaterial.new()
		mat.shader = BAKE_SHADER
		mat.set_shader_parameter("wall_style", STYLE)
		mat.set_shader_parameter("mode", mode)
		rect.material = mat
		vp.add_child(rect)
		add_child(vp)
		RenderingServer.global_shader_parameter_set(names[mode], vp.get_texture())
		b["vp"] = vp
		b["rect"] = rect
		b["mat"] = mat
		_bakes.append(b)
	# Added after the bakes, so on a frame both run it draws over the new one.
	_sway_vp = SubViewport.new()
	_sway_vp.transparent_bg = true
	_sway_vp.disable_3d = true
	_sway_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_sway_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sway_vp.size = Vector2i(16, 9)
	_sway_rect = ColorRect.new()
	_sway_rect.color = Color.WHITE
	_sway_mat = ShaderMaterial.new()
	_sway_mat.shader = SWAY_SHADER
	_sway_mat.set_shader_parameter("wall_style", STYLE)
	_sway_rect.material = _sway_mat
	_sway_vp.add_child(_sway_rect)
	add_child(_sway_vp)
	RenderingServer.global_shader_parameter_set("sky_sway", _sway_vp.get_texture())
	get_tree().root.size_changed.connect(_resize)
	Settings.changed.connect(func(key: String, _v: Variant) -> void:
		if key in ["wallpaper", "wallpaper_light", "effects"]:
			if key == "effects":
				_resize()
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
	if want and not _on:
		_fresh = 2
		_since = 1.0
		_check = 0.0
	_on = want
	set_process(want)
	if not want:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_sway_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for b in _bakes:
			b["vp"].render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		_sync_light()
		_horizon_light()


func _process(delta: float) -> void:
	_sync_light()
	_light_t -= delta
	if _light_t <= 0.0:
		_light_t = 1.0
		_horizon_light()
	_since += delta
	var hz := ECO_HZ if _eco() else CLOUD_HZ
	if _since >= 1.0 / hz - 0.002 or _fresh > 0:
		# Start each run (and each new size) from a whole frame, then let
		# the frames average away the march's grain. A long gap (a slow PC)
		# keeps less of the old picture, so drifting clouds never trail.
		var a := 0.14 if _since < 0.07 else clampf(_since * 2.5, 0.14, 1.0)
		_mat.set_shader_parameter("accum", 1.0 if _fresh > 0 else a)
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_sway_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_fresh = maxi(_fresh - 1, 0)
		_since = 0.0
	_bake_step(delta)


## Keep the baked land in step with the light: whole at once when it must
## be, otherwise a strip a frame.
func _bake_step(delta: float) -> void:
	if _strip < 0 and not _full:
		_check -= delta
		if _check > 0.0:
			return
		_check = 2.0
		if _drift(_palette()) < DRIFT:
			return
		_strip = 0
	var key := _palette()
	for mode in _bakes.size():
		var b := _bakes[mode]
		# Where grass grows doesn't change with the light.
		if mode == 3 and not _full:
			continue
		var vp: SubViewport = b["vp"]
		var rect: ColorRect = b["rect"]
		var mat: ShaderMaterial = b["mat"]
		var size := Vector2(vp.size)
		mat.set_shader_parameter("target_px", size)
		if _full:
			rect.position = Vector2.ZERO
			rect.size = size
		else:
			var y0 := floorf(size.y * _strip / STRIPS)
			var y1 := floorf(size.y * (_strip + 1) / STRIPS)
			rect.position = Vector2(0, y0)
			rect.size = Vector2(size.x, y1 - y0)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _full:
		_full = false
		_strip = -1
		_baked = key
	else:
		_strip += 1
		if _strip >= STRIPS:
			_strip = -1
			_baked = key


func _palette() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for c in _hz:
		out.append_array([c.r, c.g, c.b])
	return out


func _drift(key: PackedFloat32Array) -> float:
	if key.size() != _baked.size():
		return 1.0
	var d := 0.0
	for i in key.size():
		d = maxf(d, absf(key[i] - _baked[i]))
	return d


func _resize() -> void:
	var s := Vector2(get_tree().root.size)
	if s.x < 2.0 or s.y < 2.0:
		s = Vector2(1920, 1080)
	_screen = s
	var sc := ECO_SCALE if _eco() else SCALE
	_vp.size = Vector2i(maxi(int(s.x * sc), 64), maxi(int(s.y * sc), 36))
	_rect.size = Vector2(_vp.size)
	_mat.set_shader_parameter("aspect", s.x / s.y)
	for b in _bakes:
		var vp: SubViewport = b["vp"]
		vp.size = Vector2i(maxi(int(s.x * b["scale"]), 64), maxi(int(s.y * b["scale"]), 36))
		b["mat"].set_shader_parameter("aspect", s.x / s.y)
	_sway_vp.size = Vector2i(maxi(int(s.x), 64), maxi(int(s.y), 36))
	_sway_rect.size = Vector2(_sway_vp.size)
	_sway_mat.set_shader_parameter("target_px", Vector2(_sway_vp.size))
	_sway_mat.set_shader_parameter("aspect", s.x / s.y)
	_fresh = 2
	_full = true


## Horizon's light for this hour. The shared wallpaper palette blends
## straight from one light to the next, which goes grey in between (sky blue
## and sunset orange average to grey). Horizon instead holds each light
## longer, crosses over in the middle of the gap and keeps the colours as
## vivid as the lights either side. It also says how much of each mood
## (noon, golden hour, night) is in the mix, for the shader's sun, moon and
## stars.
func _horizon_light() -> void:
	var light := str(Settings.get_value("wallpaper_light"))
	var a := light
	var b := light
	var k := 0.0
	if not Wallpaper.PALETTES.has(light):
		var t := Time.get_time_dict_from_system()
		var hour := float(t["hour"]) + float(t["minute"]) / 60.0 + float(t["second"]) / 3600.0
		a = "night"
		b = "night"
		for i in Wallpaper.KEYS.size() - 1:
			var ka: Array = Wallpaper.KEYS[i]
			var kb: Array = Wallpaper.KEYS[i + 1]
			if hour >= float(ka[0]) and hour <= float(kb[0]):
				a = str(ka[1])
				b = str(kb[1])
				var span := float(kb[0]) - float(ka[0])
				k = 0.0 if span <= 0.0 else (hour - float(ka[0])) / span
				break
	k = smoothstep(0.2, 0.8, k)
	var pa: Array = Wallpaper.PALETTES[a]
	var pb: Array = Wallpaper.PALETTES[b]
	_hz = []
	for j in HZ_NAMES.size():
		var c := vivid_mix(pa[j], pb[j], k)
		_hz.append(c)
		RenderingServer.global_shader_parameter_set(HZ_NAMES[j], c)
	var m: Vector3 = (MOODS[a] as Vector3).lerp(MOODS[b], k)
	RenderingServer.global_shader_parameter_set("sky_mood", Vector4(m.x, m.y, m.z, 0.0))


## Mix two colours without losing their colourfulness on the way.
static func vivid_mix(a: Color, b: Color, k: float) -> Color:
	var c := a.lerp(b, k)
	var la := _lum(a)
	var lb := _lum(b)
	var lc := _lum(c)
	var ca := Vector3(a.r - la, a.g - la, a.b - la).length()
	var cb := Vector3(b.r - lb, b.g - lb, b.b - lb).length()
	var d := Vector3(c.r - lc, c.g - lc, c.b - lc)
	var cur := d.length()
	if cur > 0.0001:
		d *= lerpf(ca, cb, k) / cur
	return Color(clampf(lc + d.x, 0.0, 1.0), clampf(lc + d.y, 0.0, 1.0), clampf(lc + d.z, 0.0, 1.0))


static func _lum(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114


func _eco() -> bool:
	return Settings.get_value("effects") == "eco"


## The same light as the wallpaper: the desktop's, once it's up.
func _sync_light() -> void:
	var mats: Array[ShaderMaterial] = [_mat, _sway_mat]
	for b in _bakes:
		mats.append(b["mat"])
	if not Wallpaper.shared.is_empty():
		for k in ["speed"] + Wallpaper.PARAMS:
			if Wallpaper.shared.has(k):
				for m in mats:
					m.set_shader_parameter(k, Wallpaper.shared[k])
		return
	var t := Time.get_time_dict_from_system()
	var p := Wallpaper.palette_for(str(Settings.get_value("wallpaper_light")), float(t["hour"]) + float(t["minute"]) / 60.0)
	for i in Wallpaper.PARAMS.size():
		for m in mats:
			m.set_shader_parameter(Wallpaper.PARAMS[i], p[i])
	for m in mats:
		m.set_shader_parameter("speed", 0.35 if Settings.get_value("effects") == "eco" else 1.0)
