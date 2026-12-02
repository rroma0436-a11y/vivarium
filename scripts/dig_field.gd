extends Node3D
## Земля, яку можна копати й насипати: сітка висот, що змінюється ківшем екскаватора (excavator.gd).
## "soil" — ділянка для копання (яма лишається, викопана земля — насипом), "gravel" — гора щебню (брати й насипати).
## Прямокутники збігаються з вирізами в шейдері землі (world.gd, «дивитись DigField»).

const SOIL_RECT := Rect2(-80.0, 60.0, 16.0, 12.0)         # за фермою, ~56 м на схід від воріт-забору (x = −128)
const GRAVEL_RECT := Rect2(-106.0, 60.0, 12.0, 12.0)      # щебінь — осторонь, ~22 м на захід від ями
const CELL := 0.3

static var all: Array = []

var kind := "soil"
var rect := Rect2()
var floor_h := -1.7
var max_h := 2.2
var lim := 0.8                                   # найкрутіший схил (м на м)
var nx := 0
var nz := 0
var sx := CELL
var sz := CELL
var h := PackedFloat32Array()
var _pos := PackedVector3Array()
var _col := PackedColorArray()
var _nrm := PackedVector3Array()
var _idx := PackedInt32Array()
var _mesh := ArrayMesh.new()
var _dirty := false
var _i0 := 0
var _i1 := 0
var _j0 := 0
var _j1 := 0
var _t := 0.0


static func at(x: float, z: float):
	for f in all:
		if is_instance_valid(f) and f.rect.has_point(Vector2(x, z)):
			return f
	return null


static func _hash(i: int, j: int) -> float:
	return fposmod(sin(float(i) * 127.1 + float(j) * 311.7) * 43758.5453, 1.0)


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


func setup(k: String, r: Rect2) -> void:
	kind = k
	rect = r
	name = "Dig_" + k
	if k == "gravel":
		floor_h = 0.0
		max_h = 3.6
		lim = 0.75
	else:
		floor_h = -1.7
		max_h = 2.2
		lim = 0.8
	nx = int(round(r.size.x / CELL)) + 1
	nz = int(round(r.size.y / CELL)) + 1
	sx = r.size.x / float(nx - 1)
	sz = r.size.y / float(nz - 1)
	position = Vector3(r.position.x + r.size.x * 0.5, 0.0, r.position.y + r.size.y * 0.5)
	h.resize(nx * nz)
	_pos.resize(nx * nz)
	_col.resize(nx * nz)
	_nrm.resize(nx * nz)
	var hx := r.size.x * 0.5
	var hz := r.size.y * 0.5
	for j in nz:
		for i in nx:
			var x := -hx + i * sx
			var z := -hz + j * sz
			var v := j * nx + i
			var hh := 0.0
			if k == "gravel":
				var d := Vector2(x, z).length()
				var noise := 0.1 * (sin(x * 1.7 + 0.5) + sin(z * 2.3) + sin((x + z) * 1.1))
				hh = maxf(0.0, 3.0 * (1.0 - d / 5.0) + noise * clampf(1.0 - d / 5.0, 0.0, 1.0))
			h[v] = hh
	_idx.resize((nx - 1) * (nz - 1) * 6)
	var q := 0
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			_idx[q] = a
			_idx[q + 1] = a + 1
			_idx[q + 2] = a + nx
			_idx[q + 3] = a + 1
			_idx[q + 4] = a + nx + 1
			_idx[q + 5] = a + nx
			q += 6
	_refresh(0, nx - 1, 0, nz - 1)
	_upload()
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = _material()
	mi.name = "Surface"
	add_child(mi)
	if k == "soil":
		_stakes()


func _material() -> ShaderMaterial:
	## Трава — та сама, що на землі (шовчика нема); ґрунт чи щебінь — лише там, де поверхню змінено (альфа вершини).
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
uniform vec3 grass_a : source_color = vec3(0.26, 0.45, 0.15);
uniform vec3 grass_b : source_color = vec3(0.4, 0.56, 0.21);
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float use_tex = 0.0;
uniform float grain_k = 0.4;
varying vec3 wp;
float hh(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float nz(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hh(i), hh(i + vec2(1.0, 0.0)), f.x), mix(hh(i + vec2(0.0, 1.0)), hh(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float n = nz(p * 0.18) * 0.55 + nz(p * 0.7) * 0.3 + nz(p * 3.0) * 0.15;
	vec3 g = mix(grass_a, grass_b, n);
	vec3 gt = texture(grass_tex, p / 3.2).rgb;
	g = mix(g, g * gt / vec3(0.325, 0.494, 0.141), use_tex * 0.9);
	float gr = hh(floor(p * 14.0 + wp.y * 5.0));
	float gr2 = hh(floor(p * 4.0 + wp.y * 2.0));
	vec3 m = COLOR.rgb * (1.0 - grain_k * 0.5 + grain_k * (0.65 * gr + 0.35 * gr2));
	ALBEDO = mix(g, m, COLOR.a);
	ROUGHNESS = 1.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	if ResourceLoader.exists("res://assets/textures/grass.jpg"):
		m.set_shader_parameter("grass_tex", load("res://assets/textures/grass.jpg"))
		m.set_shader_parameter("use_tex", 1.0)
	m.set_shader_parameter("grain_k", 0.55 if kind == "gravel" else 0.3)
	return m


func _hg(i: int, j: int) -> float:
	return h[clampi(j, 0, nz - 1) * nx + clampi(i, 0, nx - 1)]


func _refresh(i0: int, i1: int, j0: int, j1: int) -> void:
	## Перерахувати вершини, нормалі й колір у ділянці (+1 клітинка для нормалей).
	var hx := rect.size.x * 0.5
	var hz := rect.size.y * 0.5
	for j in range(maxi(j0 - 1, 0), mini(j1 + 1, nz - 1) + 1):
		for i in range(maxi(i0 - 1, 0), mini(i1 + 1, nx - 1) + 1):
			var v := j * nx + i
			var hv := h[v]
			_pos[v] = Vector3(-hx + i * sx, hv, -hz + j * sz)
			var dhx := (_hg(i + 1, j) - _hg(i - 1, j)) / (2.0 * sx)
			var dhz := (_hg(i, j + 1) - _hg(i, j - 1)) / (2.0 * sz)
			_nrm[v] = Vector3(-dhx, 1.0, -dhz).normalized()
			var n := _hash(i, j)
			var c: Color
			if kind == "gravel":
				c = Color(0.5, 0.5, 0.48).lerp(Color(0.68, 0.67, 0.64), clampf(hv / 2.5, 0.0, 1.0))
				c *= 0.9 + 0.2 * n
			else:
				c = Color(0.4, 0.3, 0.18).lerp(Color(0.22, 0.14, 0.09), clampf(-hv / 1.5, 0.0, 1.0))
				if hv > 0.05:
					c = c.lerp(Color(0.52, 0.38, 0.24), clampf(hv / 0.4, 0.0, 1.0))
				c *= 0.9 + 0.2 * n
			c.a = clampf((hv - 0.03) / 0.27, 0.0, 1.0) if kind == "gravel" else clampf((absf(hv) - 0.02) / 0.1, 0.0, 1.0)
			_col[v] = c


func _upload() -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _pos
	arr[Mesh.ARRAY_NORMAL] = _nrm
	arr[Mesh.ARRAY_COLOR] = _col
	arr[Mesh.ARRAY_INDEX] = _idx
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


func _mark(i0: int, i1: int, j0: int, j1: int) -> void:
	if _dirty:
		_i0 = mini(_i0, i0)
		_i1 = maxi(_i1, i1)
		_j0 = mini(_j0, j0)
		_j1 = maxi(_j1, j1)
	else:
		_i0 = i0
		_i1 = i1
		_j0 = j0
		_j1 = j1
		_dirty = true


func _process(delta: float) -> void:
	if not _dirty:
		return
	_t += delta
	if _t < 0.1:
		return
	_t = 0.0
	_dirty = false
	_refresh(_i0, _i1, _j0, _j1)
	_upload()


func _range(lx: float, lz: float, r: float) -> Array:
	var hx := rect.size.x * 0.5
	var hz := rect.size.y * 0.5
	return [clampi(int(floor((lx - r + hx) / sx)), 0, nx - 1), clampi(int(ceil((lx + r + hx) / sx)), 0, nx - 1),
		clampi(int(floor((lz - r + hz) / sz)), 0, nz - 1), clampi(int(ceil((lz + r + hz) / sz)), 0, nz - 1)]


func _edge(x: float, z: float) -> float:
	## 0 на краю ділянки … 1 далі метра від краю (край тримається на рівні землі, щоб не було щілини).
	var hx := rect.size.x * 0.5
	var hz := rect.size.y * 0.5
	return clampf(minf(hx - absf(x), hz - absf(z)) / 1.0, 0.0, 1.0)


func height_at(wx: float, wz: float) -> float:
	var hx := rect.size.x * 0.5
	var hz := rect.size.y * 0.5
	var fx := clampf((wx - position.x + hx) / sx, 0.0, float(nx - 1) - 0.001)
	var fz := clampf((wz - position.z + hz) / sz, 0.0, float(nz - 1) - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := lerpf(_hg(i, j), _hg(i + 1, j), tx)
	var b := lerpf(_hg(i, j + 1), _hg(i + 1, j + 1), tx)
	return lerpf(a, b, tz)


func carve(p: Vector3, tip_y: float, radius := 0.9) -> void:
	## Ківш (зуби на висоті tip_y) зрізає землю довкола p.
	var lx := p.x - position.x
	var lz := p.z - position.z
	var rg := _range(lx, lz, radius)
	var hx := rect.size.x * 0.5
	var hz := rect.size.y * 0.5
	var changed := false
	for j in range(rg[2], rg[3] + 1):
		for i in range(rg[0], rg[1] + 1):
			var x := -hx + i * sx
			var z := -hz + j * sz
			var d2 := (x - lx) * (x - lx) + (z - lz) * (z - lz)
			if d2 > radius * radius:
				continue
			var t := sqrt(d2) / radius
			var target := tip_y + t * t * 0.35
			var v := j * nx + i
			var nh := minf(h[v], target)
			nh = lerpf(h[v], nh, _edge(x, z))
			nh = maxf(nh, floor_h)
			if nh < h[v] - 0.0005:
				h[v] = nh
				changed = true
	if changed:
		_relax(rg[0], rg[1], rg[2], rg[3])


func bump(p: Vector3, amount: float) -> void:
	## Висипана з ковша земля / щебінь лягає насипом.
	var lx := p.x - position.x
	var lz := p.z - position.z
	var rg := _range(lx, lz, 2.0)
	var hx := rect.size.x * 0.5
	var hz := rect.size.y * 0.5
	for j in range(rg[2], rg[3] + 1):
		for i in range(rg[0], rg[1] + 1):
			var x := -hx + i * sx
			var z := -hz + j * sz
			var d2 := (x - lx) * (x - lx) + (z - lz) * (z - lz)
			if d2 > 4.0:
				continue
			var v := j * nx + i
			h[v] = minf(h[v] + amount * 0.45 * exp(-d2 / 1.1) * _edge(x, z), max_h)
	_relax(rg[0], rg[1], rg[2], rg[3])


func _relax(i0: int, i1: int, j0: int, j1: int) -> void:
	## Осипання: занадто круті схили розсипаються до природного кута.
	i0 = maxi(i0 - 2, 0)
	i1 = mini(i1 + 2, nx - 1)
	j0 = maxi(j0 - 2, 0)
	j1 = mini(j1 + 2, nz - 1)
	var l := lim * CELL
	for _it in 3:
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				for w in [Vector2i(i + 1, j), Vector2i(i, j + 1)]:
					if w.x >= nx or w.y >= nz:
						continue
					var a := j * nx + i
					var b: int = w.y * nx + w.x
					if i == 0 or j == 0 or w.x == nx - 1 or w.y == nz - 1 or i == nx - 1 or j == nz - 1:
						continue
					var d := h[a] - h[b]
					if absf(d) > l:
						var m := (absf(d) - l) * 0.25 * signf(d)
						h[a] -= m
						h[b] += m
	_mark(i0, i1, j0, j1)


func _stakes() -> void:
	## Чотири дерев'яні кілочки по кутах ділянки.
	var wood := Util.mat(Color(0.5, 0.35, 0.2), 0.95)
	var hx := rect.size.x * 0.5 - 0.25
	var hz := rect.size.y * 0.5 - 0.25
	var n := 0
	for c in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 1.0, 0.08)
		var m := MeshInstance3D.new()
		m.mesh = bm
		m.material_override = wood
		m.position = Vector3(c.x, 0.4, c.y)
		m.rotation = Vector3(0.05 * (n - 1.5), 0.6 * n, -0.04 * (n % 2 * 2 - 1))
		m.name = "Stake%d" % n
		add_child(m)
		n += 1
