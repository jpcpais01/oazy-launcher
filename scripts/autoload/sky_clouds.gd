extends Node
## Horizon (wallpaper style 9), drawn offscreen so the wallpaper itself, and
## every glass panel that mirrors it, only read one finished picture.
##
## Two passes. The sky: clear air, cirrus, stars, the mountains across the
## water, and eight drifting cumulus clouds. Clouds and mountains were
## sculpted and lit offline (tools/horizon), each keeping noon sun, low sun
## and sky light apart, so they're tinted live for any hour yet cost one
## texture read. Then a small 3D scene in front of it: the lake mirroring
## that sky, the hill, and its meadow of real grass blades bending in the
## wind, all placed and moved by the vertex shader.
##
## It's only built once something shows Horizon, and only runs while it does:
## the desktop wallpaper, or a Horizon preview card in Settings (they call
## hold/release).

const STYLE := 9
const DIR := "res://assets/horizon/"
## Frames a second at most; eco effects go slower, with less grass.
const FULL_HZ := 60.0
const ECO_HZ := 24.0
const BLADES := 170000
const ECO_BLADES := 70000
const FLOWERS := 620
## Seconds before the shaders' clock wraps (HZ_WRAP in the shaders).
const WRAP := 1024.0
## The camera, as in shaders/horizon.gdshaderinc.
const K := 0.85
const EYE := 0.64
const CAM := 10.0

## The clouds, farthest first: texture, place across (screen heights from the
## middle), how high the base sits over the horizon, width, air in front.
const CLOUDS := [
	[6, 0.02, 0.040, 0.38, 0.62],
	[7, 0.60, 0.046, 0.42, 0.60],
	[4, -0.42, 0.054, 0.34, 0.52],
	[5, 0.22, 0.064, 0.32, 0.45],
	[3, 1.00, 0.074, 0.42, 0.36],
	[2, -0.74, 0.092, 0.56, 0.22],
	[1, 0.66, 0.128, 0.72, 0.12],
	[0, -0.13, 0.142, 0.78, 0.06],
]
## Screen heights a second a cloud drifts, per unit of height over the
## horizon: nearer clouds pass faster.
const DRIFT := 0.014

## Each hour's light. Sky colours as seen; sun and sky light are strengths.
const LIGHTS := {
	"day": {"zenith": Color("155fb8"), "mid": Color("4a9ce2"), "low": Color("c2e2f6"),
		"sun": Vector3(1.42, 1.33, 1.16), "amb": Vector3(0.36, 0.50, 0.70), "mood": Vector3(1, 0, 0),
		"dir": Vector3(0.42, 0.78, 0.46), "uv": Vector2(1.04, -0.12)},
	"dawn": {"zenith": Color("4c7dbd"), "mid": Color("b9b4d0"), "low": Color("ffd9b0"),
		"sun": Vector3(1.75, 1.12, 0.66), "amb": Vector3(0.36, 0.37, 0.50), "mood": Vector3(0, 1, 0),
		"dir": Vector3(0.80, 0.34, -0.34), "uv": Vector2(0.915, 0.55)},
	"dusk": {"zenith": Color("333f80"), "mid": Color("b56f94"), "low": Color("ffb173"),
		"sun": Vector3(1.80, 0.88, 0.42), "amb": Vector3(0.30, 0.27, 0.44), "mood": Vector3(0, 1, 0),
		"dir": Vector3(0.80, 0.30, -0.34), "uv": Vector2(0.915, 0.556)},
	"night": {"zenith": Color("050b20"), "mid": Color("122650"), "low": Color("35568a"),
		"sun": Vector3(0.20, 0.27, 0.42), "amb": Vector3(0.045, 0.075, 0.155), "mood": Vector3(0, 0, 1),
		"dir": Vector3(0.30, 0.62, -0.5), "uv": Vector2(0.44, 0.17)},
}

var _sky_vp: SubViewport
var _air: ColorRect
var _range: TextureRect
var _clouds: Array[TextureRect] = []
var _vp: SubViewport
var _camera: Camera3D
var _back: MeshInstance3D
var _grass: MultiMeshInstance3D
## Every material in the scene: they all share the hour's light.
var _mats: Array[ShaderMaterial] = []
var _holds := 0
var _on := false
var _since := 1.0
var _light_t := 0.0
var _clock := 0.0
## How far the breeze has carried the clouds, in seconds.
var _drift := 0.0
var _size := Vector2(1920, 1080)


func _ready() -> void:
	get_tree().root.size_changed.connect(_resize)
	Settings.changed.connect(func(key: String, _v: Variant) -> void:
		if key in ["wallpaper", "wallpaper_light", "effects"]:
			_refresh()
			if key == "effects":
				_resize()
	)
	Music.toggled.connect(func(_on_: bool) -> void: _refresh())
	_refresh()


## A Horizon preview is showing: keep the scene running.
func hold() -> void:
	_holds += 1
	_refresh()


func release() -> void:
	_holds = maxi(_holds - 1, 0)
	_refresh()


func _refresh() -> void:
	_on = _holds > 0 or (not Music.on and Wallpaper.style_index(str(Settings.get_value("wallpaper"))) == STYLE)
	set_process(_on)
	if _on:
		if _vp == null:
			_build()
		_since = 1.0
		_light()


func _process(delta: float) -> void:
	_since += delta
	_light_t -= delta
	if _since < 1.0 / (ECO_HZ if _eco() else FULL_HZ) - 0.002:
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
	_place_clouds()
	_sky_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _eco() -> bool:
	return Settings.get_value("effects") == "eco"


func _material(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % path)
	m.set_shader_parameter("hz_noise", load(DIR + "noise.png"))
	_mats.append(m)
	return m


func _build() -> void:
	_sky_vp = SubViewport.new()
	_sky_vp.disable_3d = true
	_sky_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_sky_vp)
	_air = ColorRect.new()
	_air.material = _material("horizon_sky")
	_sky_vp.add_child(_air)
	for i in CLOUDS.size():
		var c: Array = CLOUDS[i]
		var t := TextureRect.new()
		t.texture = load(DIR + "cloud_%d.png" % c[0])
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		var m := _material("horizon_cloud")
		m.set_shader_parameter("air", c[4])
		m.set_shader_parameter("seed", 0.137 * i)
		t.material = m
		_sky_vp.add_child(t)
		_clouds.append(t)
	_range = TextureRect.new()
	_range.texture = load(DIR + "range_colour.png")
	_range.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_range.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var rm := _material("horizon_range")
	rm.set_shader_parameter("light_tex", load(DIR + "range_light.png"))
	_range.material = rm
	_sky_vp.add_child(_range)

	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_camera = Camera3D.new()
	_camera.position = Vector3(0, CAM, 0)
	# Off-centre, not tilted, so eye level sits low and verticals stay true.
	_camera.set_frustum(K, Vector2(0.0, (EYE - 0.5) * K), 1.0, 12000.0)
	_camera.environment = Environment.new()
	_camera.environment.background_mode = Environment.BG_COLOR
	_vp.add_child(_camera)
	_camera.current = true

	_back = MeshInstance3D.new()
	_back.mesh = QuadMesh.new()
	_back.position = Vector3(0, CAM, -11000)
	_solid(_back, "horizon_back")
	var lake := MeshInstance3D.new()
	lake.mesh = _grid(1, 1, Rect2(-14000, -10500, 28000, 10460))
	_solid(lake, "horizon_lake")
	for m: ShaderMaterial in [_back.material_override, lake.material_override]:
		m.set_shader_parameter("sky_tex", _sky_vp.get_texture())
	var hill := MeshInstance3D.new()
	hill.mesh = _grid(140, 190, Rect2(0, 0, 1, 1))
	hill.custom_aabb = AABB(Vector3(-300, -80, -200), Vector3(600, 160, 220))
	_solid(hill, "horizon_hill")

	_grass = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _blade()
	mm.instance_count = BLADES
	_grass.multimesh = mm
	_grass.custom_aabb = hill.custom_aabb
	_solid(_grass, "horizon_grass")
	var flowers := MultiMeshInstance3D.new()
	var fm := MultiMesh.new()
	fm.transform_format = MultiMesh.TRANSFORM_3D
	fm.mesh = _grid(1, 1, Rect2(0, 0, 1, 1))
	fm.instance_count = FLOWERS
	flowers.multimesh = fm
	flowers.custom_aabb = hill.custom_aabb
	_solid(flowers, "horizon_flower")
	RenderingServer.global_shader_parameter_set("sky_frame", _vp.get_texture())
	_resize()


func _solid(node: GeometryInstance3D, shader: String) -> void:
	node.material_override = _material(shader)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(node)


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
	_size = s
	var aspect := s.x / s.y
	_vp.size = Vector2i(s)
	_vp.msaa_3d = Viewport.MSAA_2X if _eco() else Viewport.MSAA_4X
	_sky_vp.size = Vector2i(s)
	_air.size = s
	# The mountains' strip is 3456x320, drawn for a screen 1440 tall.
	var u := s.y / 1440.0
	_range.size = Vector2(3456, 320) * u
	_range.position = Vector2((s.x - _range.size.x) * 0.5, s.y * (EYE + 0.0015) - _range.size.y)
	(_back.mesh as QuadMesh).size = Vector2(aspect, 1.0) * K * 11000.0 * 2.0
	var blades := ECO_BLADES if _eco() else BLADES
	# Wider screens see more hill.
	_grass.multimesh.visible_instance_count = blades
	_grass.material_override.set_shader_parameter("blades", float(blades))
	_grass.material_override.set_shader_parameter("px", K / s.y)
	for m in _mats:
		m.set_shader_parameter("hz_aspect", aspect)
	_since = 1.0


func _place_clouds() -> void:
	var half := _size.x / _size.y * 0.5
	for i in CLOUDS.size():
		var c: Array = CLOUDS[i]
		var t := _clouds[i]
		var w: float = c[3]
		var h := w * t.texture.get_height() / t.texture.get_width()
		# Off one side, back on the other.
		var edge := maxf(half, 0.9) + w * 0.5 + 0.06
		var x := fposmod(float(c[1]) + _drift * DRIFT * float(c[2]) + edge, edge * 2.0) - edge
		t.size = Vector2(w, h) * _size.y
		t.position = Vector2(half + x - w * 0.5, EYE - float(c[2]) - h) * _size.y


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
