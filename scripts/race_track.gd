extends Node3D
## Автодром «Диво-Гран-прі»: велика замкнена траса (≈3,7 км) із бордюрами, відбійниками, стартовою аркою,
## трибуною, пітом і лісом навколо. Стоїть далеко від села (CENTER), тому не чіпає ні дерев, ні річки, ні хат.
## Тут же — фізика авто (drive), таймер кола, найкраще коло й напис-швидкість на екрані.
## Координати траси — локальні (x, z) відносно CENTER; «ліворуч» від напряму їзди — +нормаль.

signal hit(speed: float)

const CENTER := Vector3(3000.0, 0.0, 3000.0)
const CTRL := [Vector2(-250, -350), Vector2(200, -350), Vector2(550, -340), Vector2(700, -250), Vector2(720, -80),
	Vector2(600, 20), Vector2(520, 150), Vector2(560, 300), Vector2(450, 400), Vector2(250, 380), Vector2(100, 300),
	Vector2(-50, 380), Vector2(-250, 420), Vector2(-450, 340), Vector2(-600, 200), Vector2(-580, 20), Vector2(-450, -80),
	Vector2(-480, -230), Vector2(-400, -330)]
const ROAD_W := 10.0                 # ширина асфальту
const KERB_W := 1.0                  # червоно-білий бордюр з кожного боку
const LIM := 20.0                    # відстань від осі до відбійника
const STEP := 5.0                    # крок вибірки осі, м
const ROAD_Y := 0.08                 # висота асфальту над травою (проти мерехтіння на відстані)
const START_IDX := 10                # стартова лінія — десятий крок від початку осі
const PIT_BACK := 6                  # пit-майданчик — на стільки кроків до старту
const V_MAX := 36.0                  # м/с (≈130 км/год)
const V_BOOST := 46.0                # з «»» (≈165 км/год)
const V_GRASS := 12.0                # по траві
const ACC := 13.0
const BRAKE := 26.0
const COAST := 3.0
const ARCADE_L := 2.4                # «колісна база» для повороту
const A_LAT := 22.0                  # межа бічного прискорення: швидше — знесе назовні

var pts := PackedVector2Array()
var tans := PackedVector2Array()
var nrms := PackedVector2Array()
var cum := PackedFloat32Array()
var length := 0.0
var built := false
var hud_ref: Node = null            # hud гри — для повідомлень про кола

var lap := 0
var lap_t := 0.0
var best := -1.0
var speed := 0.0

var _timing := false
var _sectors := 0
var _ps_prev := -1
var _hint := -1
var _touch := false
var _hit_cd := 0.0
var _font: Font
var _layer: CanvasLayer
var _lbl_speed: Label
var _lbl_lap: Label
var _lbl_best: Label
var _fade: ColorRect


# ------------------------------------------------------------------ побудова
func build() -> void:
	if built:
		return
	built = true
	_font = load("res://assets/fonts/DejaVuSans-Bold.ttf")
	_sample()
	_make_ground()
	_make_road()
	_make_walls()
	_make_start()
	_make_stand()
	_make_pit()
	_make_trees()
	_make_hud()


func _sample() -> void:
	var dense := PackedVector2Array()
	var n := CTRL.size()
	for i in n:
		var p0: Vector2 = CTRL[(i - 1 + n) % n]
		var p1: Vector2 = CTRL[i]
		var p2: Vector2 = CTRL[(i + 1) % n]
		var p3: Vector2 = CTRL[(i + 2) % n]
		for k in 40:
			var t := float(k) / 40.0
			dense.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	var dl := PackedFloat32Array()
	var acc := 0.0
	for i in dense.size():
		dl.append(acc)
		acc += dense[i].distance_to(dense[(i + 1) % dense.size()])
	var total := acc
	var cnt := int(total / STEP)
	var seg := total / float(cnt)
	var j := 0
	for k in cnt:
		var s := float(k) * seg
		while j < dense.size() - 1 and dl[j + 1] <= s:
			j += 1
		var nxt := (j + 1) % dense.size()
		var span := (dl[j + 1] if j + 1 < dense.size() else total) - dl[j]
		var u := (s - dl[j]) / maxf(span, 0.0001)
		pts.append(dense[j].lerp(dense[nxt], u))
		cum.append(s)
	length = total
	for i in cnt:
		var tv := (pts[(i + 1) % cnt] - pts[(i - 1 + cnt) % cnt]).normalized()
		tans.append(tv)
		nrms.append(Vector2(tv.y, -tv.x))


func _frame(i: int, off: float, y := 0.0) -> Transform3D:
	## Система координат у точці осі: +Z — уздовж траси, +X — ліворуч.
	var n := pts.size()
	i = ((i % n) + n) % n
	var p := pts[i] + nrms[i] * off
	var th := atan2(tans[i].x, tans[i].y)
	return Transform3D(Basis(Vector3.UP, th), Vector3(p.x, y, p.y))


func _tex_asphalt() -> ImageTexture:
	var w := 128
	var h := 128
	var img := Image.create(w, h, true, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in h:
		for x in w:
			var g := 0.21 + rng.randf() * 0.045
			var c := Color(g, g, g * 1.04)
			var u := float(x) / float(w)
			if (u > 0.035 and u < 0.055) or (u > 0.945 and u < 0.965):
				c = Color(0.92, 0.92, 0.9)                       # крайові лінії
			elif u > 0.488 and u < 0.512 and float(y) / float(h) < 0.4:
				c = Color(0.92, 0.92, 0.9)                       # пунктир посередині
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _tex_stripes() -> ImageTexture:
	var img := Image.create(1, 2, false, Image.FORMAT_RGB8)
	img.set_pixel(0, 0, Color(0.85, 0.12, 0.1))
	img.set_pixel(0, 1, Color(0.96, 0.96, 0.96))
	return ImageTexture.create_from_image(img)


func _tex_checker() -> ImageTexture:
	var img := Image.create(8, 2, false, Image.FORMAT_RGB8)
	for y in 2:
		for x in 8:
			img.set_pixel(x, y, Color.WHITE if (x + y) % 2 == 0 else Color(0.05, 0.05, 0.05))
	return ImageTexture.create_from_image(img)


func _mat_tex(tex: Texture2D, nearest := false, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if nearest:
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


func _vtx(st: SurfaceTool, p: Vector3, uv: Vector2) -> void:
	st.set_normal(Vector3.UP)
	st.set_uv(uv)
	st.add_vertex(p)


func _ribbon(a: float, b: float, y: float, mat: Material, vscale: float) -> MeshInstance3D:
	## Смуга вздовж осі від відступу a до b (ліворуч +). Текстура: u — упоперек, v — уздовж (вscale метрів на повторення).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var seg := length / float(n)
	for i in n:
		var j := (i + 1) % n
		var pa := pts[i] + nrms[i] * a
		var pb := pts[i] + nrms[i] * b
		var qa := pts[j] + nrms[j] * a
		var qb := pts[j] + nrms[j] * b
		var v0 := cum[i] / vscale
		var v1 := v0 + seg / vscale
		var A := Vector3(pa.x, y, pa.y)
		var B := Vector3(pb.x, y, pb.y)
		var C := Vector3(qa.x, y, qa.y)
		var D := Vector3(qb.x, y, qb.y)
		_vtx(st, A, Vector2(0, v0))
		_vtx(st, B, Vector2(1, v0))
		_vtx(st, D, Vector2(1, v1))
		_vtx(st, A, Vector2(0, v0))
		_vtx(st, D, Vector2(1, v1))
		_vtx(st, C, Vector2(0, v1))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _make_ground() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 3600)
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = load("res://assets/textures/grass.jpg")
	gm.uv1_scale = Vector3(500, 450, 1)
	gm.roughness = 1.0
	var g := MeshInstance3D.new()
	g.mesh = pm
	g.material_override = gm
	g.position = Vector3(60, 0, 35)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)


func _make_road() -> void:
	var half := ROAD_W * 0.5
	add_child(_ribbon(-half, half, ROAD_Y, _mat_tex(_tex_asphalt()), 32.0))
	var km := _mat_tex(_tex_stripes(), true, 0.7)
	add_child(_ribbon(half, half + KERB_W, ROAD_Y + 0.02, km, 2.4))
	add_child(_ribbon(-half - KERB_W, -half, ROAD_Y + 0.02, km, 2.4))


func _make_walls() -> void:
	## Червоно-білі відбійники з обох боків (стінка 1,1 м): за ними — ліс і трибуна.
	var km := _mat_tex(_tex_stripes(), true, 0.7)
	for side in [LIM, -LIM]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := pts.size()
		var seg := length / float(n)
		for i in n:
			var j := (i + 1) % n
			var pa: Vector2 = pts[i] + nrms[i] * side
			var qa: Vector2 = pts[j] + nrms[j] * side
			var v0 := cum[i] / 2.4
			var v1 := v0 + seg / 2.4
			var A0 := Vector3(pa.x, 0.0, pa.y)
			var A1 := Vector3(pa.x, 1.1, pa.y)
			var B0 := Vector3(qa.x, 0.0, qa.y)
			var B1 := Vector3(qa.x, 1.1, qa.y)
			_vtx(st, A0, Vector2(0, v0))
			_vtx(st, A1, Vector2(1, v0))
			_vtx(st, B1, Vector2(1, v1))
			_vtx(st, A0, Vector2(0, v0))
			_vtx(st, B1, Vector2(1, v1))
			_vtx(st, B0, Vector2(0, v1))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = km
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _label(text: String, size: int, color: Color, pos: Vector3, rot_y := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = color
	l.outline_size = 8
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.position = pos
	l.rotation.y = rot_y
	return l


func _gate(i: int, col: Color, text: String, wide := false) -> void:
	## Арка над трасою: два стовпи й балка з написом (на обидва боки).
	var f := _frame(i, 0.0)
	var g := Node3D.new()
	g.transform = f
	add_child(g)
	var half := ROAD_W * 0.5 + KERB_W + 0.6
	var m := Util.mat(col, 0.5)
	var h := 6.0 if wide else 5.0
	for s in [half, -half]:
		g.add_child(Util.box(Vector3(0.7, h, 0.7), m, Vector3(s, h * 0.5, 0)))
	g.add_child(Util.box(Vector3(half * 2.0 + 0.7, 1.2, 0.7), m, Vector3(0, h + 0.1, 0)))
	g.add_child(_label(text, 90 if wide else 60, Color.WHITE, Vector3(0, h + 0.1, 0.4)))
	g.add_child(_label(text, 90 if wide else 60, Color.WHITE, Vector3(0, h + 0.1, -0.4), PI))


func _make_start() -> void:
	# шахова лінія старту/фінішу
	var f := _frame(START_IDX, 0.0, ROAD_Y + 0.05)
	var cm := _mat_tex(_tex_checker(), true, 0.8)
	var q := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(ROAD_W, 2.0)
	q.mesh = pl
	q.material_override = cm
	q.transform = f           # PlaneMesh: x — упоперек траси (10 м, 8 клітинок), z — уздовж (2 м, два ряди)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(q)
	_gate(START_IDX, Color(0.15, 0.15, 0.2), "СТАРТ  •  ФІНІШ", true)
	var n := pts.size()
	for s in 3:
		var gi := (START_IDX + int(n * float(s + 1) / 4.0)) % n
		_gate(gi, Color(0.8, 0.2, 0.15) if s != 1 else Color(0.15, 0.4, 0.8), "СЕКТОР %d" % (s + 2))


func _make_stand() -> void:
	## Трибуна ліворуч від старту (за відбійником): чотири ряди сидінь.
	var f := _frame(START_IDX + 8, LIM + 6.0)
	var g := Node3D.new()
	g.transform = f
	add_child(g)
	var conc := Util.mat(Color(0.55, 0.55, 0.58), 0.9)
	var seats := [Util.mat(Color(0.2, 0.4, 0.8), 0.8), Util.mat(Color(0.9, 0.75, 0.15), 0.8), Util.mat(Color(0.85, 0.25, 0.2), 0.8), Util.mat(Color(0.3, 0.7, 0.4), 0.8)]
	for k in 4:
		var h := 1.2 * float(k + 1)
		var x := 2.2 * float(k)
		g.add_child(Util.box(Vector3(2.2, h, 90.0), conc, Vector3(x, h * 0.5, 0)))
		g.add_child(Util.box(Vector3(1.4, 0.18, 90.0), seats[k], Vector3(x - 0.2, h + 0.09, 0)))
	var roof := Util.mat(Color(0.9, 0.9, 0.92), 0.7)
	g.add_child(Util.box(Vector3(11.0, 0.3, 92.0), roof, Vector3(4.4, 7.6, 0)))
	for z in [-44.0, 0.0, 44.0]:
		g.add_child(Util.box(Vector3(0.4, 7.4, 0.4), conc, Vector3(9.6, 3.7, z)))
	g.add_child(_label("ДИВО-ГРАН-ПРІ", 120, Color(1, 0.9, 0.3), Vector3(-0.2, 9.6, 0), -PI * 0.5))


func _pit_frame() -> Transform3D:
	return _frame(START_IDX - PIT_BACK, LIM * 0.62, ROAD_Y)


func _make_pit() -> void:
	var f := _frame(START_IDX - PIT_BACK, LIM * 0.62, 0.0)
	var pad := Util.box(Vector3(7.0, 0.06, 16.0), Util.mat(Color(0.3, 0.3, 0.32), 0.95), Vector3(0, 0.03, 0))
	pad.transform = f * pad.transform
	add_child(pad)
	var sign_f := f * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-3.4, 2.4, 0))
	var sg := _label("ПІТ-СТОП", 80, Color(1, 1, 1), Vector3.ZERO)
	sg.transform = sign_f
	add_child(sg)


func _dist_to_axis(p: Vector2, stride := 4) -> float:
	var best_d := 1e18
	var i := 0
	while i < pts.size():
		best_d = minf(best_d, p.distance_squared_to(pts[i]))
		i += stride
	return sqrt(best_d)


func _make_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var trunk_m := CylinderMesh.new()
	trunk_m.top_radius = 0.22
	trunk_m.bottom_radius = 0.3
	trunk_m.height = 2.4
	trunk_m.radial_segments = 6
	var crown_m := CylinderMesh.new()
	crown_m.top_radius = 0.0
	crown_m.bottom_radius = 2.0
	crown_m.height = 6.0
	crown_m.radial_segments = 8
	var spots: Array = []
	var tries := 0
	while spots.size() < 520 and tries < 5000:
		tries += 1
		var p := Vector2(rng.randf_range(-720.0, 840.0), rng.randf_range(-460.0, 540.0))
		if _dist_to_axis(p) > 48.0:
			spots.append(p)
	var tm := MultiMesh.new()
	tm.transform_format = MultiMesh.TRANSFORM_3D
	tm.mesh = trunk_m
	tm.instance_count = spots.size()
	var cm := MultiMesh.new()
	cm.transform_format = MultiMesh.TRANSFORM_3D
	cm.mesh = crown_m
	cm.instance_count = spots.size()
	for i in spots.size():
		var s := rng.randf_range(0.8, 1.5)
		var p: Vector2 = spots[i]
		tm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), Vector3(p.x, 1.2 * s, p.y)))
		cm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), Vector3(p.x, (2.4 + 3.0) * s - 0.3, p.y)))
	var t1 := MultiMeshInstance3D.new()
	t1.multimesh = tm
	t1.material_override = Util.mat(Color(0.35, 0.22, 0.12), 0.95)
	var t2 := MultiMeshInstance3D.new()
	t2.multimesh = cm
	t2.material_override = Util.mat(Color(0.14, 0.42, 0.18), 0.9)
	t1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(t1)
	add_child(t2)


# ------------------------------------------------------------------ екран: швидкість, коло, найкращий час
func _make_hud() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 3
	_layer.visible = false
	add_child(_layer)
	_lbl_lap = _hud_label(34, Control.PRESET_CENTER_TOP, Vector2(0, 14))
	_lbl_best = _hud_label(26, Control.PRESET_CENTER_TOP, Vector2(0, 58))
	_lbl_speed = _hud_label(50, Control.PRESET_CENTER_BOTTOM, Vector2(0, -150))
	var fl := CanvasLayer.new()
	fl.layer = 60
	add_child(fl)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0.0
	fl.add_child(_fade)


func _hud_label(sz: int, preset: int, off: Vector2) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(l)
	l.set_anchors_and_offsets_preset(preset)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	if preset == Control.PRESET_CENTER_BOTTOM:
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l.offset_top += off.y
	l.offset_bottom += off.y
	return l


func show_hud(on: bool) -> void:
	if _layer:
		_layer.visible = on


func fade_out(secs := 0.45) -> void:
	if _fade == null:
		return
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, secs)
	await tw.finished


func fade_in(secs := 0.6) -> void:
	if _fade == null:
		return
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 0.0, secs)
	await tw.finished


func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


func _hud_update() -> void:
	if _lbl_speed == null:
		return
	_lbl_speed.text = "%d км/год" % int(absf(speed) * 3.6)
	if _timing:
		_lbl_lap.text = "Коло %d   %s" % [lap, _fmt(lap_t)]
	else:
		_lbl_lap.text = "Проїдь лінію старту — і час піде!"
	_lbl_best.text = ("Найкраще коло: " + _fmt(best)) if best > 0.0 else ""


# ------------------------------------------------------------------ положення на трасі, кола
func nearest(p: Vector2, hint: int) -> Dictionary:
	## Найближча точка осі: індекс сегмента, точка, напрям, «ліва» нормаль і відхилення d (ліворуч +).
	var n := pts.size()
	var best_d := 1e18
	var bi := 0
	var bt := 0.0
	var lo := 0
	var cnt := n
	if hint >= 0:
		lo = hint - 30
		cnt = 61
	for k in cnt:
		var i := (((lo + k) % n) + n) % n
		var sa := pts[i]
		var sb := pts[(i + 1) % n]
		var ab := sb - sa
		var t := clampf((p - sa).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d2 := p.distance_squared_to(sa + ab * t)
		if d2 < best_d:
			best_d = d2
			bi = i
			bt = t
	var ea := pts[bi]
	var eb := pts[(bi + 1) % n]
	var c := ea.lerp(eb, bt)
	var tn := (eb - ea).normalized()
	var nr := Vector2(tn.y, -tn.x)
	return {"i": bi, "c": c, "t": tn, "n": nr, "d": (p - c).dot(nr)}


func _update_laps(idx: int, delta: float) -> void:
	var n := pts.size()
	var ps := (idx - START_IDX + n) % n
	if _ps_prev >= 0:
		if _ps_prev > int(n * 0.85) and ps < int(n * 0.15):
			_cross_start()
		elif _ps_prev < int(n * 0.15) and ps > int(n * 0.85):
			_sectors = 0                                  # поїхав задом — не зараховуємо
	_ps_prev = ps
	for s in 3:
		var thr := int(float(n) * float(s + 1) / 4.0)
		if ps >= thr and ps < thr + int(n * 0.12):
			_sectors |= (1 << s)
	if _timing:
		lap_t += delta


func _cross_start() -> void:
	if not _timing:
		_timing = true
		lap = 1
		lap_t = 0.0
		_sectors = 0
		_say("Поїхали! Коло 1", 2.0)
	elif _sectors == 7:
		var t := lap_t
		var rec := best < 0.0 or t < best
		if rec:
			best = t
		_say("Коло %d: %s%s" % [lap, _fmt(t), "  — найкраще!" if rec else ""], 3.5)
		lap += 1
		lap_t = 0.0
		_sectors = 0
	else:
		_say("Коло не зараховано — проїдь усі сектори!", 3.0)
		lap_t = 0.0
		_sectors = 0


func _say(text: String, secs: float) -> void:
	if hud_ref and hud_ref.has_method("toast"):
		hud_ref.toast(text, secs)


# ------------------------------------------------------------------ авто: постановка й фізика
func place_at_pit(c: Node3D) -> void:
	## Авто стоїть на піт-майданчику: кожне — на своєму місці (meta «slot»), лицем уздовж траси.
	var f := _pit_frame()
	f = f * Transform3D(Basis.IDENTITY, Vector3(0, 0, -3.8 if int(c.get_meta("slot", 0)) == 0 else 3.8))
	c.global_transform = Transform3D(f.basis, CENTER + f.origin)
	speed = 0.0
	_hint = START_IDX - PIT_BACK
	_ps_prev = -1
	_timing = false
	lap = 0
	lap_t = 0.0
	_sectors = 0
	_touch = false
	_hud_update()


func climb_point() -> Vector3:
	## Де стоїть Ніка біля авто (у системі авто): ліворуч від кокпіту.
	return Vector3(0.85, 0.0, -0.24)


func drive(c: Node3D, joy: Vector2, fast: bool, delta: float) -> float:
	## Один крок їзди: газ/гальмо, кермо, трава, відбійник, кола. Повертає швидкість (м/с).
	_hit_cd = maxf(0.0, _hit_cd - delta)
	var rel := c.global_position - CENTER
	var pl := Vector2(rel.x, rel.z)
	var q := nearest(pl, _hint)
	_hint = q["i"]
	var ad := absf(float(q["d"]))
	var grass := ad > ROAD_W * 0.5 + KERB_W
	var thr := joy.y
	var vmax := (V_BOOST if fast else V_MAX) * float(c.speed_k)
	if grass:
		vmax = minf(vmax, V_GRASS)
	if thr > 0.1:
		if speed < vmax:
			speed += ACC * float(c.acc_k) * (1.0 - maxf(speed, 0.0) / vmax) * thr * delta + 1.5 * delta
		else:
			speed = move_toward(speed, vmax, 14.0 * delta)
	elif thr < -0.1:
		if speed > 0.5:
			speed -= BRAKE * (-thr) * delta
		else:
			speed = move_toward(speed, -8.0 * (-thr), 6.0 * delta)
	else:
		speed = move_toward(speed, 0.0, COAST * delta)
		if absf(speed) < 0.3:
			speed = 0.0
	if grass and speed > V_GRASS:
		speed = move_toward(speed, V_GRASS, 14.0 * delta)
	var maxst := 0.55 / (1.0 + absf(speed) / 9.0)
	var st := -clampf(joy.x, -1.0, 1.0) * maxst
	var yr := speed * tan(st) / ARCADE_L
	var lim_rate := A_LAT * float(c.grip_k) / maxf(absf(speed), 1.0)
	yr = clampf(yr, -lim_rate, lim_rate)
	c.rotation.y = wrapf(c.rotation.y + yr * delta, -PI, PI)
	var fwd := Vector2(sin(c.rotation.y), cos(c.rotation.y))
	pl += fwd * speed * delta
	# відбійник: стінка, об яку б'ємося й ковзаємо вздовж
	q = nearest(pl, _hint)
	_hint = q["i"]
	var d: float = q["d"]
	var wall := LIM - 0.9
	if absf(d) > wall:
		var sg := signf(d)
		pl = Vector2(q["c"]) + Vector2(q["n"]) * sg * wall
		var tn: Vector2 = q["t"]
		var th := atan2(tn.x, tn.y)
		if cos(wrapf(c.rotation.y - th, -PI, PI)) < 0.0:
			th += PI
		var sin_a := absf(sin(wrapf(c.rotation.y - th, -PI, PI)))      # 0 — ковзаємо вздовж стінки, 1 — б'ємося лобом
		if not _touch:
			_touch = true
			speed *= lerpf(1.0, 0.45, minf(sin_a * 2.0, 1.0))
			if absf(speed) > 4.0 and sin_a > 0.2 and _hit_cd <= 0.0:
				_hit_cd = 1.5
				hit.emit(speed)
		speed = move_toward(speed, 0.0, (2.0 + 22.0 * sin_a) * delta)
		c.rotation.y = lerp_angle(c.rotation.y, th, minf(1.0, 4.0 * delta))
	else:
		_touch = false
	c.global_position = CENTER + Vector3(pl.x, ROAD_Y, pl.y)
	var vis := -clampf(joy.x, -1.0, 1.0) * 0.45 / (1.0 + absf(speed) / 25.0)
	c.ride_anim(speed, vis, delta)
	_update_laps(int(q["i"]), delta)
	_hud_update()
	return speed
