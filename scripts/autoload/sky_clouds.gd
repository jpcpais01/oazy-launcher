extends Node
## Horizon and Ocean, drawn offscreen so the wallpaper itself, and
## every glass panel that mirrors it, only read one finished picture.
##
## Three layers of marine clouds drift across a shared sky. Each
## cumulus light map stores noon sunlight, low sunlight and ambient light
## separately so the shader can change the lighting throughout the day.
## A second camera beneath the water draws the island's reflection.
##
## Both cameras use the same sky and wave grid, with separate layers for
## each water material. Only build and draw the views currently requested.

const HORIZON := 9
const OCEAN := 10
const DIR := "res://assets/horizon/"
## Frames a second at most; eco effects go slower, with less grass.
const FULL_HZ := 60.0
const ECO_HZ := 24.0
const PREVIEW_HZ := 12.0
const PREVIEW_HEIGHT := 270.0
const BLADES := 170000
const ECO_BLADES := 70000
## The grass in the reflection, which the waves blur anyway.
const MIRROR_BLADES := 36000
## Seconds before the shaders' clock wraps (HZ_WRAP in the shaders).
const WRAP := 1024.0
## The camera, as in shaders/horizon.gdshaderinc.
const K := 0.85
const EYE := 0.70
const CAM := 3.0

## The mirror's window, as in shaders/horizon_lake.gdshader: the lowest view
## slope it holds, and how many.
const MIRROR_LOW := -0.02
const MIRROR_TALL := 0.32
## What each camera sees: the island and its lawn, the mirror's thinner
## lawn, and the lake and sky.
const LAND := 1
const MIRRORED := 2
const SCENE := 4
const SKY := 8
const SEA := 16

const ISLAND := AABB(Vector3(-200, -20, -110), Vector3(400, 60, 90))

## The clouds: bands of sky, farthest first. How far away each is (km), how
## high over the horizon its picture starts and ends (view slopes, printed by
## tools/horizon/pack.py), and the starting point in the panorama.
const CLOUDS := [
	[26.6, 0.0035, 0.0829, 0.57],
	[11.46, 0.0332, 0.1982, 0.56],
	[7.2, 0.0951, 0.3292, 0.45],
]
## A band's width in screen heights, and the breeze in km a second (brisk,
## so the sky is seen to move).
const SPAN := 3.2
const BREEZE := 0.009

## Each hour's light. Sky colours as seen; sun and sky light are strengths.
const LIGHTS := {
	"day": {"zenith": Color("124985"), "mid": Color("5197cd"), "low": Color("d4e2eb"),
		"sun": Vector3(1.42, 1.33, 1.16), "amb": Vector3(0.36, 0.50, 0.70), "mood": Vector3(1, 0, 0),
		"dir": Vector3(0.42, 0.78, 0.46), "uv": Vector2(0.88, -0.26)},
	"dawn": {"zenith": Color("215289"), "mid": Color("8c9bbb"), "low": Color("ffd4af"),
		"sun": Vector3(1.75, 1.12, 0.66), "amb": Vector3(0.36, 0.37, 0.50), "mood": Vector3(0, 1, 0),
		"dir": Vector3(0.80, 0.34, -0.34), "uv": Vector2(0.87, 0.615)},
	"dusk": {"zenith": Color("243d68"), "mid": Color("936878"), "low": Color("ffb575"),
		"sun": Vector3(1.80, 0.88, 0.42), "amb": Vector3(0.30, 0.27, 0.44), "mood": Vector3(0, 1, 0),
		"dir": Vector3(0.80, 0.30, -0.34), "uv": Vector2(0.87, 0.625)},
	"night": {"zenith": Color("050b20"), "mid": Color("142448"), "low": Color("485778"),
		"sun": Vector3(0.20, 0.27, 0.42), "amb": Vector3(0.045, 0.075, 0.155), "mood": Vector3(0, 0, 1),
		"dir": Vector3(0.30, 0.62, -0.5), "uv": Vector2(0.44, 0.17)},
}

var _sky_vp: SubViewport
var _air: ColorRect
var _clear_sky := false
var _stars := false
var _clouds: Array[ColorRect] = []
var _vp: SubViewport
var _camera: Camera3D
var _back: MeshInstance3D
var _mirror_vp: SubViewport
var _mirror_camera: Camera3D
var _grass: MultiMeshInstance3D
var _mirror_grass: MultiMeshInstance3D
var _lake: MeshInstance3D
## Every material in the scene: they all share the hour's light.
var _mats: Array[ShaderMaterial] = []
var _ocean_vp: SubViewport
var _ocean: MeshInstance3D
var _water_grid: ArrayMesh
var _previews := {HORIZON: 0, OCEAN: 0}
var _desktop := -1
var _preview_time := 1.0
var _show_island := false
var _show_ocean := false
var _since := 1.0
var _light_t := 0.0
var _clock := 0.0
## How far the breeze has carried the clouds, in seconds.
var _drift := 0.0
var _size := Vector2(1920, 1080)


func _ready() -> void:
	get_tree().root.size_changed.connect(_resize)
	Settings.changed.connect(func(key: String, _v: Variant) -> void:
		if key in ["wallpaper", "wallpaper_light", "clear_sky", "effects"]:
			_refresh()
	)
	Music.toggled.connect(func(_on_: bool) -> void: _refresh())
	_refresh()


func preview(style: int, visible: bool) -> void:
	_previews[style] += 1 if visible else -1
	_refresh()


func _refresh() -> void:
	_desktop = -1 if Music.on else Wallpaper.style_index(str(Settings.get_value("wallpaper")))
	_show_island = _desktop == HORIZON or _previews[HORIZON] > 0
	_show_ocean = _desktop == OCEAN or _previews[OCEAN] > 0
	set_process(_show_island or _show_ocean)
	if not is_processing():
		return
	if _sky_vp == null:
		_build()
	if _show_island and _lake == null:
		_build_island()
	if _show_ocean and _ocean == null:
		_build_ocean()
	_clear_sky = Settings.get_value("clear_sky")
	if not _clear_sky and _clouds.is_empty():
		_build_clouds()
	for layer in _clouds:
		layer.visible = not _clear_sky
	_resize()
	_light()


func _process(delta: float) -> void:
	if Host.fullscreen_app or get_tree().root.mode == Window.MODE_MINIMIZED:
		return
	_since += delta
	_light_t -= delta
	_preview_time += delta
	var rate := ECO_HZ if _eco() else FULL_HZ
	if _desktop not in [OCEAN, HORIZON]:
		rate = PREVIEW_HZ
	if _since < 1.0 / rate - 0.002:
		return
	# Never leap after a stall: the wind just carries on.
	var step := minf(_since, 0.25)
	_since = 0.0
	_clock = fposmod(_clock + step, WRAP)
	_drift += step
	if _light_t <= 0.0:
		_light_t = 1.0
		_light()
	for m in _mats:
		m.set_shader_parameter("hz_t", _clock)
	if not _clear_sky:
		_drift_clouds()
	# Clear daylight only needs a new frame when the light or viewport changes.
	if not _clear_sky or _stars:
		_sky_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var update_preview := _preview_time >= 1.0 / PREVIEW_HZ - 0.002
	if update_preview:
		_preview_time = 0.0
	if _show_island and (_desktop == HORIZON or update_preview):
		_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _show_ocean and (_desktop == OCEAN or update_preview):
		_ocean_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _eco() -> bool:
	return Settings.get_value("effects") == "eco"


func _material(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % path)
	m.set_shader_parameter("hz_noise", load(DIR + "noise.png"))
	_mats.append(m)
	return m


func _build_clouds() -> void:
	for i in CLOUDS.size():
		var c: Array = CLOUDS[i]
		var t := ColorRect.new()
		var m := _material("horizon_cloud")
		m.set_shader_parameter("band", load(DIR + "clouds_%d.png" % i))
		m.set_shader_parameter("air", 1.0 - exp(-float(c[0]) * 0.034))
		m.set_shader_parameter("span", SPAN)
		t.material = m
		_sky_vp.add_child(t)
		_clouds.append(t)


func _build() -> void:
	_sky_vp = SubViewport.new()
	_sky_vp.disable_3d = true
	_sky_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_sky_vp)
	_air = ColorRect.new()
	_air.material = _material("horizon_sky")
	_sky_vp.add_child(_air)
	_vp = SubViewport.new()
	_vp.world_3d = World3D.new()
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_camera = Camera3D.new()
	_camera.position = Vector3(0, CAM, 0)
	# Off-centre, not tilted, so eye level sits low and verticals stay true.
	_camera.set_frustum(K, Vector2(0.0, (EYE - 0.5) * K), 1.0, 12000.0)
	_camera.cull_mask = LAND | SCENE | SKY
	_camera.environment = Environment.new()
	_camera.environment.background_mode = Environment.BG_COLOR
	_vp.add_child(_camera)
	_camera.current = true

	_back = MeshInstance3D.new()
	_back.mesh = QuadMesh.new()
	_back.position = Vector3(0, CAM, -11000)
	_solid(_back, "horizon_back", SKY)
	_back.material_override.set_shader_parameter("sky_tex", _sky_vp.get_texture())
	_water_grid = _grid(150, 260, Rect2(0, 0, 1, 1))


func _water(layer: int) -> MeshInstance3D:
	var surface := MeshInstance3D.new()
	surface.mesh = _water_grid
	surface.custom_aabb = AABB(Vector3(-9000, -10, -9000), Vector3(18000, 20, 9010))
	_solid(surface, "horizon_lake", layer)
	surface.material_override.set_shader_parameter("sky_tex", _sky_vp.get_texture())
	return surface


func _build_ocean() -> void:
	_ocean_vp = SubViewport.new()
	_ocean_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_ocean_vp.world_3d = _vp.world_3d
	add_child(_ocean_vp)
	var camera := _camera.duplicate() as Camera3D
	camera.cull_mask = SKY | SEA
	_ocean_vp.add_child(camera)
	camera.current = true
	_ocean = _water(SEA)
	_ocean.material_override.set_shader_parameter("ocean", true)
	RenderingServer.global_shader_parameter_set("ocean_frame", _ocean_vp.get_texture())


func _build_island() -> void:
	_mirror_vp = SubViewport.new()
	_mirror_vp.transparent_bg = true
	_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mirror_vp.world_3d = _vp.world_3d
	# Added before the scene, so it's ready for the lake the same frame.
	add_child(_mirror_vp)
	move_child(_mirror_vp, _vp.get_index())
	_mirror_camera = Camera3D.new()
	_mirror_camera.position = Vector3(0, -CAM, 0)
	_mirror_camera.set_frustum(MIRROR_TALL, Vector2(0.0, MIRROR_LOW + MIRROR_TALL * 0.5), 1.0, 400.0)
	_mirror_camera.cull_mask = LAND | MIRRORED
	_mirror_vp.add_child(_mirror_camera)
	_mirror_camera.current = true

	_lake = _water(SCENE)
	_lake.material_override.set_shader_parameter("mirror_tex", _mirror_vp.get_texture())
	var hill := MeshInstance3D.new()
	hill.mesh = _grid(190, 120, Rect2(0, 0, 1, 1))
	hill.custom_aabb = ISLAND
	_solid(hill, "horizon_hill", LAND)
	_grass = _lawn(BLADES, SCENE)
	_mirror_grass = _lawn(MIRROR_BLADES, MIRRORED)
	RenderingServer.global_shader_parameter_set("sky_frame", _vp.get_texture())


func _solid(node: GeometryInstance3D, shader: String, layer: int) -> void:
	node.layers = layer
	node.material_override = _material(shader)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(node)


func _lawn(count: int, layer: int) -> MultiMeshInstance3D:
	var lawn := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _blade()
	mm.instance_count = count
	lawn.multimesh = mm
	lawn.custom_aabb = ISLAND
	_solid(lawn, "horizon_grass", layer)
	lawn.material_override.set_shader_parameter("blades", float(count))
	return lawn


## A flat sheet of w by h cells over `area` (x, z), its place in it as UV.
func _grid(w: int, h: int, area: Rect2) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	# Nearest rows first: what they hide is never shaded.
	for j in h + 1:
		for i in w + 1:
			var uv := Vector2(float(i) / w, float(j) / h)
			var p := area.position + uv * area.size
			verts.append(Vector3(p.x, 0, p.y))
			uvs.append(uv)
			if i < w and j < h:
				var a := j * (w + 1) + i
				idx.append_array([a, a + 1, a + w + 1, a + 1, a + w + 2, a + w + 1])
	return _mesh(verts, uvs, idx)


## One blade of grass: a strip that narrows to a point. UV.x is across it,
## UV.y from root to tip.
func _blade() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var steps := [0.0, 0.3, 0.58, 0.82]
	for s: float in steps:
		for x in 2:
			verts.append(Vector3(x, s, 0))
			uvs.append(Vector2(x, s))
	verts.append(Vector3(0.5, 1, 0))
	uvs.append(Vector2(0.5, 1))
	for j in steps.size() - 1:
		var a := j * 2
		idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	idx.append_array([6, 7, 8])
	return _mesh(verts, uvs, idx)


func _mesh(verts: PackedVector3Array, uvs: PackedVector2Array, idx: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _resize() -> void:
	if _vp == null:
		return
	var s := Vector2(get_tree().root.size)
	if s.x < 64.0 or s.y < 36.0:
		s = Vector2(1920, 1080)
	if _eco():
		s = (s * minf(1.0, minf(1600.0 / s.x, 900.0 / s.y))).round()
	# Keep the desktop at its chosen resolution. Small live cards share the
	# same sky, but need only a fraction of the water and meadow pixels.
	var preview := (s * minf(1.0, PREVIEW_HEIGHT / s.y)).round()
	_size = s if _desktop in [HORIZON, OCEAN] else preview
	var aspect := s.x / s.y
	_sky_vp.size = Vector2i(_size)
	_sky_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_air.size = _size
	for i in _clouds.size():
		var c: Array = CLOUDS[i]
		var top := EYE - float(c[2]) / K
		_clouds[i].position = Vector2(0.0, top * _size.y)
		_clouds[i].size = Vector2(_size.x, (float(c[2]) - float(c[1])) / K * _size.y)
	(_back.mesh as QuadMesh).size = Vector2(aspect, 1.0) * K * 11000.0 * 2.0
	if _show_ocean:
		_ocean_vp.size = Vector2i(s if _desktop == OCEAN else preview)
		_ocean.material_override.set_shader_parameter("px", K / _ocean_vp.size.y)
	if _show_island:
		var small := _desktop != HORIZON
		_vp.size = Vector2i(preview if small else s)
		_vp.msaa_3d = Viewport.MSAA_2X if small or _eco() else Viewport.MSAA_4X
		var blades := ECO_BLADES if _eco() else BLADES
		_set_blades(_grass, 16000 if small else blades)
		_set_blades(_mirror_grass, 6000 if small else MIRROR_BLADES)
		var tall := maxf(_vp.size.y * 0.5 * MIRROR_TALL / K, 16.0)
		_mirror_vp.size = Vector2i(int(tall * aspect * K / MIRROR_TALL), int(tall))
		_mirror_grass.material_override.set_shader_parameter("px", K / _vp.size.y * 2.0)
		for n: GeometryInstance3D in [_grass, _lake]:
			n.material_override.set_shader_parameter("px", K / _vp.size.y)
	for m in _mats:
		m.set_shader_parameter("hz_aspect", aspect)
	_since = 1.0
	_preview_time = 1.0


func _set_blades(grass: MultiMeshInstance3D, count: int) -> void:
	grass.multimesh.visible_instance_count = count
	grass.material_override.set_shader_parameter("blades", float(count))


func _drift_clouds() -> void:
	for i in _clouds.size():
		var c: Array = CLOUDS[i]
		# Nearer bands pass faster.
		var moved := _drift * BREEZE / (float(c[0]) * K * SPAN)
		_clouds[i].material.set_shader_parameter("phase", fposmod(float(c[3]) - moved, 1.0))


## The light for this hour. "auto" crosses from one light to the next in the
## middle of the gap between them, keeping colours vivid on the way (sky blue
## and sunset orange would average to grey).
func _light(hour := -1.0) -> void:
	var light := str(Settings.get_value("wallpaper_light"))
	var a := light
	var b := light
	var k := 0.0
	if not LIGHTS.has(light):
		if hour < 0.0:
			var t := Time.get_time_dict_from_system()
			hour = float(t["hour"]) + float(t["minute"]) / 60.0 + float(t["second"]) / 3600.0
		a = "night"
		b = "night"
		for i in Wallpaper.KEYS.size() - 1:
			var ka: Array = Wallpaper.KEYS[i]
			var kb: Array = Wallpaper.KEYS[i + 1]
			if hour >= float(ka[0]) and hour <= float(kb[0]):
				a = str(ka[1])
				b = str(kb[1])
				k = (hour - float(ka[0])) / maxf(float(kb[0]) - float(ka[0]), 0.001)
				break
	k = smoothstep(0.2, 0.8, k)
	var la: Dictionary = LIGHTS[a]
	var lb: Dictionary = LIGHTS[b]
	var p := {
		"hz_clear": _clear_sky,
		"hz_sun": (la["sun"] as Vector3).lerp(lb["sun"], k),
		"hz_amb": (la["amb"] as Vector3).lerp(lb["amb"], k),
		"hz_mood": (la["mood"] as Vector3).lerp(lb["mood"], k),
		"hz_sun_dir": (la["dir"] as Vector3).lerp(lb["dir"], k).normalized(),
	}
	for n: String in ["zenith", "mid", "low"]:
		var c := vivid_mix(la[n], lb[n], k).srgb_to_linear()
		p["hz_" + n] = Vector3(c.r, c.g, c.b)
	# Sun and moon trade places halfway, faded out as they do; by day the
	# sun only climbs out of the picture.
	if "night" in [a, b] and a != b:
		p["hz_sun_uv"] = la["uv"] if k < 0.5 else lb["uv"]
		p["hz_orb"] = smoothstep(0.0, 0.7, absf(k * 2.0 - 1.0))
	else:
		p["hz_sun_uv"] = (la["uv"] as Vector2).lerp(lb["uv"], k)
		p["hz_orb"] = 1.0
	_stars = (p["hz_mood"] as Vector3).z > 0.01
	_sky_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	for m in _mats:
		for key: String in p:
			m.set_shader_parameter(key, p[key])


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
		d *= minf(lerpf(ca, cb, k) / cur, 3.0)
	return Color(clampf(lc + d.x, 0.0, 1.0), clampf(lc + d.y, 0.0, 1.0), clampf(lc + d.z, 0.0, 1.0))


static func _lum(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114
