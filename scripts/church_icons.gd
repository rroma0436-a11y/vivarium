extends RefCounted
## Ікони в церкві: на іконостасі й довкола на стінах, лампадки, доріжка (викликається з bazaar.gd: _church_extras).

const ICON_DIR := "res://assets/textures/icons/icon_%s.jpg"
# [назва файлу, висота (м), x, z, поворот (куди дивиться ікона: +z = 0, -z = PI, +x = PI/2, -x = -PI/2), на іконостасі?]
const CHURCH_ICONS := [
	["bogorodytsia2", 2.0, -1.85, -2.14, 0.0, true],            # іконостас: Богородиця — Спас — Миколай
	["spas", 2.0, 0.0, -2.14, 0.0, true],
	["mykolay", 2.0, 1.85, -2.14, 0.0, true],
	["mykhail", 1.9, -5.2, -3.7, 0.0, false],                   # задня стіна по боках від іконостаса
	["georgiy", 1.75, 5.2, -3.7, 0.0, false],
	["ioann1", 1.8, -7.7, -2.5, PI / 2.0, false],               # ліва стіна
	["troitsia", 1.7, -7.7, 0.0, PI / 2.0, false],
	["pokrova", 1.8, -7.7, 2.5, PI / 2.0, false],
	["ioann2", 1.8, 7.7, -2.5, -PI / 2.0, false],               # права стіна
	["voskresinnia", 1.45, 7.7, 0.0, -PI / 2.0, false],
	["bogorodytsia1", 1.8, 7.7, 2.5, -PI / 2.0, false],
	["rizdvo", 1.75, -4.2, 3.7, PI, false],                     # стіна з дверима: по обидва боки від входу
	["panteleimon", 1.75, 4.2, 3.7, PI, false],
]


static func build(ch: Node3D, floor_y: float) -> void:
	var holder := Node3D.new()
	holder.name = "Ікони"
	ch.add_child(holder)
	var gold := Util.mat(Color(0.82, 0.6, 0.22), 0.35, 0.65)
	var wood := Util.mat(Color(0.3, 0.17, 0.08), 0.8)
	var flame := Util.mat(Color(1.0, 0.55, 0.15), 0.4, 0.0, Color(1.0, 0.55, 0.15), 3.0)
	for it in CHURCH_ICONS:
		var path: String = ICON_DIR % it[0]
		if not ResourceLoader.exists(path):
			continue
		var tex: Texture2D = load(path)
		var h: float = it[1]
		var w: float = h * float(tex.get_width()) / float(tex.get_height())
		var on_screen: bool = it[5]
		var n := Node3D.new()
		n.name = "Ікона_" + String(it[0])
		holder.add_child(n)
		n.position = Vector3(float(it[2]), floor_y + (1.4 if on_screen else 1.9), float(it[3]))
		n.rotation.y = float(it[4])
		# золота рамка під іконою, сама ікона — з фото (трохи світиться, ніби її освітлюють свічки)
		n.add_child(Util.box(Vector3(w + 0.1, h + 0.1, 0.05), gold, Vector3(0, 0, 0.025)))
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(w, h)
		q.mesh = qm
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.roughness = 0.5
		m.emission_enabled = true
		m.emission_texture = tex
		m.emission_energy_multiplier = 0.3
		q.material_override = m
		q.position = Vector3(0, 0, 0.054)
		n.add_child(q)
		if not on_screen:
			# поличка й лампадка під іконою
			n.add_child(Util.box(Vector3(minf(w * 0.8, 1.2), 0.05, 0.24), wood, Vector3(0, -h * 0.5 - 0.16, 0.12)))
			var lp := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.055
			sm.height = 0.11
			lp.mesh = sm
			lp.material_override = flame
			lp.position = Vector3(0, -h * 0.5 - 0.09, 0.16)
			n.add_child(lp)
	for g in holder.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).visibility_range_end = 35.0
		(g as GeometryInstance3D).visibility_range_end_margin = 6.0
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# червона доріжка від дверей до іконостаса з золотою облямівкою
	var carpet := Util.mat(Color(0.5, 0.06, 0.07), 0.95)
	var trim := Util.mat(Color(0.85, 0.65, 0.25), 0.6, 0.3)
	var cz := (3.6 + -1.8) * 0.5
	var cl := 3.6 + 1.8
	var y0 := floor_y + 0.02
	for part in [[carpet, 1.5, 0.0], [trim, 0.1, -0.8], [trim, 0.1, 0.8]]:
		var c := Util.box(Vector3(part[1], 0.012, cl), part[0], Vector3(part[2], y0 + (0.004 if part[0] == trim else 0.0), cz))
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.visibility_range_end = 35.0
		holder.add_child(c)
