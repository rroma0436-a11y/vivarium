extends Node3D
## Базар за річкою (зроблено в Blender, файл Базар.blend): два ряди ларьків із продавцями й товаром,
## дві вулиці хат із меблями, дерев'яна церква в кінці проходу, криниці, лавки, ліхтарі.
## Усе стоїть так само, як у Blender; головний прохід — продовження дороги від мосту (x = 0).
## Двері хат, ларьків, церкви й ворота дворів відчиняються, коли поруч Ніка.
## Стіни, ларьки й паркани тверді для Ніки (шар WALLS), підлога хат і ганки — шар FLOOR.

const DIR := "res://assets/models/bazaar/%s.glb"
# точка Blender (0, 0) у світі гри; вісь X Blender (прохід між ларьками) дивиться на північ, до мосту
const ORIGIN := Vector3(-3.06, 0, 197.0)
const AREA := Rect2(-74.0, 106.0, 141.0, 134.0)          # x, z — уся територія базару
const WALLS := 1 << 17
const FLOOR := 1 << 16

var root: Node3D
var walls: StaticBody3D
var floors: StaticBody3D
var buildings: Array = []        # {node, box (AABB у системі вузла), roofs: [MeshInstance3D], kind}
var doors: Array = []            # {node, base, open_to, angle, open, pos}
var sellers: Array = []          # [вузол, AnimationPlayer]
var map_houses: Array = []       # [x, z] для мапи
var map_road_pts: Array = []     # точки доріг базару для мапи [x, z]
var inside = null                # будівля, в якій зараз Ніка (або null)
var clinic                       # медпункт на краю нового села (clinic.gd)
var forester: ForesterHut        # будинок лісника в північному лісі й сам лісник
var village_spots: Array = []    # хати старого села: [позиція у світі, поворот (рад), зелена?]
static var extra_areas: Array = []   # Rect2 довкола хат старого села (там теж діють стіни й підлога)
var kid_sd: Dictionary = {}      # Андрійко (син молочниці), якщо є в грі
var lesya_sd: Dictionary = {}    # Леся (дівчина з другої вулиці), якщо є в грі
var _acc := 0.0
var _me := Vector3.INF           # де зараз Ніка (для гри в наздоганяйки)
var mill_parts: Array = []      # млин: [вузол, вісь, швидкість]

# продавці: файл, позиція в Blender (x, y), поворот (рад, навколо Z Blender), слова
const SELLERS := [
	["bz_seller_bread", Vector2(5.0, -0.2), "Ковбаска домашня, сальце — пробуй!", "sausage"],
	["bz_seller_m1", Vector2(9.5, -0.2), "Сокири, молотки, граблі, а ще сідла й вуздечки — на все господарство!", "tools"],
	["bz_seller_w2", Vector2(14.0, -0.2), "Льодяники, пряники, цукерочки!", "sweets"],
	["bz_seller_bread", Vector2(18.5, -0.2), "Свіжий хліб, тільки з печі!", "bread"],
	["bz_seller_girl", Vector2(9.5, -6.12), "Яблучка, груші, сливи — солоденькі!", "fruit"],
]
# продавці-моделі з Meshy (assets/models/<id>.glb): id, ларьок (Blender x, y), зріст, слова, товар
const FOLK_SELLERS := [
	["verka", Vector2(5.0, -6.12), 1.6, "Трави лікувальні — ромашка, м'ята, чебрець!", "herbs"],
	["vakula", Vector2(23.0, -0.2), 1.8, "Риба свіжа, щойно з річки!", "fish"],
	["tymofii", Vector2(18.5, -6.12), 1.7, "Мед липовий і гречаний — з власної пасіки!", "honey"],
	["motria", Vector2(14.0, -6.12), 1.6, "Молочко, сир, сметана — від своєї корівки!", "dairy"],
	["zakhar", Vector2(23.0, -6.12), 1.75, "Рушники, хустки, полотно — своєї роботи!", "towels"],
]
# Андрійко — син молочниці Мотрі: живе з нею в одній хаті, цілий день бігає базаром і вулицями, гуляє з сусідами
const KID_ID := "andriyko"
const KID_NAME := "Андрійко"
const KID_H := 1.3                  # зріст у грі, м
const KID_RUN := 2.9                # біг, м/с
const KID_WALK := 1.3               # крок удома, м/с
const KID_TAG := 1.9                # біг у наздоганяйки (Ніка бігає 2.2 — наздожене)
const KID_LINES := ["Привіт, Ніко! Побігли наввипередки?", "Я Андрійко! Моя мама — молочниця Мотря.", "Дивись, як я вмію бігати!",
	"Ой, щойно мало не збив кошика з яблуками!"]
const KID_TALK := [
	["Привіт, Андрійку! Чого ти такий швидкий?", "Бо я щоранку наввипередки з півнем бігаю! Поки що він виграє…"],
	["А мама дозволяє тобі бігати базаром?", "Дозволяє, тільки щоб до вечері був удома. А ввечері — сметана з хлібом!"],
	["Що ти найбільше любиш на базарі?", "Пряники! І коли дядько Захар розказує, що означає кожен візерунок на рушнику."],
	["Допомагаєш мамі в ларьку?", "Аякже! Глечики ношу. Один раз мало не впустив — але ж не впустив!"],
	["А ти бачив дракона над селом?", "Ага! Як він пролітає — усі кури одразу під лавку!"],
	["Тобі подобається жити біля базару?", "Ще й як! Зранку півні, потім гамір, а пахне — аж слинка тече!"],
]
const KID_CANDY := ["Дякую, Ніко! Смакота!", "О, льодяник! Це ж мій улюблений!", "Ого, цукерка! Мамі не кажи, що я до обіду солодке їм!"]
const KID_CHAT := ["А я бігаю швидше за всіх!", "А у нас півень кривий на одне око!", "Дайте цукерочку!", "А мама пиріжки пече!",
	"Побігли наввипередки?", "Бачили, який у нас півень?"]
const PRIEST_LINES := ["Мир вам! Заходь, дитино, тут завжди раді.", "Добрі справи роби щодня — і на душі буде світло.",
	"У неділю приходь на службу з дідусем і бабусею!", "Бережи рідних і допомагай їм — то найкраща молитва."]
# товар кожного продавця: [назва, ціна, що це (Util.thing)]
const GOODS := {
	"sausage": [["Ковбаса домашня", 10, "sausage"], ["Кільце ковбаси", 12, "sausage"], ["Сосиски", 6, "sausage"], ["Сало", 8, "salo"], ["Шинка", 12, "ham"]],
	"tools": [["Сокира", 15, "axe"], ["Молоток", 8, "hammer"], ["Граблі", 10, "rake"], ["Лопата", 10, "shovel"], ["Вила", 10, "fork"], ["Сапа", 9, "hoe"]],
	"sweets": [["Льодяник", 2, "candy"], ["Пряник", 3, "gingerbread"], ["Цукерки", 4, "sweets"], ["Печиво", 3, "gingerbread"], ["Бублик", 2, "bun"], ["Рогалик", 3, "bun"]],
	"bread": [["Хлібина", 5, "bread"], ["Паляниця", 6, "bread"], ["Батон", 4, "baton"], ["Булочка", 2, "bun"]],
	"fruit": [["Яблука червоні", 3, "apple"], ["Яблука зелені", 3, "apple"], ["Груші", 3, "pear"], ["Сливи", 2, "plum"]],
	"herbs": [["Ромашка", 2, "chamomile"], ["М'ята", 2, "mint"], ["Чебрець", 3, "thyme"]],
	"fish": [["Короп", 12, "carp"], ["Щука", 15, "pike"], ["Тараня", 6, "taranya"]],
	"honey": [["Банка меду", 10, "honey"], ["Медові соти", 8, "honeycomb"]],
	"dairy": [["Глечик молока", 4, "milk"], ["Сир домашній", 8, "cheese"], ["Сметана", 6, "smetana"], ["Масло вершкове", 7, "butter"], ["Яйця домашні", 5, "eggs"]],
	"towels": [["Рушник вишитий", 12, "towel"], ["Хустка", 9, "kerchief"], ["Рулон полотна", 15, "fabric"]],
}
# хто торгує в ларьку (ім'я в діалозі)
const SELLER_NAMES := {"sausage": "Продавець ковбас", "tools": "Продавець інструментів", "sweets": "Продавчиня солодощів",
	"bread": "Пекар", "fruit": "Продавчиня фруктів", "herbs": "Вєрка", "fish": "Вакула", "honey": "Тимофій",
	"dairy": "Молочниця Мотря", "towels": "Продавець рушників Захар"}
# «Поговорити»: [що каже герой, що відповідає продавець]
const SELLER_TALK := {
	"sausage": [["Добрий день! А ковбаска своя?", "Своя, домашня! Сам коптив на вишневих трісках."], ["Як торгівля сьогодні?", "Добре, Ніко! Люди сальце розбирають швидше, ніж я нарізаю."]],
	"tools": [["Добрий день! А сокири гострі?", "Як бритва! Тільки обережно — це не іграшка."], ["А що найбільше купують?", "Граблі й лопати — весна ж, усі на городах."]],
	"sweets": [["Добрий день! А пряники свіжі?", "Сьогодні вранці пекла! З медом і корицею."], ["Які цукерки найсмачніші?", "Льодяники-півники! Діти їх найбільше люблять."]],
	"bread": [["Добрий день! Як смачно пахне!", "Хліб тільки з печі, ще теплий! Хлібина — 5 грн."], ["Ви рано встаєте?", "До світанку! Поки тісто підійде, поки піч натоплю…"]],
	"fruit": [["Добрий день! Яблучка свої?", "Із нашого саду! Солоденькі, соковиті."], ["А груші вже стиглі?", "Стиглі-престиглі! Бери, не пошкодуєш."]],
	"herbs": [["Добрий день, Вєрко! Від чого ромашка?", "Від застуди й від смутку, дитино. Заваришся — і на душі тепло."], ["Де ви збираєте трави?", "На луках за річкою, поки роса не зійшла."]],
	"fish": [["Добрий день, Вакуло! Сьогодні добре ловилося?", "Ще й як! Коропа такого витяг — ледь удержав!"], ["А щука кусається?", "Ого, ще й як! Зуби в неї гострі, мов голки."]],
	"honey": [["Добрий день, Тимофію! Мед свій?", "Зі своєї пасіки! Липовий і гречаний."], ["Бджоли не кусаються?", "Як їх не дратувати — то й не кусаються. Бджілка — трудівниця!"]],
	"dairy": [["Добрий день, Мотре! Молоко свіже?", "Сьогодні вранці доїла! Ще тепле, пахне травами."], ["А сир який?", "Домашній, на заквасці. Бабуся така сама рецепт передала — ложка стоїть!"],
		["А це ваш синочок бігає?", "Мій Андрійко, шибеник! Цілий день по базару носиться, лише до вечері додому."]],
	"towels": [["Добрий день, Захаре! Рушники самі вишивали?", "Самі, Ніко! Дружина візерунок малює, а я нитки підбираю."], ["А для чого той рушник?", "На хлібину зустрічати гостей, на ікону, та й до весілля. Рушник — то оберіг у хаті."]],
}
const SHOP_ASK := {
	"sausage": "Добрий день, Ніко! Ковбаски, сальця чи шинки?",
	"tools": "Що шукаєш, господине? Сокиру, граблі, лопату?",
	"sweets": "Солоденького хочеш? Льодяники, пряники!",
	"bread": "Свіжий хліб! Паляницю чи булочку?",
	"fruit": "Яблучка, груші, сливи — вибирай!",
	"herbs": "Яку травичку тобі? Ромашку, м'яту чи чебрець?",
	"fish": "Коропа, щуку чи тараньки?",
	"honey": "Медку? Баночку чи соти?",
	"dairy": "Молочка, сиру, сметани? Усе свіженьке!",
	"towels": "Рушничок, хустку чи полотна відміряти?",
}
const SELLER_FILE_POS := {"bz_seller_bread": Vector2(18.5, -0.2), "bz_seller_m1": Vector2(9.5, -0.2),
	"bz_seller_w2": Vector2(14.0, -0.2), "bz_seller_girl": Vector2(9.5, -6.12)}
# хлопець-продавець: рухи з Blender (Idle — стоїть, Talk — говорить руками, Wave — махає, Give — подає товар)
const STUDENT_LINES := ["Хліба? Цукерок? Підходь ближче!", "Я після школи тут торгую!", "Гарного дня, Ніко!", "Кажуть, над селом літає дракон!"]


static func to_world(bx: float, by: float) -> Vector3:
	## Точка з Blender (x, y) → світ гри.
	return ORIGIN + Vector3(-by, 0, -bx)


static func in_area(p: Vector3) -> bool:
	if AREA.has_point(Vector2(p.x, p.z)):
		return true
	for r in extra_areas:
		if (r as Rect2).has_point(Vector2(p.x, p.z)):
			return true
	return false


func build() -> void:
	root = Node3D.new()
	root.name = "BazaarRoot"
	root.position = ORIGIN
	root.rotation.y = PI / 2.0
	add_child(root)
	walls = _body("BazaarWalls", WALLS)
	floors = _body("BazaarFloors", FLOOR)
	for f in ["bz_misc", "bz_fence", "bz_stalls", "bz_houses", "bz_goods", "bz_mill"]:
		if not ResourceLoader.exists(DIR % f):
			continue
		var n: Node3D = load(DIR % f).instantiate()
		n.name = f
		root.add_child(n)
		if f == "bz_misc":
			# лавки з Blender вгрузли в землю й лежали в траві, як дошки — прибрано (лавочки тепер біля хат)
			for c in n.find_children("Лавка*", "", true, false):
				c.get_parent().remove_child(c)
				c.free()
		if f == "bz_stalls":
			var fs := n.find_child("Продавець_Риба", true, false)
			if fs:
				fs.get_parent().remove_child(fs)
				fs.free()
		if f == "bz_mill":
			var mn := n.get_node_or_null("Млин") as Node3D
			if mn:     # на вершині пагорба (замість вітряка), входом до дороги
				var hw := Vector3(Util.HILL_C.x, Util.HILL_H - 0.1, Util.HILL_C.y)
				mn.position = Vector3(-(hw.z - ORIGIN.z), hw.y, hw.x - ORIGIN.x)
				mn.rotation = Vector3(0, atan2(0.4472136, 0.8944272) - PI / 2.0, 0)
	_remove_old_goods()
	for s in SELLERS:
		_add_seller(s[0], s[1], s[2])
		if not sellers.is_empty():
			var sd: Dictionary = sellers[sellers.size() - 1]
			sd["shop"] = s[3]
			sd["voice"] = "bz_" + String(s[3])
			var at: Vector2 = s[1]
			sd["front"] = to_world(at.x, at.y + (-1.75 if at.y > -3.0 else 1.75))     # де стати покупцеві (у проході)
			sd["greet_t"] = 0.0
	for s in FOLK_SELLERS:
		var at: Vector2 = s[1]
		var sd := _add_folk(s[0], root, Vector3(at.x, 0, -at.y), 0.0 if at.y > -3.0 else PI, s[2], s[3])
		if not sd.is_empty():
			sd["shop"] = s[4]
			sd["front"] = to_world(at.x, at.y + (-1.75 if at.y > -3.0 else 1.75))
			sd["greet_t"] = 0.0
	_tack_stall()
	_make_village_huts()
	_village_props()
	_stall_trees()
	_setup_meshes()
	_setup_buildings()
	_collect_roads()
	_add_sheds()
	_setup_routes()
	_make_villagers()
	_make_boy()
	_make_lesya()
	_make_wives()
	_make_matushka()
	_make_kostyk()
	forester = ForesterHut.new()
	forester.build(self)
	clinic = preload("res://scripts/clinic.gd").new()
	clinic.build(self)


func _add_sheds() -> void:
	## Сарай діда, стайня й корівник — теж «будівлі»: Ніка заходить, камера — зсередини, світло вмикається.
	var wo = get_parent()
	var lists: Array = []
	if wo and "walk_in" in wo:
		lists.append(wo.walk_in)
	if wo and "world" in wo and wo.world and "walk_in" in wo.world:
		lists.append(wo.world.walk_in)
	for l in lists:
		for e in l:
			var n: Node3D = e[0]
			var box: AABB = e[1]
			buildings.append({"node": n, "kind": "shed", "roofs": [], "box": box, "name": String(n.name), "furn": []})
			var wb := AABB(n.global_transform * box.position, Vector3.ZERO)
			for i in 8:
				wb = wb.expand(n.global_transform * box.get_endpoint(i))
			# поле навколо — ширше за кола-перешкоди стаєнь і корівників (радіус 4,6 м), інакше Ніку виштовхує ще перед дверима
			extra_areas.append(Rect2(wb.position.x - 3.2, wb.position.z - 3.2, wb.size.x + 6.4, wb.size.z + 6.4))


func _make_village_huts() -> void:
	## Хати старого села: копії базарних хат (стіни, піч, стіл, лава, ліжко, двері), без воріт двору.
	## Хата обернена ганком до вулиці й відсунута на 1 м назад від центру садиби.
	extra_areas.clear()
	var hs: Node3D = root.get_node_or_null("bz_houses")
	if hs == null:
		return
	var parent_t: Transform3D = root.transform * hs.transform
	var k := 0
	for sp in village_spots:
		var src := hs.get_node_or_null("Хата_Зелена" if sp[2] else "Хата") as Node3D
		if src == null:
			continue
		var h := src.duplicate() as Node3D
		for c in h.get_children():
			var cn := String(c.name)
			if cn.contains("Ворота") or cn.contains("Калітка"):
				h.remove_child(c)
				c.free()
		k += 1
		h.name = "Село_Хата_%d" % k
		var bs := Basis(Vector3.UP, float(sp[1]))
		var pos: Vector3 = sp[0]
		var w := Transform3D(bs * Basis(Vector3.UP, PI / 2.0), pos + bs * Vector3(0, 0, -1.0))
		h.transform = parent_t.affine_inverse() * w
		hs.add_child(h)
		village_nodes.append([h, sp])
		# зона, де діють стіни й підлога хати (замість кіл-перешкод відкритого світу)
		var a := pos + bs * Vector3(-6.9, 0, -6.9)
		var b := pos + bs * Vector3(6.9, 0, 7.7)
		extra_areas.append(Rect2(minf(a.x, b.x), minf(a.z, b.z), absf(a.x - b.x), absf(a.z - b.z)))


func _collect_roads() -> void:
	var rd := root.find_child("Дороги", true, false) as MeshInstance3D
	if rd == null or rd.mesh == null:
		return
	var seen := {}
	for f in rd.mesh.get_faces():
		var w: Vector3 = rd.global_transform * f
		var key := Vector2i(int(w.x / 2.0), int(w.z / 2.0))
		if not seen.has(key):
			seen[key] = true
			map_road_pts.append([w.x, w.z])


func _body(nm: String, layer: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = nm
	b.collision_layer = layer
	b.collision_mask = 0
	add_child(b)
	return b


func _add_seller(file: String, at: Vector2, words: String, solid := true) -> void:
	if not ResourceLoader.exists(DIR % file):
		return
	var holder := Node3D.new()
	holder.name = "Seller_%d" % sellers.size()
	root.add_child(holder)
	var m: Node3D = load(DIR % file).instantiate()
	holder.add_child(m)
	# файл уже стоїть на своєму місці з Blender — зсуваємо модель так, щоб ноги були в початку holder (тоді продавець може ходити)
	var fp: Vector2 = SELLER_FILE_POS[file]
	m.position = Vector3(-fp.x, 0, fp.y)
	holder.position = Vector3(at.x, 0, -at.y)
	for c in m.get_children():
		if c is Node3D:
			# модель у файлі розвернута (лицем назад) — поворот переносимо на holder, щоб хода й руки лягали правильно
			var fz: Vector3 = (c as Node3D).basis.z
			var yaw := atan2(fz.x, fz.z)
			if absf(yaw) > 0.1:
				(c as Node3D).basis = Basis(Vector3.UP, -yaw) * (c as Node3D).basis
				holder.rotation.y = yaw
			break
	var ap := Models.anim_player(m)
	var idle := ""
	if ap and ap.has_animation("Idle"):
		ap.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
		ap.play("Idle")
		idle = "Idle"
	elif ap and ap.get_animation_list().size() > 0:
		var an: String = ap.get_animation_list()[0]
		ap.get_animation(an).loop_mode = Animation.LOOP_LINEAR
		ap.play(an)
		ap.seek(randf() * ap.get_animation(an).length, true)
		idle = an
	var anims := {}
	Models.give_nika_anims(ap, anims)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pos := to_world(at.x, at.y)
	var pick := Util.pick_area("bz_seller", Vector3(0.9, 1.8, 0.9), Vector3(0, 0.9, 0))
	pick.set_meta("words", words)
	var here := Vector3.ZERO                     # де стоїть продавець у системі holder
	pick.position = here
	holder.add_child(pick)
	var lb := Label3D.new()
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.font_size = 44
	lb.outline_size = 10
	lb.modulate = Color(1, 0.98, 0.9)
	lb.outline_modulate = Color(0.25, 0.12, 0.3)
	lb.width = 520.0
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.pixel_size = 0.004
	lb.position = here + Vector3(0, 2.15, 0)
	lb.visible = false
	lb.no_depth_test = true
	holder.add_child(lb)
	if solid:
		var cyl := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = 0.22
		cs.height = 1.6
		cyl.shape = cs
		walls.add_child(cyl)
		cyl.global_position = pos + Vector3(0, 0.8, 0)
	sellers.append({"node": holder, "ap": ap, "model": m, "pos": pos, "label": lb, "left": 0.0, "words": words,
		"rich": ap != null and ap.has_animation("Give"), "next": randf_range(4.0, 8.0), "idle": idle, "h": 1.7,
		"talk": String(anims.get("talk", ""))})


func _add_folk(id: String, parent: Node3D, at: Vector3, yaw: float, height: float, words: String, solid := true) -> Dictionary:
	## Мешканець-модель із Meshy (assets/models/<id>.glb), що стоїть на своєму місці: продавець у ларьку чи священник у церкві.
	var holder := Models.spawn(parent, id, height)
	if holder == null:
		return {}
	holder.position = at
	holder.rotation.y = yaw
	var m: Node3D = holder.get_meta("model")
	var ap := Models.anim_player(m)
	var anims := {}
	var idle := ""
	if ap:
		Models.give_nika_anims(ap, anims)
		if id != "tymofii":              # власна «Idle_03» Тимофія — безперервне потягування, беремо спокійну Нікину
			idle = Models.find_anim(ap, ["idle_0", "idle"])
		if idle == "":
			idle = String(Models.share_anims(ap, "girl", {"idle": "idle_15"}).get("idle", ""))
		if idle != "":
			Models.set_loop(ap, [idle])
			ap.play(idle)
			ap.seek(randf() * ap.get_animation(idle).length, true)
	var pick := Util.pick_area("bz_seller", Vector3(0.9, 1.8, 0.9), Vector3(0, 0.9, 0))
	pick.set_meta("words", words)
	holder.add_child(pick)
	var lb := Label3D.new()
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.font_size = 44
	lb.outline_size = 10
	lb.modulate = Color(1, 0.98, 0.9)
	lb.outline_modulate = Color(0.25, 0.12, 0.3)
	lb.width = 520.0
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.pixel_size = 0.004
	lb.position = Vector3(0, height + 0.4, 0)
	lb.visible = false
	lb.no_depth_test = true
	holder.add_child(lb)
	if solid:
		var cyl := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = 0.22
		cs.height = 1.6
		cyl.shape = cs
		walls.add_child(cyl)
		cyl.global_position = holder.global_position + Vector3(0, 0.8, 0)
	var sd := {"node": holder, "ap": ap, "model": m, "pos": holder.global_position, "label": lb, "left": 0.0, "words": words,
		"rich": false, "next": 0.0, "idle": idle, "talk": String(anims.get("talk", "")), "voice": id, "h": height}
	sellers.append(sd)
	return sd


func seller_say(holder: Node, text := "", quiet := false) -> void:
	for s in sellers:
		if s["node"] == holder:
			var lb: Label3D = s["label"]
			lb.text = Util.hero_text(text if text != "" else String(s["words"]))
			lb.visible = true
			s["left"] = 3.5
			if s["rich"]:
				var ap: AnimationPlayer = s["ap"]
				ap.play("Give" if randf() < 0.6 else "Wave", 0.25)
				s["next"] = randf_range(6.0, 10.0)
			elif String(s.get("talk", "")) != "" and s["ap"]:
				(s["ap"] as AnimationPlayer).play(s["talk"], 0.25)
			if s.has("voice") and not quiet:
				Util.speak(s["node"], s["voice"], lb.text)


# ------------------------------------------------------------------ сітки: видимість, тіні
const INTERIOR := ["Інтер'єр", "Піч", "Стіл", "Стілець", "Лава", "Ліжко", "Постіль", "Табурет"]
const ROOF := ["_Дах", "Димар", "Мансарда", "Дахи", "Бані"]


func _setup_meshes() -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		var file := _file_of(mi)
		var far := 150.0
		var shadow := true
		if file == "bz_goods":
			far = 40.0                   # новий товар на прилавках (Базар_Село_Деталі.blend)
			shadow = false
		elif file == "bz_village_props":
			far = 90.0
			shadow = nm.contains("Криниця") or nm.contains("Журавель") or nm.begins_with("Копиця")
			if nm.begins_with("Копиця"):
				_hay_look(mi)
			if nm.begins_with("Стежка"):
				mi.material_override = Util.road_mat()
				shadow = false
		elif file == "bz_stalls" and not nm.begins_with("Ларьок") and nm != "Продавець_Риба":
			far = 45.0                   # товар на прилавках
			shadow = false
		elif file == "bz_fence":
			far = 90.0
			shadow = false
		elif _has_any(nm, INTERIOR):
			far = 28.0
			shadow = false
		elif nm.begins_with("Лавка") or nm.begins_with("Ліхтар") or nm.begins_with("Криниця") or nm.contains("Калітка") or nm.contains("Ворота"):
			far = 70.0
			shadow = false
		elif nm == "Дороги":
			far = 0.0
			shadow = false
			mi.material_override = Util.road_mat()
		elif file == "bz_houses":
			# дрібніші частини хат — лише зблизька (телефону легше)
			if nm.ends_with("Розпис"):
				far = 35.0
				shadow = false
			elif nm.ends_with("Двері"):
				far = 50.0
				shadow = false
			elif nm.ends_with("Вікна") or nm.ends_with("Ганок") and not nm.ends_with("Дах_Ганок"):
				far = 70.0
				shadow = false
			elif nm.ends_with("Димар") or nm.ends_with("Дах_Ганок") or nm.ends_with("Мансарда"):
				far = 95.0
				shadow = false
		elif file == "bz_misc" and nm.begins_with("Церква") and not (nm.ends_with("Дахи") or nm.ends_with("Колоди") or nm.ends_with("Бані") or nm.ends_with("Стіни")):
			# стіни церкви теж кидають тінь — інакше сонце світить між колодами смугами на підлогу, і вона мерехтить
			far = 80.0
			shadow = false
		mi.visibility_range_end = far
		mi.visibility_range_end_margin = 8.0 if far > 0.0 else 0.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if shadow and (file == "bz_houses" or file == "bz_misc" or file == "bz_stalls"):
			# стіни й дахи — тінь з обох боків, щоб сонце не світило крізь стіну на підлогу
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED


var _hay_mat: StandardMaterial3D


func _hay_look(mi: MeshInstance3D) -> void:
	## Копиця — золотисте сіно з соломинками (у моделі колір майже білий, на сонці копиця була схожа на яйце).
	if mi.mesh == null:
		return
	if _hay_mat == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.frequency = 0.09
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 3
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.52, 0.38, 0.14))
		ramp.set_color(1, Color(0.93, 0.78, 0.40))
		ramp.add_point(0.55, Color(0.80, 0.62, 0.26))
		var tex := NoiseTexture2D.new()
		tex.width = 256
		tex.height = 256
		tex.seamless = true
		tex.noise = noise
		tex.color_ramp = ramp
		_hay_mat = StandardMaterial3D.new()
		_hay_mat.albedo_texture = tex
		_hay_mat.roughness = 1.0
		_hay_mat.uv1_triplanar = true
		_hay_mat.uv1_scale = Vector3(1.6, 0.35, 1.6)       # витягнуто вздовж висоти — схоже на соломинки, що звисають
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i)
		if m == null or not String(m.resource_name).begins_with("Дерево"):
			mi.set_surface_override_material(i, _hay_mat)


func _file_of(n: Node) -> String:
	var p := n
	while p != null and p.get_parent() != root:
		p = p.get_parent()
	return String(p.name) if p else ""


static func _has_any(s: String, keys: Array) -> bool:
	for k in keys:
		if s.contains(k):
			return true
	return false


# ------------------------------------------------------------------ будівлі, двері, тверді стіни
func _setup_buildings() -> void:
	var hs: Node = root.get_node_or_null("bz_houses")
	if hs:
		for h in hs.get_children():
			if not (h is Node3D) or h is MeshInstance3D:
				continue
			_add_building(h, "house")
	var misc: Node = root.get_node_or_null("bz_misc")
	if misc:
		var ch: Node = misc.get_node_or_null("Церква")
		if ch:
			_add_building(ch, "church")
			_church_extras(ch, buildings[buildings.size() - 1])
		for n in misc.get_children():
			var nm := String(n.name)
			if nm.begins_with("Криниця"):
				_solid(n as MeshInstance3D, true)
			elif nm.begins_with("Дерево"):
				var tr := n.find_child("*Стовбур", false, false) as MeshInstance3D
				if tr:
					_solid(tr, true)
	var ml: Node = root.get_node_or_null("bz_mill/Млин")
	if ml:
		_add_building(ml, "mill")
		for p in [["МлинРотор", Vector3.FORWARD, 1.2], ["МлинВал", Vector3.UP, -2.4], ["МлинЖорна_1", Vector3.UP, 7.2], ["МлинЖорна_2", Vector3.UP, 7.2]]:
			var mp := ml.get_node_or_null(String(p[0]))
			if mp:
				mill_parts.append([mp, p[1], p[2]])
	var st: Node = root.get_node_or_null("bz_stalls")
	if st:
		for n in st.get_children():
			var nm := String(n.name)
			if nm.begins_with("Ларьок") and not nm.contains("_Двері") and not nm.contains("Табурет"):
				_add_stall(n as MeshInstance3D)
	var fc: Node = root.get_node_or_null("bz_fence")
	if fc:
		for n in fc.get_children():
			_solid(n as MeshInstance3D, false)
	for b in buildings:
		if b["kind"] == "house":
			_hut_props(b)
	if _props_lib:
		_props_lib.free()
		_props_lib = null


func _add_building(h: Node3D, kind: String) -> void:
	var nm := String(h.name)
	var b := {"node": h, "kind": kind, "roofs": [], "box": AABB(), "name": nm, "furn": []}
	var wall_box := AABB()
	var first := true
	for c in h.get_children():
		if not (c is MeshInstance3D):
			continue
		var mi := c as MeshInstance3D
		var cn := String(mi.name).trim_prefix(nm)
		if _has_any(cn, ROOF):
			b["roofs"].append(mi)
		elif cn.ends_with("Стіни"):
			_strip_up_faces(mi, 0.75, 0)      # «підлога» стін збігалася з підлогою інтер'єру — мерехтіла
			_solid(mi, false)
			var ab: AABB = mi.transform * mi.get_aabb()
			wall_box = ab if first else wall_box.merge(ab)
			first = false
		elif cn.ends_with("Інтер'єр") or cn.ends_with("Ганок") or cn.ends_with("Фундамент"):
			if kind == "church" and cn.ends_with("Інтер'єр"):
				# у церкві дві однакові підлоги одна в одній (світла й темна) — мерехтіли смугами;
				# лишаємо одну й робимо її темнішою
				_strip_up_faces(mi, 0.75, 1, 0.012)
			_floor(mi)
			if cn.ends_with("Інтер'єр"):
				var ceil := _split_ceiling(mi)
				if ceil:
					b["roofs"].append(ceil)
				if kind == "church":
					mi.set_surface_override_material(0, Util.mat(Color(0.4, 0.26, 0.15), 0.85))   # дошки темніші (після заміни сітки)
		elif cn.ends_with("Піч") or cn.ends_with("Стіл") or cn.ends_with("Ліжко"):
			_solid(mi, true)
		# меблі, до яких можна торкнутися: Ніка сяде, ляже чи поп'є
		if cn.contains("Стілець") or cn.ends_with("Лава") or cn.contains("Табурет"):
			_furn(mi, "sit", b)
			_solid_box(mi)                    # Ніка обходить стільці й лави, а не проходить крізь них
		elif cn.ends_with("Ліжко"):
			_furn(mi, "lie", b)
		elif cn.ends_with("Стіл"):
			_furn(mi, "drink", b)
		if kind == "church" and (cn.ends_with("Колоди") or cn.ends_with("Стіни") or cn.ends_with("Вікна")):
			# церква висока: коли Ніка всередині, стіни вище 3 м ховаємо (видно згори)
			var up := _split_ceiling(mi, 3.2, false)
			if up:
				b["roofs"].append(up)
		if cn.contains("Двері") or cn.contains("Калітка") or cn.contains("Ворота"):
			_add_door(mi, h, cn.contains("Калітка") or cn.contains("Ворота"))
	b["box"] = wall_box
	buildings.append(b)
	var c3 := h.global_position
	map_houses.append([c3.x, c3.z])


func _add_stall(mi: MeshInstance3D) -> void:
	if mi == null:
		return
	_solid(mi, false)
	_floor(mi)
	var box := mi.get_aabb()
	var b := {"node": mi, "kind": "stall", "roofs": [], "box": box, "name": String(mi.name), "furn": []}
	var top := _split_ceiling(mi, 2.1, false)            # дах ларька — окремо, щоб ховати
	if top:
		b["roofs"].append(top)
	for sign_name in ["Вивіска_ковбаса", "Вивіска_льодяник"]:
		var sg := mi.get_parent().get_node_or_null(sign_name) as Node3D
		if sg and sg.global_position.distance_to(mi.global_position) < 2.0:
			b["roofs"].append(sg)
	buildings.append(b)
	var d := mi.get_parent().get_node_or_null(String(mi.name) + "_Двері") as MeshInstance3D
	if d:
		_add_door(d, mi, false)
	var stool := mi.get_parent().get_node_or_null(String(mi.name) + "_Табурет") as MeshInstance3D
	if stool:
		_furn(stool, "sit", b)
	map_houses.append([mi.global_position.x, mi.global_position.z])
	# торкнувся ларька — продавець цього ларька пропонує товар
	var c := mi.global_transform * box.get_center()
	for sd in sellers:
		if Vector2((sd["pos"] as Vector3).x - c.x, (sd["pos"] as Vector3).z - c.z).length() < 3.2 and sd.has("shop"):
			var a := Util.pick_area("bz_shop", box.size * Vector3(1.0, 0.6, 1.0), box.get_center() - Vector3(0, box.size.y * 0.2, 0))
			a.set_meta("seller", sd["node"])
			mi.add_child(a)
			break


func seller_of(n: Node) -> Dictionary:
	for sd in sellers:
		if sd["node"] == n:
			return sd
	return {}


func seller_near(p: Vector3, r: float) -> Dictionary:
	## Продавець, біля чийого ларька (у проході) стоїть Ніка.
	for sd in sellers:
		if sd.has("front") and not is_away(sd) and Vector2((sd["front"] as Vector3).x - p.x, (sd["front"] as Vector3).z - p.z).length() < r:
			return sd
	return {}


func seller_give(sd: Dictionary) -> void:
	## Продавець подає товар (є свій рух — «Give»; немає — нахиляється вперед).
	if sd.is_empty():
		return
	var ap: AnimationPlayer = sd["ap"]
	if sd["rich"] and ap:
		ap.play("Give", 0.2)
		sd["next"] = randf_range(6.0, 10.0)
		return
	var h: Node3D = sd["node"]
	var to: Vector3 = (sd["front"] as Vector3) - (sd["pos"] as Vector3)
	to.y = 0.0
	var d := root.global_transform.basis.inverse() * to.normalized() * 0.18
	var p0 := h.position
	var tw := create_tween()
	tw.tween_property(h, "position", p0 + d, 0.35).set_trans(Tween.TRANS_SINE)
	tw.tween_property(h, "position", p0, 0.45).set_trans(Tween.TRANS_SINE)


func _furn(mi: MeshInstance3D, act: String, b: Dictionary) -> void:
	## Невидима зона торкання на меблях; працює лише тоді, коли Ніка в цій будівлі.
	var ab := mi.get_aabb()
	var a := Util.pick_area("bz_furn", ab.size + Vector3(0.12, 0.12, 0.12), ab.get_center())
	a.set_meta("act", act)
	a.set_meta("box", ab)
	a.input_ray_pickable = false
	mi.add_child(a)
	b["furn"].append(a)


func world_box(b: Dictionary) -> AABB:
	## Коробка будівлі у світі (для камери всередині).
	var n: Node3D = b["node"]
	var box: AABB = b["box"]
	var out := AABB(n.global_transform * box.position, Vector3.ZERO)
	for i in 8:
		out = out.expand(n.global_transform * box.get_endpoint(i))
	return out


func building_center(b: Dictionary) -> Vector3:
	var n: Node3D = b["node"]
	return n.global_transform * (b["box"] as AABB).get_center()


func table_of(b: Dictionary) -> Node3D:
	var n: Node3D = b["node"]
	for c in n.get_children():
		if String(c.name).ends_with("Стіл"):
			return c
	return null


var _ceil_cache := {}            # спільна сітка інтер'єру → [без стелі, стеля]


func _split_ceiling(mi: MeshInstance3D, min_y := 2.0, flat_only := true) -> MeshInstance3D:
	## Стеля входить у сітку інтер'єру разом із підлогою. Розрізаємо: стелю (горизонтальні
	## трикутники вище 2 м) — в окрему сітку, щоб ховати її разом із дахом, коли Ніка в хаті.
	var src: Mesh = mi.mesh
	if not _ceil_cache.has(src):
		var rest := ArrayMesh.new()
		var top := ArrayMesh.new()
		for si in src.get_surface_count():
			var arr := src.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if idx.is_empty():
				for i in verts.size():
					idx.append(i)
			var keep := PackedInt32Array()
			var up := PackedInt32Array()
			for t in range(0, idx.size() - 2, 3):
				var a := verts[idx[t]]
				var b2 := verts[idx[t + 1]]
				var c := verts[idx[t + 2]]
				var n := (b2 - a).cross(c - a)
				var flat := not flat_only or (n.length() > 0.0 and absf(n.normalized().y) > 0.9)
				var hy := minf(a.y, minf(b2.y, c.y)) if flat_only else (a.y + b2.y + c.y) / 3.0
				if flat and hy > min_y:
					up.append_array([idx[t], idx[t + 1], idx[t + 2]])
				else:
					keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
			var mat := src.surface_get_material(si)
			for pair in [[rest, keep], [top, up]]:
				if (pair[1] as PackedInt32Array).is_empty():
					continue
				var a2 := arr.duplicate()
				a2[Mesh.ARRAY_INDEX] = pair[1]
				var m2: ArrayMesh = pair[0]
				m2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
				m2.surface_set_material(m2.get_surface_count() - 1, mat)
		_ceil_cache[src] = [rest, top if top.get_surface_count() > 0 else null]
	var pair2: Array = _ceil_cache[src]
	if pair2[1] == null:
		return null
	mi.mesh = pair2[0]
	var cm := MeshInstance3D.new()
	cm.name = String(mi.name) + "_Верх"
	cm.mesh = pair2[1]
	cm.transform = mi.transform
	cm.visibility_range_end = 150.0
	cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.get_parent().add_child(cm)
	return cm


func _solid(mi: MeshInstance3D, convex: bool) -> void:
	if mi == null or mi.mesh == null:
		return
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_convex_shape(true, true) if convex else mi.mesh.create_trimesh_shape()
	walls.add_child(cs)
	cs.global_transform = mi.global_transform


func _solid_box(mi: MeshInstance3D) -> void:
	## Низькі меблі: тверда коробка 0.72 м заввишки (капсула Ніки починається на 0.55 м — низьку лаву інакше не «відчуває»).
	if mi == null or mi.mesh == null:
		return
	var ab := mi.get_aabb()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(ab.size.x, 0.72, ab.size.z)          # нижче за погляд камери (0.8 м) — камера крізь них бачить
	cs.shape = bx
	walls.add_child(cs)
	cs.global_transform = mi.global_transform * Transform3D(Basis(), Vector3(ab.get_center().x, ab.position.y + bx.size.y * 0.5, ab.get_center().z))


func _floor(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null:
		return
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_trimesh_shape()
	floors.add_child(cs)
	cs.global_transform = mi.global_transform


func _add_door(d: MeshInstance3D, owner_node: Node3D, inward: bool) -> void:
	## Двері обертаються навколо свого початку координат (завіси). Відчиняються назовні,
	## ворота дворів — у двір.
	var center := owner_node.global_position
	var base := d.rotation.y
	var best := 0.0
	var best_d := -INF
	var ab := d.get_aabb()
	var mid := ab.get_center()
	for sgn in [-1.0, 1.0]:
		var t := d.global_transform
		var rot := Basis(Vector3.UP, deg_to_rad(95.0) * sgn)
		var pworld: Vector3 = t.origin + rot * (t.basis * mid)
		var dist := Vector2(pworld.x - center.x, pworld.z - center.z).length()
		var score := -dist if inward else dist
		if score > best_d:
			best_d = score
			best = sgn
	# «відкрито» в системі батька: той самий поворот навколо вертикалі світу
	var up_local: Vector3 = (d.get_parent() as Node3D).global_transform.basis.inverse() * Vector3.UP
	doors.append({"node": d, "base": d.transform, "axis": up_local.normalized(), "sign": best, "k": 0.0, "want": 0.0,
		"pos": d.global_transform * mid})


# ------------------------------------------------------------------ щокадру
func step(delta: float, who: Array, cam: Vector3, me := Vector3.INF) -> void:
	## who — хто ходить (позиції); cam — де камера.
	_me = me
	for m in mill_parts:
		(m[0] as Node3D).rotate_object_local(m[1], float(m[2]) * delta)
	_acc += delta
	if _acc > 0.2:
		_acc = 0.0
		_lights_tick()
		var who2: Array = who.duplicate()
		for s in sellers:
			if is_away(s):
				who2.append((s["node"] as Node3D).global_position)      # продавець іде додому чи на базар — відчиняє двері, калітку
		for d in doors:
			var p: Vector3 = d["pos"]
			var near := false
			for q in who2:
				var v: Vector3 = q
				if absf(v.x - p.x) < 2.2 and absf(v.z - p.z) < 2.2:
					near = true
					break
			if not near and d.get("held", false):
				# ці двері Ніка відчинила сама — тримаємо, поки вона поруч
				if me != Vector3.INF and absf(me.x - p.x) < 2.6 and absf(me.z - p.z) < 2.6:
					near = true
				else:
					d["held"] = false
			d["want"] = 1.0 if near or int(d.get("npc", 0)) > 0 else 0.0
		for s in sellers:
			var far: bool = (s["pos"] as Vector3).distance_to(cam) > 60.0
			(s["model"] as Node3D).visible = not far
			if s["ap"]:
				(s["ap"] as AnimationPlayer).active = not far
	for d in doors:
		var k: float = d["k"]
		var w: float = d["want"]
		if absf(k - w) < 0.001:
			continue
		k = move_toward(k, w, delta * 1.8)
		d["k"] = k
		var e := k * k * (3.0 - 2.0 * k)
		var tr: Transform3D = d["base"]
		var r := Basis(d["axis"], deg_to_rad(95.0) * float(d["sign"]) * e)
		(d["node"] as Node3D).transform = Transform3D(r * tr.basis, tr.origin)
	for s in sellers:
		if s.has("route"):
			_routine(s, delta)
	_sermon(delta)
	if forester:
		forester.step(delta, cam, me)
	for s in sellers:
		if is_away(s) or float(s.get("talk_t", 0.0)) > 0.0:
			pass
		elif s["rich"] and (s["model"] as Node3D).visible:
			_seller_life(s, delta)
		elif String(s.get("idle", "")) != "" and s["ap"] and not (s["ap"] as AnimationPlayer).is_playing():
			(s["ap"] as AnimationPlayer).play(s["idle"], 0.3)
		if s["left"] > 0.0:
			s["left"] = float(s["left"]) - delta
			if s["left"] <= 0.0:
				(s["label"] as Label3D).visible = false


func _seller_life(s: Dictionary, delta: float) -> void:
	## Продавець із кількома рухами: стоїть, час від часу говорить руками чи махає; потім знову стоїть.
	var ap: AnimationPlayer = s["ap"]
	if ap.current_animation != "Idle" and not ap.is_playing():
		ap.play("Idle", 0.3)
	s["next"] = float(s["next"]) - delta
	if s["next"] <= 0.0:
		s["next"] = randf_range(7.0, 14.0)
		if ap.current_animation == "Idle":
			ap.play("Talk" if randf() < 0.65 else "Wave", 0.3)
			if randf() < 0.35:
				var lb: Label3D = s["label"]
				lb.text = STUDENT_LINES[randi() % STUDENT_LINES.size()]
				lb.visible = true
				s["left"] = 3.0


# ------------------------------------------------------------------ світло у вікнах: увечері зайшли в хату — світиться, пізніше по черзі лягають спати
var _lit := {}                   # вузол хати → година, коли там гасять світло
var _glow_mat: StandardMaterial3D


func _house_of(n: Node) -> Node3D:
	## Вузол хати (дитина bz_houses), до якої належить n.
	var hs: Node = root.get_node_or_null("bz_houses") if root else null
	while n and n.get_parent() != hs:
		n = n.get_parent()
	return n as Node3D


func house_light(house, on: bool) -> void:
	if not (house is Node3D):
		return
	var hn := _house_of(house as Node)
	if hn == null:
		return
	if on == _lit.has(hn):
		return
	if on:
		_lit[hn] = randf_range(21.2, 23.9)
	else:
		_lit.erase(hn)
	if _glow_mat == null:
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow_mat.albedo_color = Color(1.0, 0.8, 0.45)
	for c in hn.get_children():
		if not (c is MeshInstance3D) or not String(c.name).ends_with("Вікна"):
			continue
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m and (m.resource_name.contains("Скло") or m.resource_name.contains("Фіранка")):
				mi.set_surface_override_material(i, _glow_mat if on else null)


func _lights_tick() -> void:
	## Кожна хата гасить світло у свою годину (не всі разом).
	if _lit.is_empty():
		return
	var h := Game.hour()
	for hn in _lit.keys():
		if h < 12.0 or h >= float(_lit[hn]) or not is_instance_valid(hn):
			if is_instance_valid(hn):
				house_light(hn, false)
			else:
				_lit.erase(hn)


# ------------------------------------------------------------------ розпорядок продавців: зранку на базар, увечері додому
## Хата продавця — позаду його ларька: перший ларьок від церкви → перша хата від церкви і т. д.
## Ідуть стежкою до калітки, заходять у двір, у хату; удома сидять за столом або лежать на ліжку. Зранку — назад.
const WORK_FROM := 7.0
const WORK_TO := 19.0
const WALK_SPEED := 1.25
# раз на сім днів («неділя» — кожен 7-й день) продавчині зранку йдуть з хат до церкви, сидять на лавах, слухають
# проповідь батюшки й повертаються додому; ларьок у такий день відчиняють пізніше
const CHURCH_FROM := 7.0
const CHURCH_TO := 9.0
const SUN_WORK := 10.5
const CHURCH_WOMEN := ["sweets", "fruit", "herbs", "dairy"]       # хто з продавців — жінки
const CHURCH_SEATS := [Vector2(-4.1, 1.455), Vector2(4.1, 1.455), Vector2(-4.1, 2.435), Vector2(4.1, 2.435),
	Vector2(-3.1, 1.455), Vector2(3.1, 1.455), Vector2(-3.1, 2.435), Vector2(3.1, 2.435),
	Vector2(-2.1, 1.455), Vector2(2.1, 1.455), Vector2(-2.1, 2.435), Vector2(2.1, 2.435)]            # центри місць на лавах (x, z у системі церкви): 2-й і 3-й ряди
const SERMON_LINES := ["Брати й сестри! Любіть одне одного, як любить нас Господь.", "Не збирайте скарбів на землі — збирайте добрі діла.",
	"Хто просить — тому дайте, хто стукає — тому відчиніть.", "Милосердя — то найкраща молитва.", "Не судіть — і вас не судитимуть.",
	"Шануйте батька й матір, і буде вам добре на землі.", "Дякуйте за хліб щоденний — і хліб не переведеться в хаті.",
	"Мир вам і благословення на цей тиждень!"]


static func is_away(sd: Dictionary) -> bool:
	## Продавець не за прилавком (іде або вдома).
	return sd.has("route") and not (String(sd.get("st", "")) in ["", "stall"])


func _setup_routes() -> void:
	var st: Node = root.get_node_or_null("bz_stalls")
	var hs: Node = root.get_node_or_null("bz_houses")
	if st == null or hs == null:
		return
	var row_a: Array = []        # хати «Хата_…» позаду ряду ларьків ближче до них
	var row_b: Array = []        # хати «Хата_Зелена_…» позаду другого ряду
	for h in hs.get_children():
		var nm := String(h.name)
		if not (h is Node3D) or not nm.begins_with("Хата"):
			continue
		var p: Vector3 = (h as Node3D).position
		if nm.begins_with("Хата_Зелена"):
			if p.z > 15.0 and p.z < 45.0:
				row_b.append(h)
		elif p.z < -15.0 and p.z > -45.0:
			row_a.append(h)
	var by_x := func(a, b) -> bool: return (a as Node3D).position.x < (b as Node3D).position.x
	row_a.sort_custom(by_x)
	row_b.sort_custom(by_x)
	var k := 0
	var church_n := 0
	for sd in sellers:
		if not sd.has("shop"):
			continue
		var hn: Node3D = sd["node"]
		var sp := hn.position
		var list: Array = row_a if sp.z < 3.16 else row_b
		var idx := int(round((sp.x - 5.0) / 4.5))          # ларьки від церкви: x = 5, 9.5, 14, 18.5, 23
		if idx < 0 or idx >= list.size():
			continue
		var stall := _stall_near(st, sp)
		if stall == null:
			continue
		var r := _home_route(stall, list[idx] as Node3D, float(sd.get("h", 1.7)))
		if r.is_empty():
			continue
		sd["route"] = r
		sd["house"] = list[idx]
		sd["stall_p"] = sp
		sd["yaw0"] = hn.rotation.y
		sd["st"] = ""
		sd["off"] = k * 0.12
		if String(sd["shop"]) in CHURCH_WOMEN:
			sd["church"] = true
			sd["seat"] = church_n % CHURCH_SEATS.size()
			church_n += 1
		var ap: AnimationPlayer = sd["ap"]
		sd["walk"] = Models.find_anim(ap, ["walking", "walk"])
		sd["sit_anim"] = Models.find_anim(ap, ["stand_to_sit"])
		sd["stand_anim"] = Models.find_anim(ap, ["sit_to_stand"])
		if ap and String(sd["walk"]) != "":
			Models.set_loop(ap, [sd["walk"]])
		if ap and String(sd["sit_anim"]) != "":
			ap.get_animation(sd["sit_anim"]).loop_mode = Animation.LOOP_NONE
		k += 1


func _stall_near(st: Node, p: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := 3.0
	for n in st.get_children():
		var nm := String(n.name)
		if not (n is MeshInstance3D) or not nm.begins_with("Ларьок") or nm.contains("_Двері") or nm.contains("Табурет"):
			continue
		var q: Vector3 = (n as Node3D).position
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < bd:
			bd = d
			best = n
	return best


func _rl(n: Node3D, p: Vector3) -> Vector3:
	## Точка в системі вузла n → система root (де стоять продавці).
	return root.to_local(n.global_transform * p)


func _home_route(stall: Node3D, house: Node3D, height: float, street_side := 0.0, chair_n := 3) -> Dictionary:
	var nm := String(house.name)
	var door := house.get_node_or_null(nm + "_Двері") as MeshInstance3D
	var gate := house.get_node_or_null(nm + "_Калітка") as MeshInstance3D
	var wn := house.get_node_or_null(nm + "_Стіни") as MeshInstance3D
	var bed := house.get_node_or_null(nm + "_Ліжко") as MeshInstance3D
	var chair := house.get_node_or_null(nm + "_Стілець_%d" % chair_n) as MeshInstance3D
	var table := house.get_node_or_null(nm + "_Стіл") as MeshInstance3D
	var sdoor: MeshInstance3D = null
	if stall != null:
		sdoor = stall.get_parent().get_node_or_null(String(stall.name) + "_Двері") as MeshInstance3D
	if door == null or gate == null or wn == null or bed == null or (stall != null and sdoor == null):
		return {}
	var rb := root.global_transform.basis.inverse()
	var flat := func(v: Vector3) -> Vector3: return Vector3(v.x, 0, v.z)
	# перед хати — бік стін, де двері
	var wb := wn.get_aabb()
	var wc_h: Vector3 = wn.transform * wb.get_center()
	var dc_h: Vector3 = door.transform * door.get_aabb().get_center()
	var rel := (dc_h - wc_h) / (wb.size * 0.5)
	var fl := Vector3(signf(rel.x), 0, 0) if absf(rel.x) > absf(rel.z) else Vector3(0, 0, signf(rel.z))
	var front: Vector3 = flat.call(rb * (house.global_transform.basis * fl)).normalized()
	var fy: float = _rl(wn, wb.position).y                          # підлога в хаті
	var hc: Vector3 = flat.call(_rl(wn, wb.get_center()))
	var dc: Vector3 = flat.call(_rl(door, door.get_aabb().get_center()))
	var gc: Vector3 = flat.call(_rl(gate, gate.get_aabb().get_center()))
	var up := Vector3(0, fy, 0)
	var gout: Vector3 = gc + front * 2.0
	var pts: Array
	var start := Vector3.ZERO
	if stall != null:
		var sdc: Vector3 = flat.call(_rl(sdoor, sdoor.get_aabb().get_center()))
		var scen: Vector3 = flat.call(_rl(stall, stall.get_aabb().get_center()))
		var sout := Vector3(0, 0, signf(sdc.z - scen.z) if absf(sdc.z - scen.z) > 0.01 else 1.0)
		pts = [
			sdc - sout * 0.55,                 # у ларьку біля дверей
			sdc + sout * 1.3,                  # вийшов із ларька
			Vector3(sdc.x, 0, gout.z),         # на вулиці
			gout,                              # перед калиткою
			gc - front * 1.2,                  # у дворі
			dc + front * 3.0,                  # перед ганком
			dc + front * 0.6 + up,             # на ганку біля дверей
			dc - front * 0.9 + up,             # у хаті
		]
	else:
		# мешканець задньої вулиці (без ларька): удень стоїть на вулиці збоку від хвіртки
		start = gout + front * 0.8 + Vector3(-front.z, 0, front.x) * street_side
		pts = [start, gout, gc - front * 1.2, dc + front * 3.0, dc + front * 0.6 + up, dc - front * 0.9 + up]
	# ліжко: довга вісь, голова — біля стіни (дальший від середини хати кінець)
	var bb := bed.get_aabb()
	var along := Vector3(0, 0, 1) if bb.size.z >= bb.size.x else Vector3(1, 0, 0)
	var half_l := bb.size.dot(along) * 0.5
	var half_w := (bb.size.x if along.z > 0.5 else bb.size.z) * 0.5
	var bc: Vector3 = flat.call(_rl(bed, bb.get_center()))
	var e1: Vector3 = flat.call(_rl(bed, bb.get_center() + along * half_l))
	var e2: Vector3 = flat.call(_rl(bed, bb.get_center() - along * half_l))
	var head: Vector3 = (e1 - e2) if e1.distance_to(hc) > e2.distance_to(hc) else (e2 - e1)
	head = head.normalized()
	var side := Vector3(-head.z, 0, head.x)
	if side.dot(hc - bc) < 0.0:
		side = -side
	var top: float = _rl(bed, Vector3(0, bb.position.y + 0.56, 0)).y
	var r := {"pts": pts, "fy": fy, "front": front, "start": start,
		"bed_side": bc + side * (half_w + 0.45) + up,
		"bed_root": bc - head * minf(height * 0.5, half_l - 0.02) + Vector3(0, top + 0.1, 0),
		"bed_yaw": atan2(-head.x, -head.z), "bed_lat": side}
	if chair and table:
		var cc: Vector3 = flat.call(_rl(chair, chair.get_aabb().get_center()))
		var tc: Vector3 = flat.call(_rl(table, table.get_aabb().get_center()))
		var face: Vector3 = (tc - cc).normalized()
		r["sit_at"] = cc + face * 0.3 + up
		r["sit_yaw"] = atan2(face.x, face.z)
	return r


func _play(s: Dictionary, anim: String, blend := 0.25, speed := 1.0) -> void:
	var ap: AnimationPlayer = s["ap"]
	if ap == null or anim == "" or not ap.has_animation(anim):
		return
	ap.speed_scale = speed
	ap.play(anim, blend)


func _upright(s: Dictionary, at: Vector3, yaw: float) -> void:
	var hn: Node3D = s["node"]
	hn.rotation = Vector3(0, yaw, 0)
	hn.position = at
	if s["ap"]:
		(s["ap"] as AnimationPlayer).speed_scale = 1.0


func _at_stall(s: Dictionary) -> void:
	_upright(s, s["stall_p"], float(s["yaw0"]))
	s["st"] = "stall"
	s["pos"] = (s["node"] as Node3D).global_position
	_play(s, String(s.get("idle", "")), 0.3)


func _lie_down(s: Dictionary) -> void:
	var R: Dictionary = s["route"]
	var hn: Node3D = s["node"]
	hn.position = R["bed_root"]
	hn.rotation = Vector3(-PI / 2.0, float(R["bed_yaw"]), 0)
	s["st"] = "lie"
	s["pos"] = hn.global_position
	_play(s, String(s.get("idle", "")), 0.3, 0.3)       # лежить тихо, ледь дихає


func _sit_down(s: Dictionary) -> void:
	var R: Dictionary = s["route"]
	_upright(s, R["sit_at"], float(R["sit_yaw"]))
	s["st"] = "sit"
	s["sit_left"] = randf_range(40.0, 90.0)
	if Game.hour() < 12.0:
		s["sit_left"] = 1.0e6                  # недільний ранок: після церкви сидить удома, поки не час до ларька
	s["pos"] = (s["node"] as Node3D).global_position
	if String(s.get("sit_anim", "")) != "":
		_play(s, s["sit_anim"], 0.3)
	else:
		_play(s, String(s.get("idle", "")), 0.3)


func _go(s: Dictionary, path: Array, goal: String) -> void:
	if goal == "work":
		house_light(s.get("house"), false)
	s["path"] = path
	s["pi"] = 0
	s["goal"] = goal
	s["st"] = "walk"
	var anim := String(s.get("walk", ""))
	if s.get("kid", false):
		# хлопець бігає скрізь, крім дороги в хату на ніч
		var calm: bool = goal in ["home", "bed"]
		s["spd"] = KID_WALK if calm else (KID_TAG if float(s.get("tag_t", 0.0)) > 0.0 else KID_RUN)
		if not calm and String(s.get("run", "")) != "":
			anim = String(s["run"])
	s["move_anim"] = anim
	_play(s, anim, 0.3, 0.7 if (s.get("kid", false) and float(s.get("tag_t", 0.0)) > 0.0) else 1.0)


func _home_path(s: Dictionary) -> Array:
	## Від ларька до хати; удома — за стіл (якщо сяде) або до ліжка.
	var R: Dictionary = s["route"]
	var p: Array = (R["pts"] as Array).duplicate()
	if R.has("sit_at") and randf() < 0.5:
		p.append(R["sit_at"])
		s["after"] = "sit"
	else:
		p.append(R["bed_side"])
		s["after"] = "lie"
	return p


func _work_path(s: Dictionary) -> Array:
	var p: Array = ((s["route"] as Dictionary)["pts"] as Array).duplicate()
	p.reverse()
	p.append(s["stall_p"])
	return p


# ------------------------------------------------------------------ церква по неділях: продавчині з хат — на службу й назад
var _cgeo := {}
var _cgeo_tried := false
var _sermon_t := 4.0
var _sermon_i := 0


static func _church_day() -> bool:
	return int(Game.state["day"]) % 7 == 0


func _church_time(s: Dictionary, h: float) -> bool:
	## Зараз у неї час бути на службі (церковний день, між CHURCH_FROM і CHURCH_TO).
	if not s.has("church") or not _church_day() or _church_geo().is_empty():
		return false
	var off: float = s["off"]
	return h >= CHURCH_FROM + off and h < CHURCH_TO + off


func _church_geo() -> Dictionary:
	## Точки церкви в системі root (де ходять продавці): від хвіртки до місць на лавах. Порахуємо один раз.
	if _cgeo_tried:
		return _cgeo
	var misc: Node = root.get_node_or_null("bz_misc") if root else null
	var ch: Node3D = (misc.get_node_or_null("Церква") as Node3D) if misc else null
	if ch != null and not ch.is_inside_tree():
		return {}
	_cgeo_tried = true
	if ch == null:
		return {}
	var yz: float = CHURCH_YARD.end.y
	var fl := CHURCH_FLOOR
	var f := func(x: float, y: float, z: float) -> Vector3: return _rl(ch, Vector3(x, y, z))
	var g := {"gate_out": f.call(0.0, 0.0, yz + 1.6), "gate_at": f.call(0.0, 0.0, yz), "gate_in": f.call(0.0, 0.0, yz - 1.5),
		"ramp": f.call(0.0, 0.0, 7.2), "door_out": f.call(0.0, 0.5, 5.4), "door_at": f.call(0.0, fl, 4.08),
		"inside": f.call(0.0, fl, 3.0)}
	var dir: Vector3 = f.call(0.0, fl, -1.0) - f.call(0.0, fl, 0.0)
	g["yaw"] = atan2(dir.x, dir.z)                         # обличчям до іконостаса
	var seats: Array = []
	var aisles: Array = []
	for sp in CHURCH_SEATS:
		seats.append(f.call(sp.x, fl, sp.y - 0.3))         # де стоїть на лаві (ноги трохи попереду сидіння)
		aisles.append(f.call(0.0, fl, sp.y - 0.3))         # проходом до свого ряду
	g["seats"] = seats
	g["aisles"] = aisles
	for sd in sellers:
		if sd.get("priest", false):
			g["priest"] = sd
	_cgeo = g
	return g


func _church_inner(i: int) -> Array:
	## Від воріт двору до місця: хвіртка, подвір'я, ганок, двері, прохід між лавами, місце.
	var g := _church_geo()
	return [g["gate_out"], g["gate_at"], g["gate_in"], g["ramp"], g["door_out"], g["door_at"], g["inside"], g["aisles"][i], g["seats"][i]]


func _church_approach(s: Dictionary) -> Array:
	## Від вулиці за ларьками — у прохід між ларьками (в щілину між сусідніми) і проходом до церкви.
	var g := _church_geo()
	var p1: Vector3 = ((s["route"] as Dictionary)["pts"] as Array)[1]
	var gap_x: float = (s["stall_p"] as Vector3).x - 2.25
	return [Vector3(gap_x, 0, p1.z), Vector3(gap_x, 0, (g["gate_out"] as Vector3).z)]


func _church_path(s: Dictionary) -> Array:
	## З хати до церкви: з порога — на вулицю, повз ларьки — і на службу.
	if s.has("vl"):
		var q: Array = ((s["route"] as Dictionary)["pts"] as Array).duplicate()
		q.reverse()
		q.append_array(_vl_to_aisle(s))
		q.append_array(_church_inner(int(s["seat"])))
		return q
	var p: Array = ((s["route"] as Dictionary)["pts"] as Array).slice(2)
	p.reverse()
	p.append_array(_church_approach(s))
	p.append_array(_church_inner(int(s["seat"])))
	return p


func _church_home_path(s: Dictionary) -> Array:
	## З церкви додому: тією ж дорогою; удома сяде за стіл (або ляже).
	var R: Dictionary = s["route"]
	if s.has("vl"):
		var q: Array = _church_inner(int(s["seat"]))
		q.reverse()
		var a: Array = _vl_to_aisle(s)
		a.reverse()
		q.append_array(a)
		q.append_array((R["pts"] as Array).duplicate())
		if R.has("sit_at"):
			q.append(R["sit_at"])
			s["after"] = "sit"
		else:
			q.append(R["bed_side"])
			s["after"] = "lie"
		return q
	var p: Array = _church_inner(int(s["seat"]))
	p.reverse()
	var ap: Array = _church_approach(s)
	ap.reverse()
	p.append_array(ap)
	p.append_array((R["pts"] as Array).slice(2))
	if R.has("sit_at"):
		p.append(R["sit_at"])
		s["after"] = "sit"
	else:
		p.append(R["bed_side"])
		s["after"] = "lie"
	return p


func _church_sit(s: Dictionary) -> void:
	var g := _church_geo()
	_upright(s, (g["seats"] as Array)[int(s["seat"])], float(g["yaw"]))
	s["st"] = "csit"
	s["pos"] = (s["node"] as Node3D).global_position
	if String(s.get("sit_anim", "")) != "":
		_play(s, s["sit_anim"], 0.3)
	else:
		_play(s, String(s.get("idle", "")), 0.3)


func _sermon(delta: float) -> void:
	## Поки хтось сидить у церкві, батюшка раз на кілька секунд повчає з амвона.
	var any := false
	for s in sellers:
		if String(s.get("st", "")) == "csit":
			any = true
			break
	if not any:
		_sermon_t = 4.0
		return
	var pr: Dictionary = _church_geo().get("priest", {})
	if pr.is_empty():
		return
	_sermon_t -= delta
	if _sermon_t <= 0.0:
		_sermon_t = randf_range(12.0, 18.0)
		seller_say(pr["node"], SERMON_LINES[_sermon_i % SERMON_LINES.size()])
		_sermon_i += 1


func _routine(s: Dictionary, delta: float) -> void:
	var h := Game.hour()
	var off: float = s["off"]
	var work := h >= WORK_FROM + off and h < WORK_TO + off
	if s.has("church") and _church_day():
		work = h >= SUN_WORK + off and h < WORK_TO + off          # у церковний день ларьок відчиняється пізніше
	if float(s.get("talk_t", 0.0)) > 0.0:
		s["talk_t"] = float(s["talk_t"]) - delta
		if float(s["talk_t"]) <= 0.0 and String(s.get("st", "")) == "walk":
			_play(s, String(s.get("move_anim", s.get("walk", ""))), 0.3)      # розмову покинули без слів — іде далі
		return
	if s.get("kid", false):
		_kid_tag_tick(s, delta)
	if s.get("mat_pending", false):
		_matushka_route(s)
	var R: Dictionary = s["route"]
	match String(s["st"]):
		"":
			# старт гри: одразу на своєму місці
			if work:
				_at_stall(s)
			else:
				_lie_down(s)
				if h >= 12.0:
					house_light(s.get("house"), true)
		"stall":
			if not work:
				s["guest"] = null
				s.erase("want")
				_go(s, _home_path(s), "home")
			elif s.has("vl"):
				_vl_idle(s, delta)
		"buy", "chat":
			_vl_act(s, delta)
		"sit":
			if _church_time(s, h):
				_stand_up(s, _church_path(s), "church")
				return
			if work:
				_stand_up(s)
				return
			s["sit_left"] = float(s["sit_left"]) - delta
			if h >= 12.0 and not _lit.has(s.get("house")):
				s["sit_left"] = 0.0          # світло згасло — пора спати
			if s["sit_left"] <= 0.0:
				_stand_up(s, [R["bed_side"]], "bed")
		"lie":
			if _church_time(s, h):
				_upright(s, R["bed_side"], float(R["bed_yaw"]) + PI)
				_go(s, _church_path(s), "church")
				return
			if work:
				_upright(s, R["bed_side"], float(R["bed_yaw"]) + PI)
				_go(s, _work_path(s), "work")
		"csit":
			# сидить у церкві на лаві й слухає проповідь; служба скінчилась — іде додому
			if not _church_time(s, h):
				_stand_up(s, _church_home_path(s), "chome")
		"hut":
			_lesya_in_hut(s, delta, h, work)
		"cvisit":
			_lesya_in_church(s, delta, h, work)
		"med", "lake", "pwait", "play":
			_away_tick(s, delta, work)
		"stand":
			s["stand_t"] = float(s["stand_t"]) - delta
			if s["stand_t"] <= 0.0:
				_go(s, s["next_path"], s["next_goal"])
		"walk":
			var goal: String = s["goal"]
			if goal == "bed" and work:
				_go(s, _work_path(s), "work")
				return
			if (goal == "work" and not work) or (goal == "home" and work):
				# передумав посеред дороги (час перескочив) — назад тим самим шляхом
				var back: Array = (s["path"] as Array).slice(0, int(s["pi"]))
				back.reverse()
				if goal == "work":
					back.append(R["bed_side"])
					s["after"] = "lie"
					_go(s, back, "home")
				else:
					back.append(s["stall_p"])
					_go(s, back, "work")
				return
			_walk_step(s, delta)


func _stand_up(s: Dictionary, path: Array = [], goal := "work") -> void:
	## Встає з-за столу й іде.
	s["st"] = "stand"
	s["stand_t"] = 1.2
	s["next_path"] = path if not path.is_empty() else _work_path(s)
	s["next_goal"] = goal
	if goal == "bed":
		s["after"] = "lie"
	if String(s.get("stand_anim", "")) != "":
		_play(s, s["stand_anim"], 0.2)
	else:
		s["stand_t"] = 0.0


func _walk_step(s: Dictionary, delta: float) -> void:
	var hn: Node3D = s["node"]
	var path: Array = s["path"]
	var i: int = s["pi"]
	if i >= path.size():
		match String(s["goal"]):
			"work":
				_at_stall(s)
			"church":
				_church_sit(s)
			"retstreet", "lap":
				s.erase("lake_y")
				_at_stall(s)
			"med", "lake", "play":
				_away_arrive(s)
			"hut":
				_lesya_arrive_hut(s)
			"cvisit":
				_lesya_arrive_church(s)
			"market":
				_vl_arrive_market(s)
			"visit", "meet":
				_vl_start_chat(s)
			_:
				if String(s.get("after", "lie")) == "sit":
					_sit_down(s)
				else:
					_lie_down(s)
		return
	var tgt: Vector3 = path[i]
	var p := hn.position
	var d := tgt - p
	var fd := Vector2(d.x, d.z).length()
	var stp := float(s.get("spd", WALK_SPEED)) * delta
	if fd <= stp + 0.02:
		hn.position = tgt
		s["pi"] = i + 1
		if String(s["goal"]) == "home" and i == ((s["route"] as Dictionary)["pts"] as Array).size() - 1:
			house_light(s.get("house"), true)            # зайшов у хату — вмикає світло
	else:
		hn.position = p + d * (stp / fd)
		hn.rotation.y = lerp_angle(hn.rotation.y, atan2(d.x, d.z), 1.0 - exp(-delta * 8.0))
	if s.get("lake_y", false):
		hn.position.y = Util.bridge_y(hn.global_position)      # дорогою до ставка — через міст
	s["pos"] = hn.global_position


func seller_face(sd: Dictionary, p: Vector3) -> void:
	## Продавець обертається лицем до героя й зупиняється поговорити.
	if sd.is_empty():
		return
	var hn: Node3D = sd["node"]
	sd["talk_t"] = 30.0
	var st := String(sd.get("st", "stall"))
	if st == "walk":
		_play(sd, String(sd.get("idle", "")), 0.25)
	if st in ["lie", "sit", "stand", "csit", "cvisit"] or (st == "hut" and sd.get("hut_sit", false)):
		return
	var l := root.to_local(p) - hn.position
	if Vector2(l.x, l.z).length() < 0.05:
		return
	var to := hn.rotation.y + wrapf(atan2(l.x, l.z) - hn.rotation.y, -PI, PI)
	create_tween().tween_property(hn, "rotation:y", to, 0.35).set_trans(Tween.TRANS_SINE)


func seller_talk_end(sd: Dictionary) -> void:
	if sd.is_empty():
		return
	sd["talk_t"] = 0.0
	var hn: Node3D = sd["node"]
	var st := String(sd.get("st", "stall"))
	if st == "walk":
		_play(sd, String(sd.get("move_anim", sd.get("walk", ""))), 0.3)
	elif st in ["stall", ""] and sd.has("yaw0"):
		var to := hn.rotation.y + wrapf(float(sd["yaw0"]) - hn.rotation.y, -PI, PI)
		create_tween().tween_property(hn, "rotation:y", to, 0.5).set_trans(Tween.TRANS_SINE)


func building_at(p: Vector3):
	## Будівля, всередині якої точка p (або null).
	if not in_area(p):
		return null
	for b in buildings:
		var n: Node3D = b["node"]
		var box: AABB = b["box"]
		if box.size == Vector3.ZERO:
			continue
		var q: Vector3 = (n.global_transform.affine_inverse() * (p + Vector3(0, 0.5, 0)))
		if box.grow(-0.05).has_point(q):
			return b
	return null


var lamp: OmniLight3D            # світло в будівлі, де зараз Ніка (дах лишається — дивимось зсередини)
var ceil_mi: MeshInstance3D      # стеля над стінами (щоб зсередини не було видно неба крізь дах)


func set_inside(b) -> void:
	## Ніка зайшла в будівлю: вмикаємо світло всередині й торкання меблів.
	if b == inside:
		return
	if inside:
		for a in inside["furn"]:
			(a as Area3D).input_ray_pickable = false
	inside = b
	if lamp == null:
		lamp = OmniLight3D.new()
		lamp.name = "RoomLamp"
		lamp.light_color = Color(1.0, 0.93, 0.8)
		lamp.shadow_enabled = false
		add_child(lamp)
	lamp.visible = inside != null
	if ceil_mi == null:
		ceil_mi = MeshInstance3D.new()
		ceil_mi.name = "RoomCeiling"
		ceil_mi.mesh = BoxMesh.new()
		ceil_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ceil_mi.material_override = Util.mat(Color(0.93, 0.89, 0.8), 0.9)
		add_child(ceil_mi)
	ceil_mi.visible = inside != null and not (inside["kind"] in ["stall", "shed"])
	if inside:
		var lb: AABB = inside["box"]
		(ceil_mi.mesh as BoxMesh).size = Vector3(lb.size.x - 0.05, 0.05, lb.size.z - 0.05)
		ceil_mi.global_transform = (inside["node"] as Node3D).global_transform * Transform3D(Basis(), Vector3(lb.get_center().x, lb.end.y - 0.03, lb.get_center().z))
		for a in inside["furn"]:
			(a as Area3D).input_ray_pickable = true
		var wb := world_box(inside)
		lamp.global_position = wb.get_center() + Vector3(0, minf(wb.size.y * 0.25, 1.0), 0)
		lamp.omni_range = maxf(wb.size.x, wb.size.z) * 0.85 + 1.0
		lamp.light_energy = 1.4 if inside["kind"] != "church" else 2.0


func floor_y(p: Vector3, cur_y: float) -> float:
	## Висота підлоги під ногами (хата, ганок, ларьок), інакше — земля.
	if not in_area(p):
		return 0.0
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, cur_y + 0.62, p.z), Vector3(p.x, -0.5, p.z), FLOOR)
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	return maxf(0.0, float((hit["position"] as Vector3).y))


# ------------------------------------------------------------------ Ніка сама відчиняє двері й хвіртки
func door_ahead(p: Vector3, dir: Vector3):
	## Зачинені двері (чи ворітця) просто перед Нікою — ті, що вона зараз відчинить рукою.
	if dir.length() < 0.1:
		return null
	for d in doors:
		if float(d["want"]) > 0.5 or float(d["k"]) > 0.3:
			continue
		var q: Vector3 = d["pos"]
		var to := Vector3(q.x - p.x, 0, q.z - p.z)
		var dist := to.length()
		if dist < 1.15 and dist > 0.05 and absf(q.y - p.y) < 2.2 and to.normalized().dot(dir) > 0.35:
			return d
	return null


func open_by_hand(d: Dictionary, from := Vector3.INF) -> void:
	if from != Vector3.INF and float(d["k"]) < 0.05:
		_swing_away(d, from)
	d["want"] = 1.0
	d["held"] = true


func _swing_away(d: Dictionary, from: Vector3) -> void:
	## Стулка відчиняється від того, хто відчиняє, а не крізь нього.
	var n := d["node"] as Node3D
	var hinge: Vector3 = (n.get_parent() as Node3D).global_transform * (d["base"] as Transform3D).origin
	var v: Vector3 = (d["pos"] as Vector3) - hinge
	v.y = 0.0
	var best := float(d["sign"])
	var best_d := -INF
	for sgn in [-1.0, 1.0]:
		var q: Vector3 = hinge + Basis(Vector3.UP, deg_to_rad(95.0) * sgn) * v
		var dd := Vector2(q.x - from.x, q.z - from.z).length()
		if dd > best_d:
			best_d = dd
			best = sgn
	d["sign"] = best


# ------------------------------------------------------------------ товар: старий простий прибираємо (новий — у bz_goods)
const OLD_GOODS := ["Риба_Ящик_1", "Риба_Ящик_2", "Тараня_в'язка", "Овочі_Картопля", "Овочі_Морква", "Овочі_Капуста", "Овочі_Цибуля",
	"Овочі_Буряк", "Глечик_молоко_1", "Глечик_молоко_2", "Глечик_молоко_3", "Сир_круг_1", "Сир_круг_2", "Бринза_дошка", "Кошик_яйця",
	"Глечик_зелений_1", "Глечик_коричневий", "Глечик_зелений_2", "Горщик_1", "Горщик_2", "Макітра", "Миски_1", "Миски_2", "Тарілка_1",
	"Тарілка_2", "Тарілка_3", "Рушники_стос_1", "Рушники_стос_2", "Рушники_стос_3", "Вишиванки_стос_1", "Вишиванки_стос_2", "Рушники_висять"]


func _remove_old_goods() -> void:
	var stl: Node = root.get_node_or_null("bz_stalls")
	if stl == null or root.get_node_or_null("bz_goods") == null:
		return
	for nm in OLD_GOODS:
		var o := stl.find_child(nm, true, false)
		if o:
			o.get_parent().remove_child(o)
			o.free()


# ------------------------------------------------------------------ старе село: тин, ворітця, лавки, город, копиці, криниця з журавлем
var village_nodes: Array = []                    # [вузол хати, [позиція, поворот, зелена?]]
var village_info: Array = []                     # для працівників ферми: точки від хати крізь двері й хвіртку на вулицю


func _village_way(pos: Vector3, bs: Basis, dmi: Node, gleaf: Node, dl: Vector3, side: float, gx: float, gz: float, hx: float, zf: float) -> void:
	## Шлях із хати: усередині → за дверима → перед хвірткою (у дворі) → за хвірткою → вулиця; де стоїть велосипед.
	var w := func(v: Vector3) -> Vector3:
		return pos + bs * v
	var e := {"pos": pos, "door": dmi, "gate": gleaf, "door_at": w.call(Vector3(dl.x, 0, dl.z))}
	var bike_p: Vector3
	var bike_f: Vector3
	if side == 0.0:
		e["inside"] = w.call(Vector3(dl.x, 0, dl.z - 1.0))
		e["door_out"] = w.call(Vector3(dl.x, 0, dl.z + 1.0))
		e["gate_at"] = w.call(Vector3(gx, 0, zf))
		e["gate_in"] = w.call(Vector3(gx, 0, zf - 1.1))
		e["gate_out"] = w.call(Vector3(gx, 0, zf + 1.1))
		e["street"] = w.call(Vector3(gx, 0, zf + 2.2))
		var sb := 1.0 if gx <= 0.0 else -1.0            # лавочка — з цього боку від хвіртки, велосипед — з іншого
		bike_p = Vector3(clampf(gx - sb * 2.3, -hx + 0.8, hx - 0.8), 0, zf + 0.8)
		bike_f = Vector3(-1, 0, 0)
	else:
		e["inside"] = w.call(Vector3(dl.x - side * 1.0, 0, dl.z))
		e["door_out"] = w.call(Vector3(dl.x + side * 1.0, 0, dl.z))
		e["gate_at"] = w.call(Vector3(side * hx, 0, gz))
		e["gate_in"] = w.call(Vector3(side * (hx - 1.1), 0, gz))
		e["gate_out"] = w.call(Vector3(side * (hx + 1.1), 0, gz))
		e["street"] = w.call(Vector3(side * (hx + 0.8), 0, zf + 1.5))
		bike_p = Vector3(side * (hx + 2.0), 0, zf - 2.0)
		bike_f = Vector3(0, 0, -side)
	var fw: Vector3 = bs * bike_f
	e["bike"] = Transform3D(Basis(Vector3.UP, atan2(fw.x, fw.z)), w.call(bike_p))
	village_info.append(e)


func hut_info(p: Vector3) -> Dictionary:
	## Точки хати старого села, найближчої до p.
	var best := {}
	var bd := INF
	for e in village_info:
		var d: float = (e["pos"] as Vector3).distance_to(p)
		if d < bd:
			bd = d
			best = e
	return best if bd < 8.0 else {}


func house_info(nm: String) -> Dictionary:
	## Точки хати базару (нового села) для працівника ферми — так само, як village_info у старому селі:
	## усередині → за дверима → перед хвірткою (у дворі) → за хвірткою → вулиця; де стоїть велосипед.
	var hs: Node = root.get_node_or_null("bz_houses") if root else null
	var house: Node3D = (hs.get_node_or_null(nm) as Node3D) if hs else null
	if house == null:
		return {}
	var door := house.get_node_or_null(nm + "_Двері") as MeshInstance3D
	var gate := house.get_node_or_null(nm + "_Калітка") as MeshInstance3D
	var wn := house.get_node_or_null(nm + "_Стіни") as MeshInstance3D
	if door == null or gate == null or wn == null:
		return {}
	var flat := func(v: Vector3) -> Vector3: return Vector3(v.x, 0, v.z)
	# перед хати — бік стін, де двері
	var wb := wn.get_aabb()
	var wc_h: Vector3 = wn.transform * wb.get_center()
	var dc_h: Vector3 = door.transform * door.get_aabb().get_center()
	var rel := (dc_h - wc_h) / (wb.size * 0.5)
	var fl := Vector3(signf(rel.x), 0, 0) if absf(rel.x) > absf(rel.z) else Vector3(0, 0, signf(rel.z))
	var front: Vector3 = flat.call(house.global_transform.basis * fl).normalized()
	var hc: Vector3 = flat.call(wn.global_transform * wb.get_center())
	var dc: Vector3 = flat.call(door.global_transform * door.get_aabb().get_center())
	var gc: Vector3 = flat.call(gate.global_transform * gate.get_aabb().get_center())
	var e := {"pos": house.global_position, "door": door, "gate": gate, "door_at": dc,
		"inside": dc - front * 0.9, "door_out": dc + front * 1.0,
		"gate_at": gc, "gate_in": gc - front * 1.1, "gate_out": gc + front * 1.1, "street": gc + front * 1.8}
	e["entry"] = [e["street"]]
	# велосипед — за тином обабіч хвіртки (з боку своєї хати), уздовж тину
	var along := Vector3(-front.z, 0, front.x)
	if along.dot(hc - gc) < 0.0:
		along = -along
	e["bike"] = Transform3D(Basis(Vector3.UP, atan2(along.x, along.z)), gc + front * 0.8 + along * 2.3)
	return e


func church_info() -> Dictionary:
	## Точки церкви для бабусі (світові координати): хвіртка двору, двостулкові двері, де стати в нефі.
	## Порожній словник — церкви (ще) немає.
	var misc: Node = root.get_node_or_null("bz_misc") if root else null
	var ch: Node3D = (misc.get_node_or_null("Церква") as Node3D) if misc else null
	if ch == null or not ch.is_inside_tree():
		return {}
	var T := ch.global_transform
	var flat := func(v: Vector3) -> Vector3: return Vector3(v.x, 0, v.z)
	var yard_z: float = CHURCH_YARD.end.y
	var doors_n: Array = []
	for n in ch.find_children("*Двері*", "MeshInstance3D", false, false):
		doors_n.append(n)
	var priest: Dictionary = {}
	for s in sellers:
		if s.get("priest", false):
			priest = s
			break
	return {
		"gate": ch.get_node_or_null("Церква_Калітка"),
		"gate_at": flat.call(T * Vector3(0, 0, yard_z)),
		"gate_out": flat.call(T * Vector3(0, 0, yard_z + 1.6)),
		"gate_in": flat.call(T * Vector3(0, 0, yard_z - 1.5)),
		"doors": doors_n,
		"door_at": flat.call(T * Vector3(0, 0, 4.08)),
		"door_out": flat.call(T * Vector3(0, 0, 5.4)),
		"inside": flat.call(T * Vector3(0, 0, 3.0)),
		"nave": flat.call(T * Vector3(-0.6, 0, 1.5)),        # у проході між лавами, перед іконостасом
		"altar": flat.call(T * Vector3(0, 0, -3.0)),
		"priest": priest,
	}


func npc_door(n: Node, open: bool, from := Vector3.INF) -> void:
	## Працівник ферми сам відчиняє (і тримає) або зачиняє двері чи хвіртку.
	if n == null:
		return
	for d in doors:
		if d["node"] != n:
			continue
		if open:
			if from != Vector3.INF and float(d["k"]) < 0.05:
				_swing_away(d, from)
			d["npc"] = int(d.get("npc", 0)) + 1
			d["want"] = 1.0
		else:
			d["npc"] = maxi(0, int(d.get("npc", 0)) - 1)
		return
const VILLAGE_WELL := Vector3(13.0, 0, 58.0)
const VILLAGE_GARDEN := Vector3(0, 0, -9.4)      # центр городу (6.4 × 4.6 м) у системі садиби: за заднім тином (z = -6.4)


func _vput(lib: Node, holder: Node3D, inv: Transform3D, src: String, w: Transform3D) -> Node3D:
	var s := lib.find_child(src, true, false) as Node3D
	if s == null:
		s = lib.find_child(src + "_0*", true, false) as Node3D          # Blender міг дописати .001
	if s == null:
		return null
	var n := s.duplicate() as Node3D
	holder.add_child(n)
	n.transform = inv * w
	return n


func _path_piece(lib: Node, holder: Node3D, inv: Transform3D, pos: Vector3, bs: Basis, p0: Vector3, p1: Vector3) -> void:
	## Шматок стежки від p0 до p1 (у системі садиби). «Стежка_10м» лежить від z = -10 до 0 (початок — на кінці),
	## тож ставимо її кінцем у p1; з обох боків трохи довша — на зламах без щілин.
	var L2 := p0.distance_to(p1)
	if L2 < 0.4:
		return
	const PW := 0.6                                   # пів ширини стежки
	const PY := 0.025
	var a := pos + bs * p0
	var b := pos + bs * p1
	var d2 := Vector2(b.x - a.x, b.z - a.z).normalized()
	var sd := Vector3(-d2.y, 0, d2.x) * PW
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = [a + sd, b + sd, a - sd, a - sd, b + sd, b - sd]
	# круглі кінці — шматки зливаються на зламах і перехрестях без щілин і кутів
	for c in [a, b]:
		for k in 20:
			var a0 := TAU * k / 20.0
			var a1 := TAU * (k + 1) / 20.0
			pts.append(c)
			pts.append(c + Vector3(cos(a1), 0, sin(a1)) * PW)
			pts.append(c + Vector3(cos(a0), 0, sin(a0)) * PW)
	pts.reverse()                                     # лицем угору (інакше видно зворот — темна смуга)
	for v in pts:
		st.set_normal(Vector3.UP)
		st.add_vertex(inv * Vector3((v as Vector3).x, PY, (v as Vector3).z))
	var mi := MeshInstance3D.new()
	mi.name = "Стежка"
	mi.mesh = st.commit()
	mi.material_override = Util.road_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi, true)


func _road_grid() -> Dictionary:
	## Трикутники доріг базару (x, z), розкладені по клітинках 4 м — щоб швидко знайти, де вулиця.
	var out := {}
	var rd := root.find_child("Дороги", true, false) as MeshInstance3D
	if rd == null or rd.mesh == null:
		return out
	var f := rd.mesh.get_faces()
	var xf := rd.global_transform
	for i in range(0, f.size() - 2, 3):
		var a := xf * f[i]
		var b := xf * f[i + 1]
		var c := xf * f[i + 2]
		var tri := PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])
		var x0 := int(floor(minf(a.x, minf(b.x, c.x)) / 4.0))
		var x1 := int(floor(maxf(a.x, maxf(b.x, c.x)) / 4.0))
		var z0 := int(floor(minf(a.z, minf(b.z, c.z)) / 4.0))
		var z1 := int(floor(maxf(a.z, maxf(b.z, c.z)) / 4.0))
		for gx in range(x0, x1 + 1):
			for gz in range(z0, z1 + 1):
				var key := Vector2i(gx, gz)
				if not out.has(key):
					out[key] = []
				out[key].append(tri)
	return out


func _on_bz_road(grid: Dictionary, p: Vector3) -> bool:
	var key := Vector2i(int(floor(p.x / 4.0)), int(floor(p.z / 4.0)))
	if not grid.has(key):
		return false
	var q := Vector2(p.x, p.z)
	for tri in grid[key]:
		var t: PackedVector2Array = tri
		if Geometry2D.point_is_inside_triangle(q, t[0], t[1], t[2]):
			return true
	return false


func _house_paths(lib: Node, holder: Node3D, inv: Transform3D) -> void:
	## Стежки до хвірток хат базару: з вулиці — до калітки, від калітки — до ґанку.
	var hs: Node3D = root.get_node_or_null("bz_houses")
	if hs == null:
		return
	var grid := _road_grid()
	var nb := 0
	for h in hs.get_children():
		var hn := String(h.name)
		if not (h is Node3D) or h is MeshInstance3D or not hn.begins_with("Хата") or hn.begins_with("Село_"):
			continue
		var kal := (h as Node3D).find_child("*Калітка", false, false) as MeshInstance3D
		if kal == null:
			continue
		var ht := (h as Node3D).global_transform
		var pos := ht.origin
		var bs := ht.basis.orthonormalized()
		var green := hn.begins_with("Хата_Зелена")
		# калітка (центр) і куди від неї «назовні» — у системі хати
		var kc: Vector3 = bs.inverse() * (kal.global_transform * kal.get_aabb().get_center() - pos)
		kc.y = 0.0
		var out_dir: Vector3 = Vector3(0, 0, 1) if green else Vector3(-1, 0, 0)
		var inner := kc - out_dir * 1.2
		var porch: Vector3 = Vector3(-2.6, 0, 5.0) if green else Vector3(-6.9, 0, 0.0)
		var corner: Vector3 = Vector3(porch.x, 0, inner.z) if green else Vector3(inner.x, 0, porch.z)
		# з вулиці: шукаємо найближчу дорогу назовні (до 14 м), інакше — коротка стежка 2 м
		var reach := 2.0
		var s := 1.0
		while s <= 14.0:
			if _on_bz_road(grid, pos + bs * (kc + out_dir * s)):
				reach = s + 0.5
				break
			s += 0.5
		_path_piece(lib, holder, inv, pos, bs, kc + out_dir * reach, kc)
		_path_piece(lib, holder, inv, pos, bs, kc, inner)
		_path_piece(lib, holder, inv, pos, bs, inner, corner)
		_path_piece(lib, holder, inv, pos, bs, corner, porch)
		# лавочка біля хати: за тином обабіч хвіртки (з того боку, де немає воріт), сидінням до вулиці
		var lat := Vector3(out_dir.z, 0, -out_dir.x)
		if kc.dot(lat) > 0.0:
			lat = -lat
		var bbs := bs * Basis(Vector3.UP, atan2(out_dir.x, out_dir.z))
		nb += 1
		var bench := _vput(lib, holder, inv, "Лавка_спинка" if nb % 2 == 0 else "Лавка", Transform3D(bbs, pos + bs * (kc + out_dir * 0.55 + lat * 2.4)))
		if bench is MeshInstance3D:
			var bab := (bench as MeshInstance3D).get_aabb()
			var ba := Util.pick_area("bz_furn", bab.size + Vector3(0.12, 0.12, 0.12), bab.get_center())
			ba.set_meta("act", "sit")
			ba.set_meta("box", bab)
			ba.set_meta("edge", true)                  # Ніка сідає на край лавочки
			ba.set_meta("face", bbs * Vector3(0, 0, 1))
			bench.add_child(ba)


func _stall_trees() -> void:
	## Дерева за ларьками: за кожним рядом ларьків, за 7 м від їхніх задніх стінок.
	var mn := root.get_node_or_null("bz_misc") as Node3D
	if mn == null:
		return
	var src := mn.find_child("Дерево", false, false) as Node3D
	if src == null:
		return
	var grid := _road_grid()
	var wo = get_parent()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7707
	# ряди ларьків у файлі: z = 0 (задні стінки на z = -1.02) і z = 6.32 (задні стінки на z = 7.34), уздовж x від 3.4 до 24.6
	var k := 0
	for zr in [-1.02 - 7.0, 6.32 + 1.02 + 7.0]:
		for x in [4.0, 10.5, 17.0, 23.5]:
			k += 1
			var t := src.duplicate() as Node3D
			t.name = "Дерево_ларьки_%d" % k
			mn.add_child(t)
			t.position = Vector3(x + rng.randf_range(-0.6, 0.6), 0, zr)
			t.rotation = Vector3(0, rng.randf() * TAU, 0)
			t.scale = Vector3.ONE * rng.randf_range(0.85, 1.05)
			var gp := t.global_position
			if _on_bz_road(grid, gp):
				mn.remove_child(t)
				t.free()
				continue
			if wo and "trees" in wo:                  # стовбур твердий — як і в інших дерев базару (_setup_buildings)
				wo.trees.append([gp.x, gp.z])


func _wall_box(center: Vector3, yaw: float, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	walls.add_child(cs)
	cs.global_transform = Transform3D(Basis(Vector3.UP, yaw), center)


func _village_props() -> void:
	if not ResourceLoader.exists(DIR % "bz_village"):
		return
	var lib: Node3D = load(DIR % "bz_village").instantiate()
	var holder := Node3D.new()
	holder.name = "bz_village_props"
	root.add_child(holder)
	var inv := root.transform.affine_inverse()
	var wo = get_parent()
	var k := 0
	for vn in village_nodes:
		var h: Node3D = vn[0]
		var sp: Array = vn[1]
		var pos: Vector3 = sp[0]
		var bs := Basis(Vector3.UP, float(sp[1]))
		k += 1
		# двері хати: калітку ставимо просто навпроти них, стежка — від вулиці до калітки й далі до ґанку
		var hx := 6.0
		var zf := 7.2
		var zb := -6.4
		var dl := Vector3(0, 0, 2.5)
		var dmi := h.find_child("*Двері*", false, false) as MeshInstance3D
		if dmi:
			var dw := dmi.global_transform * dmi.get_aabb().get_center()
			var dd := bs.inverse() * (dw - pos)
			dl = Vector3(dd.x, 0, dd.z)
		var rel := dl - Vector3(0, 0, -1.0)
		var side := 0.0                                     # 0 — двері дивляться на вулицю, ±1 — убік
		if absf(rel.x) > absf(rel.z) * 1.2:
			side = signf(rel.x)
		var gx := clampf(dl.x, -hx + 1.2, hx - 1.2)
		var gz := clampf(dl.z, zb + 1.2, zf - 1.2)
		var sides := [[Vector3(-hx, 0, zf), Vector3(hx, 0, zf), side == 0.0, gx], [Vector3(hx, 0, zf), Vector3(hx, 0, zb), side > 0.0, gz],
			[Vector3(hx, 0, zb), Vector3(-hx, 0, zb), false, 0.0], [Vector3(-hx, 0, zb), Vector3(-hx, 0, zf), side < 0.0, gz]]
		var segs: Array = []
		for sd in sides:
			var p0: Vector3 = sd[0]
			var p1: Vector3 = sd[1]
			if not sd[2]:
				segs.append([p0, p1])
				continue
			var along := (p1 - p0).normalized()
			var g: float = sd[3]
			var gc := Vector3(g, 0, p0.z) if absf(along.x) > 0.5 else Vector3(p0.x, 0, g)
			var gh := 1.8 if (k == 1 and side == 0.0) else 0.75        # двір Ніки: широкий в'їзд для Волги (без хвіртки)
			segs.append([p0, gc - along * gh])
			segs.append([gc + along * gh, p1])
		var si := 0
		for sg in segs:
			var a: Vector3 = pos + bs * (sg[0] as Vector3)
			var b: Vector3 = pos + bs * (sg[1] as Vector3)
			var L := a.distance_to(b)
			if L < 0.3:
				continue
			var n := maxi(1, roundi(L / 3.0))
			var yaw := atan2(-(b.z - a.z), b.x - a.x)
			for i in n:
				var c := a.lerp(b, (i + 0.5) / float(n))
				si += 1
				var src := "Тин_глечики_3м" if si % 4 == 2 else "Тин_3м"
				_vput(lib, holder, inv, src, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(L / n / 3.0, 1.0, 1.0)), c))
			_wall_box((a + b) / 2.0 + Vector3(0, 0.65, 0), yaw, Vector3(L, 1.3, 0.14))
		var gate_xf := Transform3D(bs, pos + bs * Vector3(gx, 0, zf))
		if side != 0.0:
			gate_xf = Transform3D(bs * Basis(Vector3.UP, PI / 2.0), pos + bs * Vector3(side * hx, 0, gz))
		var gate: Node3D = null
		if not (k == 1 and side == 0.0):
			gate = _vput(lib, holder, inv, "Ворітця", gate_xf)
		var gleaf: MeshInstance3D = null
		if gate:
			var leaf := gate.find_child("Ворітця_стулка*", true, false) as MeshInstance3D
			if leaf:
				_add_door(leaf, h, true)
				gleaf = leaf
		_village_way(pos, bs, dmi, gleaf, dl, side, gx, gz, hx, zf)
		var bxl := gx + (2.6 if gx <= 0.0 else -2.6)
		var bench := _vput(lib, holder, inv, "Лавка_спинка" if k % 2 == 0 else "Лавка", Transform3D(bs, pos + bs * Vector3(bxl, 0, zf + 0.55)))
		if bench is MeshInstance3D:
			var bab := (bench as MeshInstance3D).get_aabb()
			var ba := Util.pick_area("bz_furn", bab.size + Vector3(0.12, 0.12, 0.12), bab.get_center())
			ba.set_meta("act", "sit")
			ba.set_meta("box", bab)
			ba.set_meta("edge", true)
			ba.set_meta("face", bs * Vector3(0, 0, 1))
			bench.add_child(ba)
		# стежки (шматок «Стежка_10м» — 10 м уздовж своєї осі z)
		var path := func(p0: Vector3, p1: Vector3) -> void:
			_path_piece(lib, holder, inv, pos, bs, p0, p1)
		if side == 0.0:
			path.call(Vector3(gx, 0, zf + 9.6), Vector3(gx, 0, zf))                   # з вулиці — до калітки
			path.call(Vector3(gx, 0, zf), Vector3(gx, 0, maxf(dl.z + 0.5, zb + 1.0)))  # від калітки — до дверей
		else:
			var ox := side * (hx + 0.8)
			path.call(Vector3(ox, 0, zf + 9.6), Vector3(ox, 0, gz))                    # уздовж тину — до бічної калітки
			path.call(Vector3(ox, 0, gz), Vector3(side * hx, 0, gz))
			path.call(Vector3(side * hx, 0, gz), Vector3(dl.x + side * 0.5, 0, gz))     # від калітки — до дверей
		# город і копиця — за тином позаду хати (раніше стояли між садибами, і тин сусіда йшов крізь грядки й копицю)
		_vput(lib, holder, inv, "Город", Transform3D(bs, pos + bs * VILLAGE_GARDEN))
		var hp := pos + bs * Vector3(4.8 if k % 2 == 1 else -4.8, 0, -8.6)
		var hay := _vput(lib, holder, inv, "Копиця" if k % 2 == 1 else "Копиця_мала", Transform3D(bs, hp))
		if hay is MeshInstance3D:
			_solid(hay as MeshInstance3D, true)
		if wo and "_obst" in wo:
			wo._obst.append([hp.x, hp.z, 1.1, 2.0])
	var well: Node3D = null      # криниця з журавлем стирчала з кута хати старого села — прибрано
	if well:
		for nm in ["Криниця_зруб", "Журавель_стовп"]:
			var m := well.find_child(nm + "*", true, false) as MeshInstance3D
			if m:
				_solid(m, true)
		if wo and "_obst" in wo:
			wo._obst.append([VILLAGE_WELL.x, VILLAGE_WELL.z, 1.0, 2.0])
			var post: Vector3 = VILLAGE_WELL + Basis(Vector3.UP, 0.4) * Vector3(-2.4, 0, 0)
			wo._obst.append([post.x, post.z, 0.35, 3.3])
	_house_paths(lib, holder, inv)
	lib.free()


# ------------------------------------------------------------------ у хатах: хліб і посуд на столі, подушки й ковдра, ікона, рушник, відро
var _props_lib: Node3D = null


func _prop(h: Node3D, src: String, at: Vector3, yaw: float, scl: Vector3) -> void:
	var s := _props_lib.find_child(src, true, false) as Node3D
	if s == null:
		s = _props_lib.find_child(src + "_0*", true, false) as Node3D
	if s == null:
		return
	var n := s.duplicate() as Node3D
	n.name = "Prop_" + src
	h.add_child(n)
	n.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scl), at)
	var list: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		list.append(n)
	for mi in list:
		(mi as MeshInstance3D).visibility_range_end = 24.0
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi != n:
			Util.make_takeable(mi as MeshInstance3D, "prop", 0.6)     # миски, глечики, горщики — можна взяти в руки


func _hut_props(b: Dictionary) -> void:
	if _props_lib == null:
		if not ResourceLoader.exists(DIR % "bz_hutprops"):
			return
		_props_lib = load(DIR % "bz_hutprops").instantiate()
	var h: Node3D = b["node"]
	var box: AABB = b["box"]
	if box.size == Vector3.ZERO:
		return
	var part := {}
	var pmi := {}
	for c in h.get_children():
		if not (c is MeshInstance3D):
			continue
		var mi := c as MeshInstance3D
		for key in ["Стіл", "Ліжко", "Постіль", "Піч"]:
			if String(mi.name).ends_with(key) and not part.has(key):
				part[key] = mi.transform * mi.get_aabb()
				pmi[key] = mi
	var mid := box.get_center()
	var floor_y: float = (part["Стіл"] as AABB).position.y if part.has("Стіл") else box.position.y
	if part.has("Стіл"):
		var t: AABB = part["Стіл"]
		var span := maxf(t.size.x, t.size.z)
		var depth := minf(t.size.x, t.size.z)
		var s := clampf(minf((span - 0.1) / 0.9, (depth - 0.06) / 0.45), 0.5, 1.0)
		# стільниця — справжня верхня площина сітки над серединою столу (а не верх коробки: продукти висіли в повітрі)
		var ty := _top_local([pmi["Стіл"]], t.get_center(), t.end.y + 0.01)
		if ty == -INF:
			ty = t.end.y
		var yaw_t := 0.0 if t.size.x >= t.size.z else PI / 2.0
		_prop(h, "Набір_стіл", Vector3(t.get_center().x, ty, t.get_center().z), yaw_t, Vector3.ONE * s)
		_table_food(h, Vector3(t.get_center().x, ty, t.get_center().z), yaw_t, s, span, depth)
	if part.has("Ліжко"):
		var bd: AABB = part["Ліжко"]
		var top: float = (part["Постіль"] as AABB).end.y if part.has("Постіль") else bd.end.y
		var bed_mis: Array = [pmi["Ліжко"]]
		if pmi.has("Постіль"):
			bed_mis.append(pmi["Постіль"])
		var lx := bd.size.x >= bd.size.z
		var ax := Vector3(1, 0, 0) if lx else Vector3(0, 0, 1)
		var blen := bd.size.x if lx else bd.size.z
		var bw := bd.size.z if lx else bd.size.x
		var bc := bd.get_center()
		var e1 := bc + ax * blen * 0.5
		var e2 := bc - ax * blen * 0.5
		var head := ax if Vector2(e1.x - mid.x, e1.z - mid.z).length() > Vector2(e2.x - mid.x, e2.z - mid.z).length() else -ax
		var yaw := PI / 2.0 if lx else 0.0
		# подушки й ковдра лягають на матрац (найвища площина постелі під ними, а не верх спинки ліжка)
		var pil := Vector3(bc.x, 0, bc.z) + head * (blen * 0.5 - 0.3)
		var bl := Vector3(bc.x, 0, bc.z) - head * 0.28
		var tp := _top_local(bed_mis, pil, top - 0.02)
		var tb := -INF
		for q in [bl, bl + head * 0.45, bl - head * 0.45]:
			tb = maxf(tb, _top_local(bed_mis, q, top - 0.02))
		if tp == -INF:
			tp = top
		if tb == -INF:
			tb = top
		_prop(h, "Набір_подушки", Vector3(pil.x, tp, pil.z), yaw, Vector3.ONE * clampf(bw / 0.95, 0.6, 1.0))
		_prop(h, "Набір_ковдра", Vector3(bl.x, tb + 0.005, bl.z), yaw, Vector3(bw * 0.95 / 1.6, 1.0, maxf(blen - 0.6, 0.6) / 1.9))
		# рушник — на найближчій до ліжка стіні
		var opts := [[bc.x - box.position.x, Vector3(box.position.x + 0.22, floor_y, bc.z), PI / 2.0],
			[box.end.x - bc.x, Vector3(box.end.x - 0.22, floor_y, bc.z), -PI / 2.0],
			[bc.z - box.position.z, Vector3(bc.x, floor_y, box.position.z + 0.22), 0.0],
			[box.end.z - bc.z, Vector3(bc.x, floor_y, box.end.z - 0.22), PI]]
		var best: Array = opts[0]
		for o in opts:
			if float(o[0]) < float(best[0]):
				best = o
		_prop(h, "Набір_рушник", best[1], float(best[2]), Vector3.ONE)
	# ікона — у кутку навскоси від печі (покуть)
	var stove: Vector3 = (part["Піч"] as AABB).get_center() if part.has("Піч") else mid + Vector3(1, 0, 1)
	var corner := Vector3.ZERO
	var far := -1.0
	for cx in [box.position.x + 0.35, box.end.x - 0.35]:
		for cz in [box.position.z + 0.35, box.end.z - 0.35]:
			var dd := Vector2(float(cx) - stove.x, float(cz) - stove.z).length()
			if dd > far:
				far = dd
				corner = Vector3(cx, 0, cz)
	var to_mid := Vector3(mid.x - corner.x, 0, mid.z - corner.z).normalized()
	_prop(h, "Набір_ікона", Vector3(corner.x, floor_y + 1.5, corner.z), atan2(to_mid.x, to_mid.z), Vector3.ONE)
	# відро з водою на ослоні — біля печі, з боку хати
	if part.has("Піч"):
		var pc: AABB = part["Піч"]
		var c := pc.get_center()
		var d := Vector3(mid.x - c.x, 0, mid.z - c.z)
		var dir := Vector3(signf(d.x), 0, 0) if absf(d.x) * pc.size.z > absf(d.z) * pc.size.x else Vector3(0, 0, signf(d.z))
		if dir == Vector3.ZERO:
			dir = Vector3(0, 0, 1)
		var perp := Vector3(-dir.z, 0, dir.x)
		var ext := pc.size.x * 0.5 if dir.x != 0.0 else pc.size.z * 0.5
		var ext2 := pc.size.z * 0.5 if dir.x != 0.0 else pc.size.x * 0.5
		var at := c + dir * (ext + 0.3) + perp * maxf(ext2 - 0.25, 0.0)
		_prop(h, "Набір_відро", Vector3(at.x, floor_y, at.z), atan2(dir.x, dir.z), Vector3.ONE)


func _top_local(mis: Array, p: Vector3, ymax: float) -> float:
	## Найвища горизонтальна поверхня сітки (у системі хати) просто над точкою p, нижча за ymax.
	var best := -INF
	for m in mis:
		var mi := m as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := mi.transform
		var tris: PackedVector3Array = mi.mesh.get_faces()
		for i in range(0, tris.size() - 2, 3):
			var a: Vector3 = xf * tris[i]
			var b: Vector3 = xf * tris[i + 1]
			var c: Vector3 = xf * tris[i + 2]
			var d := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
			if absf(d) < 1e-7:
				continue
			var l1 := ((b.x - p.x) * (c.z - p.z) - (c.x - p.x) * (b.z - p.z)) / d
			var l2 := ((c.x - p.x) * (a.z - p.z) - (a.x - p.x) * (c.z - p.z)) / d
			var l3 := 1.0 - l1 - l2
			if l1 < -0.001 or l2 < -0.001 or l3 < -0.001:
				continue
			var y := a.y * l1 + b.y * l2 + c.y * l3
			if y < ymax and y > best:
				best = y
	return best


# ------------------------------------------------------------------ їжа на столі: торкнешся — Ніка візьме й з'їсть (вип'є)
var table_items: Array = []           # {"parent", "xf", "kind", "node"}
var _food_t := 0.0


func _table_food(h: Node3D, top: Vector3, yaw: float, s: float, span: float, depth: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var ax := b * Vector3(1, 0, 0)
	var az := b * Vector3(0, 0, 1)
	var half_l := maxf(span * 0.5 - 0.12, 0.15)
	var half_w := maxf(depth * 0.5 - 0.1, 0.1)
	var spots := [["cup", ax * minf(half_l, 0.42) + az * minf(half_w, 0.18)], ["apple", -ax * minf(half_l, 0.42) + az * minf(half_w, 0.2)],
		["bun", -ax * minf(half_l, 0.3) - az * minf(half_w, 0.18)], ["pie", ax * minf(half_l, 0.28) - az * minf(half_w, 0.2)]]
	for sp in spots:
		var xf := Transform3D(b, top + (sp[1] as Vector3) + Vector3(0, 0.002, 0))
		var e := {"parent": h, "xf": xf, "kind": sp[0], "node": null}
		table_items.append(e)
		_food_spawn(e)


func _food_spawn(e: Dictionary) -> void:
	var n := Util.thing(String(e["kind"]))
	if n == null:
		return
	(e["parent"] as Node3D).add_child(n)
	n.transform = e["xf"]
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 26.0
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e["node"] = n


func food_refill(delta: float, nika: Vector3) -> void:
	## З'їдене з часом з'являється знову (коли Ніка далеко від тієї хати).
	_food_t += delta
	if _food_t < 5.0:
		return
	_food_t = 0.0
	for e in table_items:
		var n = e["node"]
		if n != null and is_instance_valid(n) and (n as Node3D).get_parent() == e["parent"]:
			e["t"] = 0.0
			continue
		e["t"] = float(e.get("t", 0.0)) + 5.0
		var hp: Vector3 = (e["parent"] as Node3D).global_position
		if float(e["t"]) > 180.0 and Vector2(hp.x - nika.x, hp.z - nika.z).length() > 25.0:
			e["t"] = 0.0
			_food_spawn(e)


# ------------------------------------------------------------------ мерехтіння підлоги
var _strip_cache := {}


func _strip_up_faces(mi: MeshInstance3D, y_max: float, from_surface: int, lower := 0.0) -> void:
	## Прибирає з сітки горизонтальні грані «обличчям угору» нижче y_max (у системі сітки),
	## у поверхнях, починаючи з from_surface. Вони лежали в одній площині з підлогою інтер'єру,
	## і телефон малював то одну, то другу — підлога мерехтіла смугами.
	## lower > 0 — не прибирати, а опустити ці грані на стільки метрів (темна основа під дошками).
	var src := mi.mesh
	if src == null:
		return
	var k := "%d_%.2f_%d_%.3f" % [src.get_rid().get_id(), y_max, from_surface, lower]
	if _strip_cache.has(k):
		mi.mesh = _strip_cache[k]
		return
	var out := ArrayMesh.new()
	var changed := false
	for s in src.get_surface_count():
		var arr: Array = src.surface_get_arrays(s)
		if s >= from_surface and arr[Mesh.ARRAY_INDEX] != null and arr[Mesh.ARRAY_NORMAL] != null:
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			var low := {}
			for i in range(0, idx.size() - 2, 3):
				var a := idx[i]
				var b := idx[i + 1]
				var c := idx[i + 2]
				if v[a].y < y_max and absf(v[a].y - v[b].y) < 0.003 and absf(v[a].y - v[c].y) < 0.003 \
						and (nr[a] + nr[b] + nr[c]).y > 2.85:
					changed = true
					if lower <= 0.0:
						continue
					low[a] = true
					low[b] = true
					low[c] = true
				keep.append(a)
				keep.append(b)
				keep.append(c)
			if keep.is_empty():
				continue
			arr[Mesh.ARRAY_INDEX] = keep
			if not low.is_empty():
				var v2 := v.duplicate()
				for q in low:
					v2[q] = v2[q] - Vector3(0, lower, 0)
				arr[Mesh.ARRAY_VERTEX] = v2
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(s))
	var res: Mesh = out if changed else src
	_strip_cache[k] = res
	mi.mesh = res


# ------------------------------------------------------------------ церква: убранство, огорожа, дерева
const ChurchIcons := preload("res://scripts/church_icons.gd")
const CHURCH_FLOOR := 0.58                         # висота підлоги церкви (у системі вузла «Церква»)
const CHURCH_YARD := Rect2(-13.5, -11.0, 27.0, 23.5)   # огорожа навколо церкви (x, z у системі церкви; двері — до +z)


func _church_extras(ch: Node3D, b: Dictionary) -> void:
	## Іконостас, ікони, престол, свічники й лави з Церква.blend (файл bz_church_in.glb),
	## огорожа як біля хат і дерева з грибного лісу довкола.
	if ResourceLoader.exists(DIR % "bz_church_in"):
		var inn: Node3D = load(DIR % "bz_church_in").instantiate()
		inn.name = "Убранство"
		ch.add_child(inn)
		inn.position = Vector3(0, CHURCH_FLOOR, 0)
		for n in inn.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var nm := String(mi.name)
			mi.visibility_range_end = 30.0
			mi.visibility_range_end_margin = 6.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if nm.begins_with("Лава"):
				_solid(mi, true)
				_furn(mi, "sit", b)                 # на лаві можна посидіти
			elif nm.begins_with("ЦІконостас") or nm.begins_with("ЦПрестол"):
				_solid(mi, true)
	ChurchIcons.build(ch, CHURCH_FLOOR)          # ікони на іконостасі й стінах, лампадки, доріжка
	_church_fence(ch)
	_church_trees(ch)
	var sd := _add_folk("pavlo", ch, Vector3(0, CHURCH_FLOOR, -0.1), 0.0, 1.78, PRIEST_LINES[0])
	if not sd.is_empty():
		sd["front"] = ch.global_transform * Vector3(0, 0, 1.3)
		sd["lines"] = PRIEST_LINES
		sd["priest"] = true                  # торкання → меню батюшки (main.gd: _priest_menu)


func _fence_mats() -> Dictionary:
	## Матеріали паркану біля хат (bz_fence.glb): стовп, брус, штахетина.
	var out := {}
	var fc: Node = root.get_node_or_null("bz_fence")
	if fc:
		for n in fc.find_children("*", "MeshInstance3D", true, false):
			var m := (n as MeshInstance3D).mesh
			for s in m.get_surface_count():
				var mt := m.surface_get_material(s)
				if mt:
					out[String(mt.resource_name)] = mt
			break
	if not out.has("Паркан_Стовп"):
		out["Паркан_Стовп"] = Util.mat(Color(0.71, 0.43, 0.21), 0.9)
	if not out.has("Паркан_Брус"):
		out["Паркан_Брус"] = Util.mat(Color(0.86, 0.63, 0.37), 0.9)
	if not out.has("Паркан_Штахет"):
		out["Паркан_Штахет"] = Util.mat(Color(0.8, 0.52, 0.27), 0.9)
	if not out.has("Паркан_Штахет_темний"):
		out["Паркан_Штахет_темний"] = out["Паркан_Штахет"]
	return out


func _church_fence(ch: Node3D) -> void:
	## Штахетний паркан довкола церкви (такий самий, як біля хат) з хвірткою навпроти дверей.
	var mats := _fence_mats()
	var holder := Node3D.new()
	holder.name = "Огорожа"
	ch.add_child(holder)
	var r := CHURCH_YARD
	var gate_w := 1.2
	# сторони: [початок, кінець] у системі церкви; передня сторона — з проходом для хвіртки
	var sides := [
		[Vector3(r.position.x, 0, r.end.y), Vector3(-gate_w * 0.5, 0, r.end.y)],
		[Vector3(gate_w * 0.5, 0, r.end.y), Vector3(r.end.x, 0, r.end.y)],
		[Vector3(r.end.x, 0, r.end.y), Vector3(r.end.x, 0, r.position.y)],
		[Vector3(r.end.x, 0, r.position.y), Vector3(r.position.x, 0, r.position.y)],
		[Vector3(r.position.x, 0, r.position.y), Vector3(r.position.x, 0, r.end.y)],
	]
	var pickets: Array = []
	var posts: Array = []
	for sd in sides:
		var a: Vector3 = sd[0]
		var e: Vector3 = sd[1]
		var L := a.distance_to(e)
		var dir := (e - a) / L
		var yaw := atan2(dir.x, dir.z) + PI / 2.0       # уздовж сторони — вісь x коробки
		var mid := (a + e) * 0.5
		var bs := Basis(Vector3.UP, yaw)
		for h in [0.32, 1.02]:
			holder.add_child(Util.box(Vector3(L, 0.07, 0.05), mats["Паркан_Брус"], mid + Vector3(0, h, 0), Vector3(0, rad_to_deg(yaw), 0)))
		var np := maxi(1, int(ceil(L / 2.6)))
		for i in np + 1:
			posts.append(Transform3D(bs, a + dir * (L * float(i) / float(np)) + Vector3(0, 0.72, 0)))
		var nk := int(L / 0.16)
		for i in nk:
			var p := a + dir * (0.08 + float(i) * 0.16)
			pickets.append(Transform3D(bs, p + Vector3(0, 0.66, 0) + bs * Vector3(0, 0, 0.035)))
		# тверда стінка для Ніки, коня й велосипеда
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(L, 1.4, 0.16)
		cs.shape = bx
		walls.add_child(cs)
		cs.global_transform = ch.global_transform * Transform3D(bs, mid + Vector3(0, 0.7, 0))
	holder.add_child(_mm(BoxMesh.new(), Vector3(0.12, 1.44, 0.12), mats["Паркан_Стовп"], posts))
	holder.add_child(_mm(BoxMesh.new(), Vector3(0.085, 1.28, 0.022), mats["Паркан_Штахет"], pickets))
	for c in holder.get_children():
		(c as GeometryInstance3D).visibility_range_end = 90.0
		(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_church_gate(ch, Vector3(0, 0, r.end.y), gate_w)


func _mm(mesh: BoxMesh, size: Vector3, mat: Material, xf: Array) -> MultiMeshInstance3D:
	mesh.size = size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	return mmi


func _church_gate(ch: Node3D, at: Vector3, w: float) -> void:
	## Хвіртка — копія хвіртки з подвір'я хати; відчиняється, коли підходить Ніка.
	var src: MeshInstance3D = null
	var hs: Node = root.get_node_or_null("bz_houses")
	if hs:
		for n in hs.find_children("*Калітка", "MeshInstance3D", true, false):
			src = n
			break
	if src == null:
		return
	var g := MeshInstance3D.new()
	g.name = "Церква_Калітка"
	g.mesh = src.mesh
	for s in src.get_surface_override_material_count():
		g.set_surface_override_material(s, src.get_surface_override_material(s))
	ch.add_child(g)
	var ab := src.get_aabb()
	# довгий бік хвіртки — уздовж x системи церкви, завіса — на лівому краю проходу
	var bs := Basis() if ab.size.x >= ab.size.z else Basis(Vector3.UP, -PI / 2.0)
	var lb := AABB(bs * ab.position, Vector3.ZERO)
	for i in 8:
		lb = lb.expand(bs * ab.get_endpoint(i))
	g.transform = Transform3D(bs, Vector3(at.x - w * 0.5 - lb.position.x, 0, at.z - lb.get_center().z))
	g.visibility_range_end = 70.0
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_door(g, ch, true)


const CHURCH_TREES := [
	[-17.5, -14.0], [-9.0, -15.5], [0.5, -16.0], [9.5, -15.0], [18.0, -13.5],
	[-18.5, -4.0], [-18.0, 6.0], [18.5, -3.5], [17.5, 7.0],
	[-11.5, -8.5], [11.5, -8.5], [-11.0, 9.0], [11.0, 9.5],
]


func _church_trees(ch: Node3D) -> void:
	## Берізки й сосни з грибного лісу — довкола церкви й у кутках церковного двору.
	var kinds := ["birch_b_lo", "pine_lo", "birch_a_lo", "pine_lo"]
	var heights := {"birch_b_lo": [7.0, 9.5], "pine_lo": [8.0, 11.0], "birch_a_lo": [6.5, 8.5]}
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	var holder := Node3D.new()
	holder.name = "Дерева"
	ch.add_child(holder)
	for t in CHURCH_TREES:
		var k: String = kinds[rng.randi() % kinds.size()]
		if not Models.exists(k):
			continue
		var hr: Array = heights[k]
		var tr := Models.spawn(holder, k, rng.randf_range(hr[0], hr[1]))
		if tr == null:
			continue
		tr.position = Vector3(float(t[0]), 0, float(t[1]))
		tr.rotation.y = rng.randf() * TAU
		for mi in tr.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).visibility_range_end = 170.0
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.3
		cy.height = 3.0
		cs.shape = cy
		walls.add_child(cs)
		cs.global_position = tr.global_position + Vector3(0, 1.5, 0)


# ------------------------------------------------------------------ сідло й вуздечка на продаж (біля ларька з інструментами)
const TACK_AT := Vector3(11.75, 0, 0.5)          # у системі базару: між ларьком інструментів і ларьком солодощів
var tack_holder: Node3D = null
var tack_goods: Array = []
var tack_sold := false


func _tack_stall() -> void:
	if not Models.exists("saddle"):
		return
	var h := Node3D.new()
	h.name = "TackStall"
	h.position = TACK_AT
	root.add_child(h)
	var wood := Util.mat(Color(0.45, 0.3, 0.18), 0.9)
	h.add_child(Util.mesh(PrismMesh.new(), wood, Vector3(0, 0.85, 0), Vector3(0, 90, 0), Vector3(0.5, 0.3, 0.7)))
	for sx in [-0.3, 0.3]:
		for sz in [-0.12, 0.12]:
			h.add_child(Util.box(Vector3(0.05, 0.72, 0.05), wood, Vector3(sx, 0.36, sz)))
	h.add_child(Util.box(Vector3(0.08, 2.1, 0.08), wood, Vector3(0, 1.05, 1.0)))
	var sd: Node3D = load(Models.DIR % "saddle").instantiate()
	h.add_child(sd)
	tack_goods.append(sd)
	if Models.exists("bridle"):
		var peg := Vector3(0, 1.95, 1.08)
		h.add_child(Util.box(Vector3(0.04, 0.04, 0.14), wood, peg))
		var br: Node3D = load(Models.DIR % "bridle").instantiate()
		br.basis = Basis(Vector3.UP, -PI / 2.0)
		br.position = peg - br.basis * Vector3(-1.3, 1.4, 0)
		h.add_child(br)
		tack_goods.append(br)
	var lb := Label3D.new()
	lb.text = "Сідло й вуздечка — 30 грн"
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.font_size = 40
	lb.outline_size = 8
	lb.pixel_size = 0.003
	lb.modulate = Color(1, 0.95, 0.75)
	lb.outline_modulate = Color(0.25, 0.12, 0.05)
	lb.position = Vector3(0, 1.4, 0.1)
	h.add_child(lb)
	tack_goods.append(lb)
	h.add_child(Util.pick_area("bz_tack", Vector3(0.9, 1.6, 1.3), Vector3(0, 0.8, 0.3)))
	tack_holder = h


func sell_tack() -> void:
	tack_sold = true
	for g in tack_goods:
		(g as Node3D).visible = false


# ------------------------------------------------------------------ задні вулиці: двійники продавців
## У другому ряду хат (позаду хат продавців) поселено «двійників» базарних продавців: та сама постать, але інший колір одягу
## і трохи інший зріст. Удень стоять на вулиці біля своєї хвіртки, увечері йдуть додому й лягають, зранку виходять — як продавці.
## Торкнись — скажуть репліку. Ларька в них немає (купити нічого).
const VILLAGERS := [
	{"kind": "file", "src": "bz_seller_bread", "hut": "Хата_03", "scale": 0.97, "hue": 0.33, "sat": 1.05, "val": 1.0, "turn": 0.5, "side": 1.6, "voice": "vl_orysia",
		"lines": ["Добрий день, Ніко! Я Орися, тутешня. Вранці так смачно пахне хлібом із базару!", "Я вдома господарюю: борщ, вареники, а діти — по двору.", "Заходь до нас на чай, поки сонечко не сіло!"]},
	{"kind": "file", "src": "bz_seller_m1", "hut": "Хата_02", "scale": 1.04, "hue": 0.5, "sat": 0.9, "val": 0.95, "turn": -0.4, "side": -1.6, "voice": "vl_stepan",
		"lines": ["Здоров, Ніко! Я Степан. Стріху лагодив, а тепер відпочиваю.", "Чуєш, вітер піднявся? Буде дощ — по колінах чую.", "Господаря по руках видно, а не по словах."]},
	{"kind": "file", "src": "bz_seller_w2", "hut": "Хата", "scale": 0.95, "hue": 0.18, "sat": 1.0, "val": 1.08, "turn": 0.3, "side": 1.6, "voice": "vl_maryana",
		"lines": ["Добрий день, Ніко! Я Мар'яна. Пряники пекла — хоч понюхай!", "Дітвора бігає, а я хоч на хвилинку присіла.", "Гарна в нас вулиця, правда? Тиха, затишна."]},
	{"kind": "file", "src": "bz_seller_girl", "hut": "Хата_Зелена", "scale": 0.97, "hue": 0.7, "sat": 1.1, "val": 1.0, "turn": -0.5, "side": -1.6, "voice": "vl_oksana",
		"lines": ["Привіт, Ніко! Я Оксана. Допомагаю мамі по господарству.", "Коли яблуні цвітуть — на всю вулицю пахне!", "Гралася б із тобою, та ще посуд мити…"]},
	{"kind": "file", "src": "bz_seller_bread", "hut": "Хата_Зелена_02", "scale": 1.02, "hue": 0.62, "sat": 0.9, "val": 1.1, "turn": 0.4, "side": 1.6, "voice": "vl_hanna",
		"lines": ["Добрий вечір, Ніко! Я Ганна. Хліб пеку у своїй печі.", "Піч у хаті — найголовніша: і гріє, і годує.", "Заходь у гості, чаю з травами заварю."]},
	{"kind": "folk", "src": "verka", "hut": "Хата_Зелена_03", "h": 1.52, "scale": 0.95, "hue": 0.4, "sat": 1.0, "val": 1.0, "turn": -0.3, "side": -1.6, "voice": "vl_yavdokha",
		"lines": ["Доброго здоров'я, дитино! Я Явдоха, травами лікую.", "Ромашка — від нервів, чебрець — від кашлю. Запам'ятай!", "Трави збирай до півдня, поки роса не зійшла."]},
	{"kind": "folk", "src": "vakula", "hut": "Хата_Зелена_04", "h": 1.85, "scale": 1.03, "hue": 0.78, "sat": 0.95, "val": 1.05, "turn": 0.5, "side": 1.6, "voice": "vl_levko",
		"lines": ["Здоров був, Ніко! Я Левко. На річку збираюся, рибки наловити.", "Риба любить тишу. І терплячих.", "Як щось зловлю — тебе пригощу!"]},
	{"kind": "folk", "src": "tymofii", "hut": "Хата_Зелена_05", "h": 1.63, "scale": 0.96, "hue": 0.28, "sat": 1.0, "val": 0.95, "turn": -0.4, "side": -1.6, "voice": "vl_opanas",
		"lines": ["Доброго дня, Ніко! Я Опанас, бджіл доглядаю.", "Коли бджоли гудуть спокійно — і на душі спокійно.", "Меду хочеш? Липовий — як сонце в ложці!"]},
]
const TINT_CODE := """shader_type spatial;
render_mode %s;
uniform sampler2D tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 base_col = vec4(1.0);
uniform sampler2D keep_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform float hue_shift = 0.0;
uniform float sat_mul = 1.0;
uniform float val_mul = 1.0;
uniform float rough = 0.85;
uniform float metal = 0.0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void fragment() {
	vec3 c = texture(tex, UV).rgb * base_col.rgb;
	vec3 h = rgb2hsv(c);
	float hue_d = min(h.x, 1.0 - h.x);
	float skin = (1.0 - smoothstep(0.07, 0.13, hue_d)) * smoothstep(0.08, 0.16, h.y) * (1.0 - smoothstep(0.62, 0.78, h.y)) * smoothstep(0.30, 0.42, h.z);
	skin = max(skin, texture(keep_tex, UV).r);   // маска обличчя/шкіри (assets/models/keep/<персонаж>.png) — ніколи не перефарбовується
	vec3 n = vec3(fract(h.x + hue_shift), clamp(h.y * sat_mul, 0.0, 1.0), clamp(h.z * val_mul, 0.0, 1.0));
	c = mix(hsv2rgb(n), c, skin);
	ALBEDO = pow(c, vec3(2.2));
	ROUGHNESS = rough;
	METALLIC = metal;
}
"""
static var _tint_shaders := {}


func _tint_shader(two_sided: bool) -> Shader:
	if not _tint_shaders.has(two_sided):
		var sh := Shader.new()
		sh.code = TINT_CODE % ("cull_disabled" if two_sided else "cull_back")
		_tint_shaders[two_sided] = sh
	return _tint_shaders[two_sided]


func _tint_model(m: Node3D, hue: float, sat: float, val: float, src: String = "") -> void:
	## Перефарбовує одяг: зсув відтінку текстури (обличчя й шкіра не змінюються: колірна маска + keep-маска з tools/make_keep_masks.py).
	var keep_path := "res://assets/models/keep/%s.png" % src
	var keep_tex: Texture2D = load(keep_path) if src != "" and ResourceLoader.exists(keep_path) else null
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var bm := mi.get_active_material(i) as BaseMaterial3D
			if bm == null:
				continue
			var sm := ShaderMaterial.new()
			sm.shader = _tint_shader(bm.cull_mode == BaseMaterial3D.CULL_DISABLED)
			if bm.albedo_texture != null:
				sm.set_shader_parameter("tex", bm.albedo_texture)
			sm.set_shader_parameter("base_col", bm.albedo_color)
			if keep_tex != null:
				sm.set_shader_parameter("keep_tex", keep_tex)
			sm.set_shader_parameter("hue_shift", hue)
			sm.set_shader_parameter("sat_mul", sat)
			sm.set_shader_parameter("val_mul", val)
			sm.set_shader_parameter("rough", bm.roughness)
			sm.set_shader_parameter("metal", bm.metallic)
			mi.set_surface_override_material(i, sm)


func _make_villagers() -> void:
	var hs: Node = root.get_node_or_null("bz_houses")
	if hs == null:
		return
	var k := 0
	for v in VILLAGERS:
		var house := hs.get_node_or_null(String(v["hut"])) as Node3D
		if house == null:
			continue
		var sc: float = v["scale"]
		var r := _home_route(null, house, 1.7 * sc, float(v["side"]))
		if r.is_empty():
			continue
		var start: Vector3 = r["start"]
		var fr: Vector3 = r["front"]
		var lines: Array = v["lines"]
		var n0 := sellers.size()
		if String(v["kind"]) == "file":
			_add_seller(String(v["src"]), Vector2(start.x, -start.z), String(lines[0]), false)
		else:
			_add_folk(String(v["src"]), root, start, 0.0, float(v["h"]), String(lines[0]), false)
		if sellers.size() == n0:
			continue
		var sd: Dictionary = sellers[sellers.size() - 1]
		var hn: Node3D = sd["node"]
		if String(v["kind"]) == "file":
			hn.scale = Vector3.ONE * sc
		_tint_model(sd["model"], float(v["hue"]), float(v["sat"]), float(v["val"]), String(v["src"]))
		var yaw0 := atan2(fr.x, fr.z) + float(v["turn"])
		hn.position = start
		hn.rotation.y = yaw0
		sd["lines"] = lines
		sd["voice"] = String(v["voice"])
		sd["h"] = 1.7 * sc
		sd["route"] = r
		sd["house"] = house
		sd["stall_p"] = start
		sd["yaw0"] = yaw0
		sd["st"] = ""
		sd["off"] = 1.0 + k * 0.15              # виходять на вулицю й ідуть додому трохи пізніше за продавців
		sd["vl"] = true
		sd["church"] = true                     # у неділю — на службу (місця на широких лавах вистачає всім)
		var seat_n := 0
		for o in sellers:
			if o.has("seat"):
				seat_n += 1
		sd["seat"] = seat_n % CHURCH_SEATS.size()
		var ap: AnimationPlayer = sd["ap"]
		sd["walk"] = Models.find_anim(ap, ["walking", "walk"])
		sd["sit_anim"] = Models.find_anim(ap, ["stand_to_sit"])
		sd["stand_anim"] = Models.find_anim(ap, ["sit_to_stand"])
		if ap and String(sd["walk"]) != "":
			Models.set_loop(ap, [sd["walk"]])
		if ap and String(sd["sit_anim"]) != "":
			ap.get_animation(sd["sit_anim"]).loop_mode = Animation.LOOP_NONE
		k += 1


# ------------------------------------------------------------------ Андрійко: син молочниці Мотрі, бігає по базару й вулицях
func _make_boy() -> void:
	var mother := {}
	for o in sellers:
		if String(o.get("shop", "")) == "dairy" and o.has("house") and o.has("route"):
			mother = o
			break
	if mother.is_empty() or not Models.exists(KID_ID):
		return
	var house := mother["house"] as Node3D
	var r := _home_route(null, house, KID_H, 1.8)
	if r.is_empty():
		return
	r.erase("sit_at")                              # за столом не сидить — після гулянь одразу в ліжко
	var start: Vector3 = r["start"]
	var fr: Vector3 = r["front"]
	var sd := _add_folk(KID_ID, root, start, 0.0, KID_H, String(KID_LINES[0]), false)
	if sd.is_empty():
		return
	# ліжко одне на двох: мама лягає ближче до стіни, син — з краю
	var mr: Dictionary = mother["route"]
	if mr.has("bed_lat") and r.has("bed_lat"):
		var lat: Vector3 = r["bed_lat"]
		mr["bed_root"] = (mr["bed_root"] as Vector3) - lat * 0.22
		r["bed_root"] = (r["bed_root"] as Vector3) + lat * 0.22
	var hn: Node3D = sd["node"]
	var yaw0 := atan2(fr.x, fr.z) + 0.4
	hn.position = start
	hn.rotation.y = yaw0
	sd["lines"] = KID_LINES
	sd["voice"] = "vl_andriyko"
	sd["name"] = KID_NAME
	sd["voc"] = "Андрійку"
	sd["h"] = KID_H
	sd["route"] = r
	sd["house"] = house
	sd["stall_p"] = start
	sd["yaw0"] = yaw0
	sd["st"] = ""
	sd["off"] = 0.3
	sd["vl"] = true
	sd["kid"] = true
	sd["chat_lines"] = KID_CHAT
	sd["buy_hi"] = "Добрий день! А можна подивитись?"
	sd["buy_bye"] = "Дякую! Побіг я далі!"
	sd["church"] = true                          # у неділю — на службу разом з мамою
	var seat_n := 0
	for o in sellers:
		if o.has("seat"):
			seat_n += 1
	sd["seat"] = seat_n % CHURCH_SEATS.size()
	var ap: AnimationPlayer = sd["ap"]
	sd["walk"] = Models.find_anim(ap, ["walking", "walk"])
	sd["run"] = Models.find_anim(ap, ["running", "run"])
	sd["sit_anim"] = Models.find_anim(ap, ["stand_to_sit"])
	sd["stand_anim"] = Models.find_anim(ap, ["sit_to_stand"])
	if ap:
		Models.set_loop(ap, [sd["walk"], sd["run"]])
		if String(sd["sit_anim"]) != "":
			ap.get_animation(sd["sit_anim"]).loop_mode = Animation.LOOP_NONE
	kid_sd = sd


func _kid_pick(s: Dictionary, mates: Array) -> void:
	## Хлопець не сидить на місці: то біжить до ларька, то мчить у гості до сусідів, то робить коло базаром,
	## то грається з другим хлопцем, то біжить селом, а часом — до ставка (з товаришем, якщо той вільний).
	var bud := _kid_buddy(s)
	var q := randf()
	if not bud.is_empty() and q < 0.3:
		_kid_play(s, bud)
		return
	if q < 0.42:
		_kid_lake(s, bud if randf() < 0.6 else {})
		return
	if randf() < 0.3:
		_kid_village_run(s)
		return
	var r := randf()
	if r < 0.4:
		_vl_market(s)
	elif r < 0.6 and not mates.is_empty():
		_vl_visit(s, mates[randi() % mates.size()])
	else:
		_kid_lap(s)


func _kid_lap(s: Dictionary) -> void:
	## Біжить із вулиці в прохід між ларьками, до одного з кінців, і назад.
	var st0: Vector3 = s["stall_p"]
	var xs := [14.0, 18.5, 23.0]
	var xe: float = xs[randi() % xs.size()]
	var gap := Vector3(VL_GAP_X, 0, st0.z)
	var aisle := Vector3(VL_GAP_X, 0, VL_AISLE_Z)
	s["partner"] = null
	_vl_go(s, [st0, gap, aisle, Vector3(xe, 0, VL_AISLE_Z), aisle, gap, st0], "lap")


func kid_tag(s: Dictionary) -> void:
	## «Наздоганяйки»: хлопець кричить «Наздоганяй!» і мчить; Ніка може його впіймати, але бігає він хутко.
	s["talk_t"] = 0.0
	s["guest"] = null
	s["tag_t"] = 28.0
	match String(s.get("st", "")):
		"stall":
			_kid_lap(s)
		"buy", "chat":
			_vl_back(s)
		"walk":
			s["spd"] = KID_TAG
			_play(s, String(s.get("move_anim", s.get("run", ""))), 0.2, 0.7)
	_vl_say(s, "Наздоганяй, Ніко!")


func kid_go_market(s: Dictionary) -> void:
	## «Побігли на базар!» — хлопець мчить до ларька, Ніка може бігти слідом.
	s["talk_t"] = 0.0
	s["guest"] = null
	_vl_say(s, "Бігом за мною!")
	match String(s.get("st", "")):
		"stall":
			_vl_market(s)
		"buy", "chat":
			_vl_back(s)
		"walk":
			_play(s, String(s.get("move_anim", s.get("run", ""))), 0.2)


func _kid_tag_tick(s: Dictionary, delta: float) -> void:
	var t: float = s.get("tag_t", 0.0)
	if t <= 0.0:
		return
	s["tag_t"] = t - delta
	var hn: Node3D = s["node"]
	if _me != Vector3.INF and _me.distance_to(hn.global_position) < 1.1 and String(s.get("st", "")) == "walk":
		s["tag_t"] = 0.0
		seller_face(s, _me)
		_vl_say(s, "Піймала! Ну й швидка ж ти!")
		get_tree().create_timer(3.0).timeout.connect(func(): seller_talk_end(s))
		return
	if float(s["tag_t"]) <= 0.0 and String(s.get("st", "")) == "walk":
		s["spd"] = KID_RUN
		_vl_say(s, "Ага, не піймала!")


# ------------------------------------------------------------------ Леся: дівчина з другої вулиці — ходить вулицею, двором, у хату, на базар і в церкву
## Живе в хаті Ганни (Хата_Зелена_02), другий ряд хат за ларьками. Модель із Meshy (assets/models/lesya.glb), скелет Mixamo.
const LESYA_ID := "lesya"
const LESYA_NAME := "Леся"
const LESYA_HUT := "Хата_Зелена_02"           # у чиїй хаті живе (щоб переселити — змінити назву хати)
const LESYA_H := 1.78                          # зріст у грі, м
const LESYA_LINES := ["Привіт, Ніко! Я Леся. Живу в тітки Ганни, на нашій вулиці.", "Люблю гуляти селом, поки сонце не сіло!",
	"Чуєш, як пахне хлібом? То тітка Ганна пече!"]
const LESYA_TALK := [
	["Привіт, Лесю! Куди збираєшся?", "То на базар, то до церкви, то просто вулицею пройдусь. А ти?"],
	["Давно живеш у цьому селі?", "З дитинства. Тітка Ганна мене виростила, тож хата вже як рідна."],
	["Що ти любиш робити?", "Гуляти! І співати, коли ніхто не чує… ну, тепер ти чула."],
	["А що купуєш на базарі?", "Стрічки до коси, пряники… а найбільше — послухати новини від продавців."],
	["Ходиш до церкви?", "Щонеділі. Люблю, коли свічки горять і всі тихо стоять разом."],
	["Які в тебе плани на сьогодні?", "Двір підмести, хліб віднести сусідці, а ввечері — на лавці посидіти."],
]
const LESYA_GIFT := ["Ой, дякую, Ніко! Яка смакота!", "Це мені? Ну ти й добра!", "Дякую! Поділюся з тіткою Ганною."]
const LESYA_CHAT := ["Гарна нині погода!", "Піду-но я на базар.", "Тітка Ганна пироги пече!", "Люблю нашу вулицю.", "Ввечері буде тихо…"]
const LESYA_GO := {"street": "Гаразд, прогуляємось вулицею!", "yard": "Ходімо у двір!", "hut": "Зайдемо до хати?",
	"market": "На базар? Ходімо!", "church": "Піду до церкви, помолюся."}


func _make_lesya() -> void:
	if not Models.exists(LESYA_ID):
		return
	var hs: Node = root.get_node_or_null("bz_houses")
	var house := (hs.get_node_or_null(LESYA_HUT) as Node3D) if hs else null
	if house == null:
		return
	var r := _home_route(null, house, LESYA_H, -1.6, 1)       # стоїть по інший бік хвіртки від Ганни, сідає за стіл на іншому стільці
	if r.is_empty():
		return
	var start: Vector3 = r["start"]
	var fr: Vector3 = r["front"]
	var sd := _add_folk(LESYA_ID, root, start, 0.0, LESYA_H, String(LESYA_LINES[0]), false)
	if sd.is_empty():
		return
	# ліжко одне на двох із Ганною: Ганна лягає ближче до стіни, Леся — з краю
	for o in sellers:
		if o.has("vl") and o.get("house") == house and o != sd and o.has("route"):
			var mr: Dictionary = o["route"]
			if mr.has("bed_lat") and r.has("bed_lat"):
				var lat: Vector3 = r["bed_lat"]
				mr["bed_root"] = (mr["bed_root"] as Vector3) - lat * 0.22
				r["bed_root"] = (r["bed_root"] as Vector3) + lat * 0.22
			break
	var hn: Node3D = sd["node"]
	var yaw0 := atan2(fr.x, fr.z) - 0.5
	hn.position = start
	hn.rotation.y = yaw0
	sd["lines"] = LESYA_LINES
	sd["voice"] = "vl_lesya"
	sd["h"] = LESYA_H
	sd["route"] = r
	sd["house"] = house
	sd["stall_p"] = start
	sd["yaw0"] = yaw0
	sd["st"] = ""
	sd["off"] = 1.1
	sd["vl"] = true
	sd["lesya"] = true
	sd["chat_lines"] = LESYA_CHAT
	sd["buy_hi"] = "Добрий день! Що сьогодні гарного?"
	sd["buy_bye"] = "Дякую! Гарного дня!"
	sd["church"] = true                          # у неділю — на службу
	var seat_n := 0
	for o in sellers:
		if o.has("seat"):
			seat_n += 1
	sd["seat"] = seat_n % CHURCH_SEATS.size()
	var ap: AnimationPlayer = sd["ap"]
	sd["walk"] = Models.find_anim(ap, ["walking", "walk"])
	sd["sit_anim"] = Models.find_anim(ap, ["stand_to_sit"])
	sd["stand_anim"] = Models.find_anim(ap, ["sit_to_stand"])
	if ap:
		if String(sd["walk"]) != "":
			Models.set_loop(ap, [sd["walk"]])
		if String(sd["sit_anim"]) != "":
			ap.get_animation(sd["sit_anim"]).loop_mode = Animation.LOOP_NONE
	lesya_sd = sd


func _lesya_pick(s: Dictionary, mates: Array) -> void:
	## Не сидить на місці: то вулицею, то двором, то в хату, то на базар, то до церкви, то до сусідки.
	var r := randf()
	if r < 0.22:
		_lesya_do(s, "street")
	elif r < 0.42:
		_lesya_do(s, "yard")
	elif r < 0.60:
		_lesya_do(s, "hut")
	elif r < 0.80:
		_lesya_do(s, "market")
	elif r < 0.90:
		_lesya_do(s, "church")
	elif not mates.is_empty():
		_vl_visit(s, mates[randi() % mates.size()])
	else:
		_lesya_do(s, "street")


func _lesya_do(s: Dictionary, kind: String) -> void:
	match kind:
		"street":
			_lesya_stroll(s)
		"yard":
			_lesya_yard(s)
		"hut":
			_lesya_hut(s)
		"church":
			_lesya_church(s)
		_:
			_vl_market(s)


func _lesya_stroll(s: Dictionary) -> void:
	## Прогулянка вулицею: в один бік на 6–14 м, назад до хвіртки.
	var R: Dictionary = s["route"]
	var fr: Vector3 = R["front"]
	var st0: Vector3 = s["stall_p"]
	var along := Vector3(-fr.z, 0, fr.x) * (1.0 if randf() < 0.5 else -1.0)
	var dist := randf_range(6.0, 14.0)
	var out: Array = [st0]
	var n := maxi(2, int(dist / 3.0))
	for i in range(1, n + 1):
		out.append(st0 + along * (dist * float(i) / float(n)))
	var back: Array = out.duplicate()
	back.pop_back()
	back.reverse()
	s["partner"] = null
	_vl_go(s, out + back, "retstreet")


func _lesya_yard(s: Dictionary) -> void:
	## Крізь хвіртку у двір: до ганку, по двору туди-сюди, і назад на вулицю.
	var R: Dictionary = s["route"]
	var p: Array = R["pts"]
	var fr: Vector3 = R["front"]
	var lat := Vector3(-fr.z, 0, fr.x)
	var sg := 1.0 if randf() < 0.5 else -1.0
	var in_yard: Vector3 = p[2]
	var porch: Vector3 = p[3]
	var trip: Array = [p[0], p[1], in_yard, porch, porch + lat * sg * 2.2, in_yard + lat * sg * 2.6, in_yard - lat * sg * 2.0, in_yard, p[1], p[0]]
	s["partner"] = null
	_vl_go(s, trip, "retstreet")


func _lesya_hut(s: Dictionary) -> void:
	## У хату: двір, ганок, двері — і всередині (за столом сидить або стоїть біля порога).
	var R: Dictionary = s["route"]
	var trip: Array = (R["pts"] as Array).duplicate()
	s["hut_sit"] = R.has("sit_at") and randf() < 0.6
	if s["hut_sit"]:
		trip.append(R["sit_at"])
	s["partner"] = null
	_vl_go(s, trip, "hut")


func _lesya_arrive_hut(s: Dictionary) -> void:
	var R: Dictionary = s["route"]
	s["st"] = "hut"
	s["hut_t"] = randf_range(60.0, 150.0) if s.get("wife", false) else randf_range(25.0, 50.0)      # господині вдома довше
	s["pos"] = (s["node"] as Node3D).global_position
	if s.get("hut_sit", false):
		_upright(s, R["sit_at"], float(R["sit_yaw"]))
		_play(s, String(s["sit_anim"]) if String(s.get("sit_anim", "")) != "" else String(s.get("idle", "")), 0.3)
	else:
		_play(s, String(s.get("idle", "")), 0.3)


func _lesya_in_hut(s: Dictionary, delta: float, h: float, work: bool) -> void:
	## Усередині хати: сидить за столом чи стоїть; потім виходить тим самим шляхом (увечері — лягає спати, у неділю — до церкви).
	var R: Dictionary = s["route"]
	s["hut_t"] = float(s["hut_t"]) - delta
	if _church_time(s, h):
		_lesya_leave(s, _church_path(s), "church")
	elif not work:
		_lesya_leave(s, [R["bed_side"]], "bed")
	elif float(s["hut_t"]) <= 0.0:
		var back: Array = (s["trip"] as Array).duplicate()
		back.reverse()
		_lesya_leave(s, back.slice(1), "retstreet")


func _lesya_leave(s: Dictionary, path: Array, goal: String) -> void:
	## З хати: якщо сиділа — спершу встає; якщо стояла — одразу йде.
	if s.get("hut_sit", false):
		_stand_up(s, path, goal)
	else:
		if goal == "bed":
			s["after"] = "lie"
		_go(s, path, goal)


func _lesya_church(s: Dictionary) -> void:
	## У будній день зайти до церкви: вулицею, повз ларьки, проходом між лавами — постояти й назад.
	if _church_geo().is_empty():
		_vl_market(s)
		return
	var trip: Array = [s["stall_p"]]
	trip.append_array(_vl_to_aisle(s))
	trip.append_array(_church_inner(int(s["seat"])))
	s["partner"] = null
	_vl_go(s, trip, "cvisit")


func _lesya_arrive_church(s: Dictionary) -> void:
	_church_sit(s)
	s["st"] = "cvisit"
	s["cv_t"] = randf_range(30.0, 55.0)


func _lesya_in_church(s: Dictionary, delta: float, h: float, work: bool) -> void:
	s["cv_t"] = float(s["cv_t"]) - delta
	if _church_time(s, h):
		s["st"] = "csit"                          # почалась недільна служба — лишається слухати
	elif not work:
		_stand_up(s, _church_home_path(s), "chome")
	elif float(s["cv_t"]) <= 0.0:
		var back: Array = (s["trip"] as Array).duplicate()
		back.reverse()
		_stand_up(s, back.slice(1), "retstreet")


func lesya_go(s: Dictionary, kind: String) -> void:
	## Із меню: «прогуляймося вулицею / у двір / до хати / на базар / до церкви».
	s["talk_t"] = 0.0
	s["guest"] = null
	_vl_say(s, String(LESYA_GO.get(kind, "Гаразд!")))
	s["want"] = kind
	match String(s.get("st", "")):
		"buy", "chat":
			_vl_back(s)
		"hut":
			s["hut_t"] = 0.0
		"cvisit":
			s["cv_t"] = 0.0
		"walk":
			_play(s, String(s.get("move_anim", s.get("walk", ""))), 0.2)


# ------------------------------------------------------------------ двійники: базар, сусіди, посиденьки
const VL_GAP_X := 7.25            # щілина між першим і другим ларьками: з-за хат — у прохід (хати стоять обабіч, тин не заважає)
const VL_AISLE_Z := 3.16          # вісь проходу між рядами ларьків
const VL_CHAT := ["Як ваші справи?", "Гарний сьогодні день!", "На базарі казали, що ввечері буде дощ.", "Біжу, у печі вже пироги!",
	"Та що ви кажете!", "Дітвора знову бігає по вулиці.", "Ото погода — тільки б сіно сушити!", "Заходьте в гості, чай із травами заварю."]


func _vl_to_aisle(s: Dictionary) -> Array:
	var z0: float = (s["stall_p"] as Vector3).z
	return [Vector3(VL_GAP_X, 0, z0), Vector3(VL_GAP_X, 0, VL_AISLE_Z)]


func _vl_say(s: Dictionary, text: String) -> void:
	if not (s["model"] as Node3D).visible:
		return
	var lb: Label3D = s["label"]
	lb.text = Util.hero_text(text)
	lb.visible = true
	s["left"] = 3.0
	_play(s, String(s.get("talk", "")), 0.25)


func _vl_calm(s: Dictionary) -> void:
	## Договорив — знову стоїть спокійно.
	var ap: AnimationPlayer = s["ap"]
	var tk := String(s.get("talk", ""))
	if ap and tk != "" and float(s["left"]) <= 0.0 and ap.current_animation == tk:
		_play(s, String(s.get("idle", "")), 0.3)


func _vl_face(s: Dictionary, p: Vector3) -> void:
	var hn: Node3D = s["node"]
	var d := p - hn.position
	if Vector2(d.x, d.z).length() > 0.05:
		hn.rotation.y = lerp_angle(hn.rotation.y, atan2(d.x, d.z), 0.15)


func _vl_talk(s: Dictionary, delta: float) -> void:
	s["chat_t"] = float(s.get("chat_t", 0.0)) - delta
	if float(s["chat_t"]) <= 0.0:
		s["chat_t"] = randf_range(5.0, 9.0)
		var chat: Array = s.get("chat_lines", VL_CHAT)
		_vl_say(s, String(chat[randi() % chat.size()]))


func _vl_go(s: Dictionary, trip: Array, goal: String) -> void:
	s["trip"] = trip
	_go(s, trip.slice(1), goal)


func _vl_back(s: Dictionary) -> void:
	var p: Array = (s["trip"] as Array).duplicate()
	p.reverse()
	s["partner"] = null
	_go(s, p.slice(1), "retstreet")


func _vl_idle(s: Dictionary, delta: float) -> void:
	## Стоїть на вулиці біля хвіртки; час від часу йде на базар, до сусіда чи на посиденьки. Гість у нього — розмовляє.
	_vl_calm(s)
	var g = s.get("guest")
	if g != null:
		var gd: Dictionary = g
		var gs := String(gd.get("st", ""))
		if gs == "chat":
			_vl_face(s, (gd["node"] as Node3D).position)
			_vl_talk(s, delta)
			return
		if gs == "walk" and String(gd.get("goal", "")) == "visit":
			return                                   # гість іще йде — чекає
		s["guest"] = null
		_upright(s, s["stall_p"], float(s["yaw0"]))
		_play(s, String(s.get("idle", "")), 0.3)
	if s.get("lesya", false) and String(s.get("want", "")) != "":
		var wk := String(s["want"])
		s.erase("want")
		s["act_t"] = randf_range(10.0, 20.0)
		_lesya_do(s, wk)
		return
	s["act_t"] = float(s.get("act_t", randf_range(15.0, 50.0))) - delta
	if float(s["act_t"]) > 0.0:
		return
	s["act_t"] = randf_range(6.0, 15.0) if s.get("kid", false) else (randf_range(12.0, 30.0) if (s.get("lesya", false) or s.get("wife", false)) else randf_range(50.0, 120.0))
	var mates: Array = []
	for o in sellers:
		if o.has("vl") and o["node"] != s["node"] and String(o.get("st", "")) == "stall" and o.get("guest") == null:
			if (o["stall_p"] as Vector3).distance_to(s["stall_p"]) < 45.0:
				mates.append(o)
	if s.get("kid", false):
		_kid_pick(s, mates)
		return
	if s.get("lesya", false):
		_lesya_pick(s, mates)
		return
	if s.get("wife", false):
		_wife_pick(s, mates)
		return
	var r := randf()
	if r < 0.45 or mates.is_empty():
		_vl_market(s)
	elif r < 0.75:
		_vl_visit(s, mates[randi() % mates.size()])
	else:
		_vl_meet(s, mates[randi() % mates.size()])


func _vl_market(s: Dictionary) -> void:
	var cands: Array = []
	for o in sellers:
		if o.has("shop") and o.has("stall_p") and String(o.get("st", "")) == "stall":
			cands.append(o)
	if cands.is_empty():
		return
	var t: Dictionary = cands[randi() % cands.size()]
	var sp: Vector3 = t["stall_p"]
	var fr := Vector3(sp.x, 0, sp.z + (1.75 if sp.z < VL_AISLE_Z else -1.75))
	var st0: Vector3 = s["stall_p"]
	s["target"] = t
	_vl_go(s, [st0, Vector3(VL_GAP_X, 0, st0.z), Vector3(VL_GAP_X, 0, VL_AISLE_Z), Vector3(fr.x, 0, VL_AISLE_Z), fr], "market")


func _vl_visit(s: Dictionary, b: Dictionary) -> void:
	var a0: Vector3 = s["stall_p"]
	var b0: Vector3 = b["stall_p"]
	var d := a0 - b0
	d.y = 0.0
	s["partner"] = b
	b["guest"] = s
	_vl_go(s, [a0, b0 + d.normalized() * 1.5], "visit")


func _vl_meet(s: Dictionary, b: Dictionary) -> void:
	## Обоє виходять назустріч і зупиняються посередині вулиці побалакати.
	var a0: Vector3 = s["stall_p"]
	var b0: Vector3 = b["stall_p"]
	var m := (a0 + b0) * 0.5
	var d := b0 - a0
	d.y = 0.0
	d = d.normalized()
	s["partner"] = b
	b["partner"] = s
	_vl_go(s, [a0, m - d * 0.8], "meet")
	_vl_go(b, [b0, m + d * 0.8], "meet")


func _vl_arrive_market(s: Dictionary) -> void:
	s["st"] = "buy"
	s["act_t"] = 6.0
	s["stage"] = 0
	s["pos"] = (s["node"] as Node3D).global_position
	_play(s, String(s.get("idle", "")), 0.3)


func _vl_start_chat(s: Dictionary) -> void:
	s["st"] = "chat"
	s["act_t"] = randf_range(18.0, 30.0)
	s["chat_t"] = randf_range(0.5, 2.5)
	s["pos"] = (s["node"] as Node3D).global_position
	_play(s, String(s.get("idle", "")), 0.3)


func _vl_act(s: Dictionary, delta: float) -> void:
	## На базарі біля ларька (вітається, купує, дякує) або на розмові; потім іде назад.
	_vl_calm(s)
	s["act_t"] = float(s["act_t"]) - delta
	var a: float = s["act_t"]
	if String(s["st"]) == "buy":
		var t: Dictionary = s["target"]
		_vl_face(s, (t["node"] as Node3D).position)
		var stage: int = s["stage"]
		if stage == 0:
			s["stage"] = 1
			_vl_say(s, String(s.get("buy_hi", "Добрий день! Що сьогодні свіженького?")))
		elif stage == 1 and a < 4.0:
			s["stage"] = 2
			var goods: Array = GOODS.get(String(t.get("shop", "")), [])
			if not goods.is_empty() and not is_away(t):
				var g: Array = goods[randi() % goods.size()]
				seller_give(t)
				seller_say(t["node"], "%s — %d грн. Бери!" % [String(g[0]), int(g[1])])
		elif stage == 2 and a < 2.0:
			s["stage"] = 3
			_vl_say(s, String(s.get("buy_bye", "Дякую, гарного дня!")))
		elif a <= 0.0:
			_vl_back(s)
	else:
		var p = s.get("partner")
		if p != null:
			var pd: Dictionary = p
			_vl_face(s, (pd["node"] as Node3D).position)
		_vl_talk(s, delta)
		if a <= 0.0:
			_vl_back(s)


# ------------------------------------------------------------------ господині: удома, часом — на базар, до церкви й у медпункт
## Моделі з Meshy (assets/models/<id>.glb), скелет Mixamo. Живуть у хатах задніх вулиць (де вже хтось живе — ділять ліжко).
const WIVES := [
	{"id": "zoya", "name": "Зоя", "hut": "Хата_03", "h": 1.64, "side": -1.6, "voice": "vl_zoya",
		"lines": ["Добрий день, Ніко! Я Зоя, Орисина сестра.", "Тісто підходить — треба до печі бігти!", "Заходь, у нас завжди пиріжки знайдуться."]},
	{"id": "paraska", "name": "Параска", "hut": "Хата_05", "h": 1.6, "side": 1.6, "voice": "vl_paraska",
		"lines": ["Здрастуй, дитинко! Я баба Параска.", "Мій онук Костик знов десь бігає — не бачила?", "Старість — не радість, та з онуком весело."]},
	{"id": "halya", "name": "Галя", "hut": "Хата_Зелена_03", "h": 1.68, "side": 1.6, "voice": "vl_halya",
		"lines": ["Привіт, Ніко! Я Галя, Явдошина донька.", "Мама трави сушить, а я по господарству.", "Піду на базар — може, стрічку нову куплю."]},
	{"id": "khrystia", "name": "Христя", "hut": "Хата_Зелена_04", "h": 1.66, "side": -1.6, "voice": "vl_khrystia",
		"lines": ["Добрий день, Ніко! Я Христя, Левкова жінка.", "Левко на рибу пішов, а я на господарстві.", "Чоловік рибу ловить, а я юшку варю!"]},
	{"id": "kylyna", "name": "Килина", "hut": "Хата_Зелена_05", "h": 1.62, "side": 1.6, "voice": "vl_kylyna",
		"lines": ["Доброго здоров'я, Ніко! Я Килина, Опанасова жінка.", "Медку б тобі — та Опанас усе на базар поніс.", "Хата чиста — і на душі світло."]},
]
const WIFE_CHAT := ["Ой, і не кажіть!", "А в мене борщ на печі!", "Ходила вчора до медпункту — сестричка добра там.",
	"У неділю всі до церкви підемо?", "Дітвора наша знов до ставка бігала!", "Курей нагодувати ще треба."]
const MED_LINES := ["Добрий день! Щось голова болить…", "Я по ліки для сусідки.", "Сестричко, тиск поміряйте, будь ласка."]


func _share_bed(sd: Dictionary, house: Node3D, r: Dictionary) -> void:
	## Ліжко одне на двох: хто вже живе в хаті, лягає ближче до стіни, новенький — з краю (лише коли їх двоє).
	var others: Array = []
	for o in sellers:
		if o != sd and o.get("house") == house and o.has("route"):
			others.append(o)
	if others.size() != 1:
		return
	var mr: Dictionary = others[0]["route"]
	if mr.has("bed_lat") and r.has("bed_lat"):
		var lat: Vector3 = r["bed_lat"]
		mr["bed_root"] = (mr["bed_root"] as Vector3) - lat * 0.22
		r["bed_root"] = (r["bed_root"] as Vector3) + lat * 0.22


func _resident(id: String, house: Node3D, h: float, side: float, chair: int, lines: Array, voice: String, off: float) -> Dictionary:
	## Мешканець задньої вулиці з власною моделлю: хата, ліжко, місце біля хвіртки, рухи.
	var r := _home_route(null, house, h, side, chair)
	if r.is_empty():
		return {}
	var start: Vector3 = r["start"]
	var fr: Vector3 = r["front"]
	var sd := _add_folk(id, root, start, 0.0, h, String(lines[0]), false)
	if sd.is_empty():
		return {}
	_share_bed(sd, house, r)
	var hn: Node3D = sd["node"]
	var yaw0 := atan2(fr.x, fr.z) + (0.4 if side > 0.0 else -0.4)
	hn.position = start
	hn.rotation.y = yaw0
	sd["lines"] = lines
	sd["voice"] = voice
	sd["route"] = r
	sd["house"] = house
	sd["stall_p"] = start
	sd["yaw0"] = yaw0
	sd["st"] = ""
	sd["off"] = off
	var ap: AnimationPlayer = sd["ap"]
	sd["walk"] = Models.find_anim(ap, ["walking", "walk"])
	sd["run"] = Models.find_anim(ap, ["running", "run"])
	sd["sit_anim"] = Models.find_anim(ap, ["stand_to_sit"])
	sd["stand_anim"] = Models.find_anim(ap, ["sit_to_stand"])
	if ap:
		Models.set_loop(ap, [sd["walk"], sd["run"]])
		if String(sd["sit_anim"]) != "":
			ap.get_animation(sd["sit_anim"]).loop_mode = Animation.LOOP_NONE
	return sd


func _seat_next() -> int:
	var n := 0
	for o in sellers:
		if o.has("seat"):
			n += 1
	return n % CHURCH_SEATS.size()


func _make_wives() -> void:
	var hs: Node = root.get_node_or_null("bz_houses")
	if hs == null:
		return
	var k := 0
	for w in WIVES:
		var house := hs.get_node_or_null(String(w["hut"])) as Node3D
		if house == null or not Models.exists(String(w["id"])):
			continue
		var sd := _resident(String(w["id"]), house, float(w["h"]), float(w["side"]), 2, w["lines"], String(w["voice"]), 0.9 + k * 0.1)
		if sd.is_empty():
			continue
		sd["name"] = String(w["name"])
		sd["vl"] = true
		sd["wife"] = true
		sd["chat_lines"] = WIFE_CHAT
		sd["buy_hi"] = "Добрий день! Що сьогодні свіженького?"
		sd["buy_bye"] = "Дякую! Гарної торгівлі!"
		sd["church"] = true                          # у неділю — на службу
		sd["seat"] = _seat_next()
		k += 1


func _wife_pick(s: Dictionary, mates: Array) -> void:
	## Господиня здебільшого вдома: у хаті, у дворі; часом — на базар, до церкви, у медпункт чи до сусідки.
	var r := randf()
	if r < 0.32:
		_lesya_do(s, "hut")
	elif r < 0.52:
		_lesya_do(s, "yard")
	elif r < 0.62:
		_lesya_do(s, "street")
	elif r < 0.76:
		_lesya_do(s, "market")
	elif r < 0.85:
		_lesya_do(s, "church")
	elif r < 0.93 and _wife_med(s):
		pass
	elif not mates.is_empty():
		_vl_visit(s, mates[randi() % mates.size()])
	else:
		_lesya_do(s, "hut")


var _med_tried := false
var _med_box := AABB()


func _med_point(from: Vector3) -> Vector3:
	## Де стати біля медпункту (у системі root): з боку села, за 1.5 м від стін. Немає медпункту — INF.
	if not _med_tried:
		_med_tried = true
		var n: Node = null
		for pat in ["*едпункт*", "*medpunkt*", "*Medpunkt*", "*clinic*"]:
			n = get_tree().root.find_child(pat, true, false)
			if n != null:
				break
		if n is Node3D:
			var box := AABB((n as Node3D).global_position, Vector3.ZERO)
			for c in (n as Node3D).find_children("*", "MeshInstance3D", true, false):
				var mi := c as MeshInstance3D
				var a := mi.get_aabb()
				for i in 8:
					box = box.expand(mi.global_transform * a.get_endpoint(i))
			_med_box = box
	if not _med_box.has_volume() and _med_box.position == Vector3.ZERO:
		return Vector3.INF
	var c := root.to_local(_med_box.get_center())
	c.y = 0.0
	var d := from - c
	d.y = 0.0
	if d.length() < 0.1:
		return Vector3.INF
	var half := maxf(_med_box.size.x, _med_box.size.z) * 0.5
	return c + d.normalized() * (half + 1.5)


func _wife_med(s: Dictionary) -> bool:
	var st0: Vector3 = s["stall_p"]
	var t := _med_point(st0)
	if t == Vector3.INF:
		return false
	s["partner"] = null
	_vl_go(s, [st0, t], "med")
	return true


func _away_arrive(s: Dictionary) -> void:
	## Дійшов(ла): медпункт, ставок або місце гри.
	var g := String(s["goal"])
	s["pos"] = (s["node"] as Node3D).global_position
	_play(s, String(s.get("idle", "")), 0.3)
	match g:
		"med":
			s["st"] = "med"
			s["aw_t"] = randf_range(20.0, 40.0)
			_vl_say(s, String(MED_LINES[randi() % MED_LINES.size()]))
		"lake":
			s["st"] = "lake"
			s["aw_t"] = float(s.get("lake_t", randf_range(25.0, 45.0)))
			(s["node"] as Node3D).rotation.y = PI                   # лицем до води (на захід)
			_vl_say(s, String(KID_LAKE[randi() % KID_LAKE.size()]))
		"play":
			s["st"] = "pwait"
			s["aw_t"] = 30.0


func _away_tick(s: Dictionary, delta: float, work: bool) -> void:
	s["aw_t"] = float(s.get("aw_t", 0.0)) - delta
	var st := String(s["st"])
	if st == "pwait":
		var b = s.get("mate")
		if b != null and String((b as Dictionary).get("st", "")) in ["pwait", "play"]:
			_kid_play_start(s, b)
			return
	elif st == "play":
		var hn: Node3D = s["node"]
		var r := 2.0
		s["pang"] = float(s["pang"]) + KID_RUN * 0.8 / r * delta
		var a: float = s["pang"]
		var c: Vector3 = s["pc"]
		hn.position = c + Vector3(cos(a), 0, sin(a)) * r
		hn.rotation.y = atan2(-sin(a), cos(a))              # біжить по колу (дотична)
		s["pos"] = hn.global_position
		s["chat_t"] = float(s.get("chat_t", 2.0)) - delta
		if float(s["chat_t"]) <= 0.0:
			s["chat_t"] = randf_range(4.0, 8.0)
			_vl_say(s, String(KID_PLAY[randi() % KID_PLAY.size()]))
	elif st == "lake" and float(s["aw_t"]) > 5.0:
		s["chat_t"] = float(s.get("chat_t", 6.0)) - delta
		if float(s["chat_t"]) <= 0.0:
			s["chat_t"] = randf_range(7.0, 12.0)
			_vl_say(s, String(KID_LAKE[randi() % KID_LAKE.size()]))
	if float(s["aw_t"]) <= 0.0 or not work:
		s["mate"] = null
		if st == "lake":
			s["lake_y"] = true
		_vl_back(s)


# ------------------------------------------------------------------ матушка: удень у церкві поруч із батюшкою, увечері — додому
const MAT_ID := "matushka"
const MAT_HUT := "Хата_04"
const MAT_H := 1.64
const MAT_LINES := ["Мир тобі, Ніко! Я матушка Ольга, батюшки Павла дружина.", "Помолися — і на серці легше стане.",
	"Свічечку постав, дитино, за рідних.", "Ми з батюшкою щодня тут, у храмі."]


func _make_matushka() -> void:
	var hs: Node = root.get_node_or_null("bz_houses")
	var house := (hs.get_node_or_null(MAT_HUT) as Node3D) if hs else null
	if house == null or not Models.exists(MAT_ID):
		return
	var sd := _resident(MAT_ID, house, MAT_H, 1.6, 2, MAT_LINES, "vl_matushka", 0.15)
	if sd.is_empty():
		return
	sd["name"] = "Матушка Ольга"
	sd["mat_pending"] = true
	_matushka_route(sd)


func _matushka_route(s: Dictionary) -> void:
	## Удень її місце — у церкві праворуч від батюшки; дорога: хата → вулиця → прохід між ларьками → церква.
	var g := _church_geo()
	if g.is_empty():
		return
	var misc: Node = root.get_node_or_null("bz_misc")
	var ch: Node3D = (misc.get_node_or_null("Церква") as Node3D) if misc else null
	if ch == null:
		return
	s.erase("mat_pending")
	var f := func(x: float, z: float) -> Vector3: return _rl(ch, Vector3(x, CHURCH_FLOOR, z))
	var spot: Vector3 = f.call(1.0, -0.05)
	var dir: Vector3 = f.call(0.0, 1.0) - f.call(0.0, 0.0)
	var R: Dictionary = s["route"]
	var hut: Array = R["pts"]
	var st0: Vector3 = hut[0]
	var pts: Array = [spot, f.call(0.0, 0.9), g["inside"], g["door_at"], g["door_out"], g["ramp"], g["gate_in"], g["gate_at"], g["gate_out"],
		Vector3(VL_GAP_X, 0, VL_AISLE_Z), Vector3(VL_GAP_X, 0, st0.z)]
	pts.append_array(hut)
	R["pts"] = pts
	s["stall_p"] = spot
	s["yaw0"] = atan2(dir.x, dir.z)                       # лицем до людей, як і батюшка
	if String(s.get("st", "")) == "stall":
		_at_stall(s)


# ------------------------------------------------------------------ Костик: онук баби Параски — бігає селом, грається з Андрійком, бігає до ставка
const KOSTYK_ID := "kostyk"
const KOSTYK_HUT := "Хата_05"
const KOSTYK_H := 1.3
const KOSTYK_LINES := ["Привіт! Я Костик, бабусі Параски онук!", "Ми з Андрійком наввипередки бігаємо!", "А я до ставка бігав — там жаби квакають!"]
const KOSTYK_TALK := [
	["Привіт, Костику! Що робиш?", "Бігаю! А потім з Андрійком до ставка підемо."],
	["А де твоя бабуся?", "Баба Параска вдома, пиріжки пече. Або на базар пішла."],
	["Що є біля ставка?", "Жаби, рибки й гуси! Тільки бабуся каже далеко не заходити."],
	["З ким ти дружиш?", "З Андрійком! Він швидкий, але я швидший… інколи."],
]
const KOSTYK_CHAT := ["Наввипередки!", "А в ставку риба плюснула!", "Бабусю, я скоро!", "Андрійку, біжи сюди!"]
const KID_LAKE := ["Ух, яка вода!", "Дивись, риба плюснула!", "Жабка! Он, на березі!", "Кидаймо камінці!", "Холоднюща вода!"]
const KID_PLAY := ["Не впіймаєш!", "Я швидший!", "Ану, доганяй!", "Ха-ха, ледь не впіймав!", "Стій, моя черга!"]
const PLAY_C := Vector3(27.0, 0, 3.16)                    # де хлопці ганяються колом: на дорозі за останнім ларьком
const LAKE_WAY := [Vector3(100.0, 0, 3.06), Vector3(110.0, 0, 3.06)]     # головною дорогою на південь, через міст
const LAKE_SHORE := Vector3(164.0, 0, -42.9)              # східний берег ставка (світ: x ≈ -46, z ≈ 33)


func _make_kostyk() -> void:
	var hs: Node = root.get_node_or_null("bz_houses")
	var house := (hs.get_node_or_null(KOSTYK_HUT) as Node3D) if hs else null
	if house == null or not Models.exists(KOSTYK_ID):
		return
	var sd := _resident(KOSTYK_ID, house, KOSTYK_H, -1.8, 1, KOSTYK_LINES, "vl_kostyk", 0.35)
	if sd.is_empty():
		return
	(sd["route"] as Dictionary).erase("sit_at")            # за столом не сидить — після гулянь одразу в ліжко
	sd["name"] = "Костик"
	sd["voc"] = "Костику"
	sd["talk_pairs"] = KOSTYK_TALK
	sd["vl"] = true
	sd["kid"] = true
	sd["chat_lines"] = KOSTYK_CHAT
	sd["buy_hi"] = "Добрий день! А можна подивитись?"
	sd["buy_bye"] = "Дякую! Побіг я далі!"
	sd["church"] = true
	sd["seat"] = _seat_next()


func _kid_buddy(s: Dictionary) -> Dictionary:
	## Другий хлопець, якщо він зараз вільний (стоїть біля своєї хвіртки).
	for o in sellers:
		if o != s and o.get("kid", false) and String(o.get("st", "")) == "stall" and o.get("guest") == null \
				and float(o.get("talk_t", 0.0)) <= 0.0:
			return o
	return {}


func _kid_village_run(s: Dictionary) -> void:
	## Біжить своєю вулицею далеко в один бік і назад.
	var R: Dictionary = s["route"]
	var fr: Vector3 = R["front"]
	var st0: Vector3 = s["stall_p"]
	var along := Vector3(-fr.z, 0, fr.x) * (1.0 if randf() < 0.5 else -1.0)
	var dist := randf_range(14.0, 30.0)
	var out: Array = [st0]
	var n := maxi(2, int(dist / 4.0))
	for i in range(1, n + 1):
		out.append(st0 + along * (dist * float(i) / float(n)))
	var back: Array = out.duplicate()
	back.pop_back()
	back.reverse()
	s["partner"] = null
	_vl_go(s, out + back, "retstreet")


func _kid_trip_to(s: Dictionary, last: Array, goal: String) -> void:
	var st0: Vector3 = s["stall_p"]
	var trip: Array = [st0, Vector3(VL_GAP_X, 0, st0.z), Vector3(VL_GAP_X, 0, VL_AISLE_Z)]
	trip.append_array(last)
	s["partner"] = null
	_vl_go(s, trip, goal)


func _kid_play(s: Dictionary, b: Dictionary) -> void:
	## Біжать обидва на дорогу за ларьками й ганяються колом.
	_vl_say(s, "%s, побігли гратися!" % String(b.get("voc", b.get("name", "Друже"))))
	s["mate"] = b
	b["mate"] = s
	s["pang"] = 0.0
	b["pang"] = PI
	_kid_trip_to(s, [PLAY_C + Vector3(2.0, 0, 0)], "play")
	_kid_trip_to(b, [PLAY_C - Vector3(2.0, 0, 0)], "play")
	b["act_t"] = randf_range(10.0, 20.0)


func _kid_play_start(s: Dictionary, b: Dictionary) -> void:
	var t := randf_range(20.0, 35.0)
	for k in [s, b]:
		var d: Dictionary = k
		if String(d["st"]) != "play":
			d["st"] = "play"
			d["pc"] = PLAY_C
			d["aw_t"] = t
			d["chat_t"] = randf_range(0.5, 3.0)
			_play(d, String(d.get("run", d.get("walk", ""))), 0.2)


func _kid_lake(s: Dictionary, b: Dictionary) -> void:
	## До ставка: головною дорогою, через міст і полем до берега; постоять, подивляться на воду — і назад.
	var t := randf_range(25.0, 45.0)
	var kids: Array = [s] if b.is_empty() else [s, b]
	var i := 0
	for k in kids:
		var d: Dictionary = k
		d["lake_y"] = true
		d["lake_t"] = t
		var way: Array = LAKE_WAY.duplicate()
		way.append(LAKE_SHORE + Vector3(0, 0, 1.2 * (float(i) - 0.5 * float(kids.size() - 1))))
		_kid_trip_to(d, way, "lake")
		d["act_t"] = randf_range(10.0, 20.0)
		i += 1
	if not b.is_empty():
		_vl_say(s, "%s, біжімо до ставка!" % String(b.get("voc", b.get("name", "Друже"))))
	else:
		_vl_say(s, "Побіг я до ставка!")
