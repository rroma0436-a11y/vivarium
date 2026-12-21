extends Control
## Інтерфейс сюжету: підказка зверху ліворуч (поточна ★ місія й відстань), журнал рівнів і місій,
## банер рівня та головоломки (записка, дзвоники, шестерні, кування).

const Data := preload("res://scripts/story_data.gd")

var story                                # Story (автозавантаження)
var hud                                  # hud.gd
var _hint: Button
var _journal: Control
var _jbox: VBoxContainer
var _puzzle: Control
var _pbox: VBoxContainer
var _ptitle: Label
var _pdone: Callable
var _banner: PanelContainer
var _btitle: Label
var _bsub: Label
var _acc := 0.0


func _ready() -> void:
	hud = get_parent()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hint()
	_build_journal()
	_build_puzzle()
	_build_banner()
	_build_crane()
	story.changed.connect(_refresh)
	_refresh()


func blocking() -> bool:
	return _journal.visible or _puzzle.visible or (_crane_pad != null and _crane_pad.visible)


func puzzle_open() -> bool:
	return _puzzle.visible


func toast(t: String, secs := 2.5) -> void:
	hud.toast(t, secs)


func _font(b := true) -> Font:
	return hud.bold if b else hud.title_font


func _panel(col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	sb.shadow_size = 6
	sb.shadow_color = Color(0, 0, 0, 0.25)
	return sb


func _label(t: String, size := 22, col := Color(0.2, 0.12, 0.3), bold := true) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if bold and hud.bold:
		l.add_theme_font_override("font", hud.bold)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _button(t: String, col: Color, size := 22) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	if hud.bold:
		b.add_theme_font_override("font", hud.bold)
	var sb := _panel(col)
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	var sp := sb.duplicate()
	sp.bg_color = col.darkened(0.15)
	b.add_theme_stylebox_override("pressed", sp)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	return b


func _click() -> void:
	story._audio("click", -6.0)


# ------------------------------------------------------------------ підказка зверху
func _build_hint() -> void:
	_hint = Button.new()
	_hint.focus_mode = Control.FOCUS_NONE
	_hint.position = Vector2(16, 92)
	_hint.add_theme_font_size_override("font_size", 19)
	if hud.bold:
		_hint.add_theme_font_override("font", hud.bold)
	var sb := _panel(Color(0.3, 0.2, 0.45, 0.88))
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	for s in ["normal", "hover", "pressed"]:
		_hint.add_theme_stylebox_override(s, sb)
	_hint.add_theme_color_override("font_color", Color(1, 0.93, 0.7))
	_hint.add_theme_color_override("font_hover_color", Color(1, 0.93, 0.7))
	_hint.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	_hint.pressed.connect(func():
		_click()
		toggle_journal())
	add_child(_hint)


func _process(delta: float) -> void:
	if _crane_pad and _crane_pad.visible:
		story.crane_tick(_crane_in, delta)
		_crane_info.text = story.crane_hook_info()
	_acc += delta
	if _acc < 0.5:
		return
	_acc = 0.0
	_update_hint()


func _update_hint() -> void:
	var on_map: bool = hud.big_map_open() if hud.has_method("big_map_open") else false
	_hint.visible = not on_map and not _puzzle.visible and Game.state.get("location", "yard") == "yard"
	if not story.started():
		_hint.text = "★ Сюжет: почати пригоду"
		return
	if story.chapter_done():
		_hint.text = "★ Диво-Світ урятовано!"
		return
	var m: Dictionary = story.main_mission()
	if m.is_empty():
		_hint.text = "★ Сюжет"
		return
	var t := "★ %s" % m["short"]
	var c: int = story.count_of(m)
	if c > 1:
		t += "  %d/%d" % [story.prog(m["id"]), c]
	var d: float = story.distance_to(m)
	if d > 6.0:
		t += "  · %d м" % int(d)
	_hint.text = t
	_hint.reset_size()


# ------------------------------------------------------------------ журнал
func _build_journal() -> void:
	_journal = Control.new()
	_journal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_journal.visible = false
	add_child(_journal)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			_journal.visible = false)
	_journal.add_child(dim)
	var p := PanelContainer.new()
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.08
	p.anchor_bottom = 0.92
	p.offset_left = -400
	p.offset_right = 400
	p.add_theme_stylebox_override("panel", _panel(Color(1.0, 0.97, 0.9, 0.98)))
	_journal.add_child(p)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	_jbox = VBoxContainer.new()
	_jbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_jbox.add_theme_constant_override("separation", 10)
	sc.add_child(_jbox)


func toggle_journal() -> void:
	if not story.started():
		story.begin()
		return
	_journal.visible = not _journal.visible
	if _journal.visible:
		_fill_journal()
		move_to_front()


func _refresh() -> void:
	_update_hint()
	if _journal.visible:
		_fill_journal()


func _fill_journal() -> void:
	for c in _jbox.get_children():
		c.queue_free()
	_jbox.add_child(_label(Data.TITLE, 32, Color(0.45, 0.25, 0.6)))
	var s: Dictionary = story.st()
	var cur: int = int(s["level"])
	var stars: Dictionary = s.get("stars", {})
	var ci: int = story.chapter_index(mini(cur, Data.LEVELS.size() - 1))
	if story.chapter_done():
		ci = Data.CHAPTERS.size() - 1
	_jbox.add_child(_label(Data.CHAPTERS[ci]["title"], 22, Color(0.5, 0.4, 0.55)))
	var done_ch := ""
	for k in ci:
		done_ch += "✓ " + String(Data.CHAPTERS[k]["title"]) + "\n"
	if done_ch != "":
		_jbox.add_child(_label(done_ch.strip_edges(), 18, Color(0.3, 0.55, 0.3), false))
	var nxt := Data.CHAPTERS.size()
	for k in Data.CHAPTERS.size():
		if k > ci:
			nxt = k
			break
	var lv_to: int = Data.LEVELS.size() if nxt >= Data.CHAPTERS.size() else int(Data.CHAPTERS[nxt]["from"])
	for i in range(int(Data.CHAPTERS[ci]["from"]), lv_to):
		var lv: Dictionary = Data.LEVELS[i]
		var head := "Рівень %d. %s" % [int(lv["n"]), lv["title"]]
		if i < cur:
			var k: int = int(stars.get(lv["id"], 1))
			_jbox.add_child(_label("✓ " + head + "   " + "★".repeat(k) + "☆".repeat(3 - k), 21, Color(0.3, 0.55, 0.3)))
			continue
		if i > cur:
			_jbox.add_child(_label("· " + head + "   (ще закрито)", 20, Color(0.55, 0.55, 0.55), false))
			continue
		_jbox.add_child(HSeparator.new())
		_jbox.add_child(_label("▶ " + head, 26, Color(0.75, 0.4, 0.1)))
		var active: Array = story.active_missions()
		for m in lv["missions"]:
			var done: bool = story.is_done(m["id"])
			var is_main: bool = m.get("main", false)
			var open := active.has(m)
			if is_main and not done and not open:
				_jbox.add_child(_label("    ★ ???", 20, Color(0.6, 0.6, 0.6), false))
				continue
			var t: String = ("✓ " if done else ("★ " if is_main else "○ ")) + String(m["short"])
			var c: int = story.count_of(m)
			if not done and c > 1:
				t += "  %d/%d" % [story.prog(m["id"]), c]
			if not done:
				var d: float = story.distance_to(m)
				if d > 6.0:
					t += "  · %d м" % int(d)
			if not is_main:
				t += "   (побічна)"
			var row := HBoxContainer.new()
			var l := _label("    " + t, 20, Color(0.35, 0.6, 0.35) if done else (Color(0.2, 0.12, 0.3) if is_main else Color(0.4, 0.35, 0.6)), is_main)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			if open and m["kind"] in ["puzzle", "choice"] and String(m.get("target", "")) == "":
				var pb := _button("Грати", Color(0.85, 0.5, 0.2), 20)
				var mid: String = m["id"]
				pb.pressed.connect(func():
					_click()
					_journal.visible = false
					story.retry_puzzle(mid))
				row.add_child(pb)
			_jbox.add_child(row)
		_jbox.add_child(HSeparator.new())
	if story.chapter_done():
		_jbox.add_child(_label("Усю пригоду пройдено! Диво-Світ урятовано. Можна гуляти, збирати колекції й допомагати жителям.", 22, Color(0.45, 0.25, 0.6)))
	_jbox.add_child(_label("★ — основні місії (по черзі), ○ — побічні (зірочки за рівень). Золотий стовп світла й Дзвіночок показують дорогу.", 17, Color(0.45, 0.4, 0.5), false))
	var close := _button("Закрити", Color(0.55, 0.45, 0.85))
	close.pressed.connect(func():
		_click()
		_journal.visible = false)
	_jbox.add_child(close)


# ------------------------------------------------------------------ банер рівня
func _build_banner() -> void:
	_banner = PanelContainer.new()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)     # рядком угорі екрана, на всю ширину
	_banner.offset_top = 150
	_banner.offset_left = 210
	_banner.offset_right = -210
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_stylebox_override("panel", _panel(Color(0.3, 0.18, 0.45, 0.92)))
	var v := VBoxContainer.new()
	_btitle = _label("", 40, Color(1, 0.85, 0.35))
	_btitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bsub = _label("", 26, Color(1, 1, 1))
	_bsub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_btitle)
	v.add_child(_bsub)
	_banner.add_child(v)
	_banner.visible = false
	add_child(_banner)


var _btw: Tween


func banner(title: String, sub: String) -> void:
	_btitle.text = title
	_bsub.text = sub
	_banner.visible = true
	_banner.modulate.a = 0.0
	if _btw and _btw.is_valid():
		_btw.kill()
	var tw := create_tween()
	_btw = tw
	tw.tween_property(_banner, "modulate:a", 1.0, 0.4)
	tw.tween_interval(2.6)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func(): _banner.visible = false)


# ------------------------------------------------------------------ головоломки
func _build_puzzle() -> void:
	_puzzle = Control.new()
	_puzzle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_puzzle.visible = false
	add_child(_puzzle)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.1, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_puzzle.add_child(dim)
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(760, 0)
	p.add_theme_stylebox_override("panel", _panel(Color(1.0, 0.96, 0.88, 0.99)))
	_puzzle.add_child(p)
	_pbox = VBoxContainer.new()
	_pbox.add_theme_constant_override("separation", 14)
	p.add_child(_pbox)


func open_puzzle(kind: String, done: Callable) -> void:
	_pdone = done
	_pdone_lock = false
	_rh_bar = null
	_tug_bar = null
	_bal_bar = null
	for c in _pbox.get_children():
		c.queue_free()
	_ptitle = _label("", 28, Color(0.45, 0.25, 0.6))
	_ptitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pbox.add_child(_ptitle)
	match kind:
		"note":
			_puzzle_rotate(NOTE, "Поверни клаптики, щоб прочитати записку", "«Дзвін — у майстерню. Опівночі. Г.»", 34)
		"pipes":
			_puzzle_rotate(["╔", "═", "╗", "║", "╚", "╝"], "Поверни жолоби, щоб вода пішла на колесо (усі — рівно)", "Вода пішла! Колесо крутиться!", 80)
		"mirrors":
			_puzzle_rotate(["◢", "▶", "◣", "▲", "◥", "▼"], "Поверни дзеркала, щоб промінь світла пройшов (усі — рівно)", "Промінь дійшов! Двері відчиняються!", 80)
		"simon":
			_sim_rounds = 3
			_puzzle_simon()
		"melody":
			_sim_rounds = 4
			_puzzle_simon()
		"gears":
			_puzzle_gears()
		"rhythm":
			_puzzle_rhythm("Бий молотом, коли стрілка в зеленому!", "Ключ-ліхтар викуваний!", 5, "Удар!")
		"bellows":
			_puzzle_rhythm("Роздувай міхи, коли стрілка в зеленому — жар має бути рівний!", "Метал розплавився — дзвін відлито!", 6, "Дмух!")
		"jump":
			_puzzle_rhythm("Стрибай через вогнище, коли полум'я в зеленому!", "Гоп! Перестрибну[ла|в]!", 3, "Стриб!")
		"tug":
			_puzzle_tug()
		"balance":
			_puzzle_balance()
		"order":
			_puzzle_order()
		"pairs":
			_puzzle_pairs()
	var close := _button("Пізніше", Color(0.6, 0.55, 0.65), 20)
	close.pressed.connect(func():
		_click()
		_finish(false))
	_pbox.add_child(close)
	_puzzle.visible = true
	_journal.visible = false
	move_to_front()


func _finish(ok: bool) -> void:
	_puzzle.visible = false
	set_process_input(false)
	var cb := _pdone
	_pdone = Callable()
	if cb.is_valid():
		cb.call(ok)


func _solved(text: String) -> void:
	_ptitle.text = story.fx(text)
	story._audio("magic_bells", -4.0)
	get_tree().create_timer(1.2).timeout.connect(func():
		if _puzzle.visible:
			_finish(true))


# --- записка: 6 клаптиків — торкнись, щоб повернути, доки всі не стануть рівно
const NOTE := ["Дзвін —", "у майстерню.", "Опівночі. Г."]
const TILE := 150.0


func _puzzle_rotate(parts: Array, title: String, ok_text: String, fsize: int) -> void:
	## Квадратні плитки 3×2. Записка (parts = рядки) — один аркуш, розрізаний на 6 шматків; інакше — значок на кожній плитці.
	## Кожен шматок обертається лише в межах своєї плитки; коли всі стоять рівно — задачу розв'язано.
	var note := parts == NOTE
	_ptitle.text = title
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 4 if note else 12)
	g.add_theme_constant_override("v_separation", 4 if note else 12)
	var cc := CenterContainer.new()
	cc.add_child(g)
	_pbox.add_child(cc)
	var rots := [1, 2, 3, 1, 3, 2]
	rots.shuffle()
	var pieces: Array = []
	for i in 6:
		var b := Button.new()
		b.custom_minimum_size = Vector2(TILE, TILE)
		b.focus_mode = Control.FOCUS_NONE
		b.clip_contents = true
		var sb := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		var piece := Control.new()                     # шматок, що обертається навколо центру плитки
		piece.size = Vector2(TILE, TILE)
		piece.pivot_offset = Vector2(TILE, TILE) / 2.0
		piece.clip_contents = true
		piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(piece)
		if note:
			piece.add_child(_note_sheet(Vector2(-(i % 3) * TILE, -(i / 3) * TILE)))
		else:
			var bg := Panel.new()
			var ps := StyleBoxFlat.new()
			ps.bg_color = Color(0.95, 0.92, 0.8)
			ps.border_color = Color(0.6, 0.5, 0.35)
			ps.set_border_width_all(2)
			ps.set_corner_radius_all(6)
			bg.add_theme_stylebox_override("panel", ps)
			bg.size = Vector2(TILE, TILE)
			bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			piece.add_child(bg)
			var l := _label(parts[i], fsize, Color(0.25, 0.15, 0.1))
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.size = Vector2(TILE, TILE)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			piece.add_child(l)
		var r: int = rots[i]
		piece.rotation = r * PI / 2.0
		pieces.append([piece, r])
		g.add_child(b)
		b.pressed.connect(func():
			var e: Array = pieces[i]
			if _pdone_lock:
				return
			e[1] = (int(e[1]) + 1) % 4
			story._audio("page", -10.0, 1.0 + randf() * 0.2)
			var pc: Control = e[0]
			create_tween().tween_property(pc, "rotation", pc.rotation + PI / 2.0, 0.15)
			var all_ok := true
			for q in pieces:
				if int(q[1]) != 0:
					all_ok = false
			if all_ok:
				_pdone_lock = true
				g.add_theme_constant_override("h_separation", 0)
				g.add_theme_constant_override("v_separation", 0)
				get_tree().create_timer(0.9).timeout.connect(func():
					_pdone_lock = false
					_solved(ok_text)))


var _pdone_lock := false


func _note_sheet(at: Vector2) -> Control:
	## Аркуш записки 3×2 плитки: папір, лінійки й три рядки тексту. at — зсув, щоб у плитці було видно свій шматок.
	var sheet := Control.new()
	sheet.size = Vector2(TILE * 3.0, TILE * 2.0)
	sheet.position = at
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := ColorRect.new()
	paper.color = Color(0.96, 0.91, 0.76)
	paper.size = sheet.size
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(paper)
	for k in 5:
		var ln := ColorRect.new()
		ln.color = Color(0.62, 0.72, 0.85, 0.55)
		ln.position = Vector2(14, 58 + k * 52)
		ln.size = Vector2(sheet.size.x - 28, 2)
		ln.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sheet.add_child(ln)
	for k in NOTE.size():
		var l := _label(NOTE[k], 46, Color(0.22, 0.12, 0.35))
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = Vector2(0, 30 + k * 82)
		l.size = Vector2(sheet.size.x, 70)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sheet.add_child(l)
	var edge := ReferenceRect.new()                    # краєчок клаптика
	edge.border_color = Color(0.55, 0.42, 0.25)
	edge.border_width = 2.0
	edge.editor_only = false
	edge.position = -at
	edge.size = Vector2(TILE, TILE)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(edge)
	return sheet


# --- дзвоники: повтори мелодію (3 раунди: 3, 4, 5 нот)
var _sim_seq: Array = []
var _sim_i := 0
var _sim_round := 0
var _sim_btns: Array = []
var _sim_lock := false
var _sim_rounds := 3
const SIM_COLORS := [Color(0.9, 0.35, 0.35), Color(0.35, 0.6, 0.9), Color(0.95, 0.75, 0.2), Color(0.4, 0.75, 0.4)]
const SIM_PITCH := [0.8, 1.0, 1.2, 1.45]


func _puzzle_simon() -> void:
	_ptitle.text = "Слухай і повторюй мелодію дзвоників"
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	_pbox.add_child(h)
	_sim_btns.clear()
	for i in 4:
		var b := _button("♫", SIM_COLORS[i], 54)
		b.custom_minimum_size = Vector2(140, 140)
		b.pressed.connect(_sim_press.bind(i))
		h.add_child(b)
		_sim_btns.append(b)
	_sim_seq.clear()
	for i in 3 + _sim_rounds:
		_sim_seq.append(randi() % 4)
	_sim_round = 0
	_sim_play.call_deferred()


func _sim_len() -> int:
	return 3 + _sim_round


func _sim_flash(i: int) -> void:
	var b: Button = _sim_btns[i]
	story._audio("magic_bells", -8.0, SIM_PITCH[i])
	var tw := create_tween()
	tw.tween_property(b, "modulate", Color(1.8, 1.8, 1.8), 0.12)
	tw.tween_property(b, "modulate", Color.WHITE, 0.25)


func _sim_play() -> void:
	_sim_lock = true
	_sim_i = 0
	_ptitle.text = "Слухай… (раунд %d з %d)" % [_sim_round + 1, _sim_rounds]
	await get_tree().create_timer(0.8).timeout
	for k in _sim_len():
		if not _puzzle.visible:
			return
		_sim_flash(_sim_seq[k])
		await get_tree().create_timer(0.65).timeout
	_ptitle.text = "Тепер ти! (раунд %d з %d)" % [_sim_round + 1, _sim_rounds]
	_sim_lock = false


func _sim_press(i: int) -> void:
	if _sim_lock:
		return
	_sim_flash(i)
	if i != int(_sim_seq[_sim_i]):
		_ptitle.text = "Ой, не той дзвоник. Ще раз!"
		_sim_lock = true
		get_tree().create_timer(0.9).timeout.connect(_sim_play)
		return
	_sim_i += 1
	if _sim_i >= _sim_len():
		_sim_round += 1
		if _sim_round >= _sim_rounds:
			_sim_lock = true
			_solved("Чудово! Мелодія правильна!")
		else:
			_sim_lock = true
			get_tree().create_timer(0.6).timeout.connect(_sim_play)


# --- шестерні: встав від найбільшої до найменшої
var _gear_next := 0
var _gear_slots: Array = []


func _puzzle_gears() -> void:
	_ptitle.text = "Встав шестерні в годинник: від найбільшої до найменшої"
	var slots := HBoxContainer.new()
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	slots.add_theme_constant_override("separation", 14)
	_pbox.add_child(slots)
	_gear_slots.clear()
	for i in 4:
		var l := _label("○", 54, Color(0.6, 0.55, 0.5))
		l.custom_minimum_size = Vector2(110, 110)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slots.add_child(l)
		_gear_slots.append(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 14)
	_pbox.add_child(h)
	var sizes := [0, 1, 2, 3]                   # 0 — найбільша
	sizes.shuffle()
	_gear_next = 0
	for sz in sizes:
		var b := _button("⚙", Color(0.8, 0.5, 0.25), 74 - sz * 14)
		b.custom_minimum_size = Vector2(120, 120)
		b.pressed.connect(func():
			if not b.visible:
				return
			if sz == _gear_next:
				story._audio("metal_drop", -8.0, 1.0 + sz * 0.15)
				var sl: Label = _gear_slots[_gear_next]
				sl.text = "⚙"
				sl.add_theme_font_size_override("font_size", 74 - sz * 14)
				sl.add_theme_color_override("font_color", Color(0.75, 0.45, 0.2))
				b.visible = false
				_gear_next += 1
				if _gear_next >= 4:
					_solved("Тік-так! Годинник іде!")
			else:
				_ptitle.text = "Ця шестерня не підходить — спершу більша!"
				var tw := create_tween()
				tw.tween_property(b, "position:x", b.position.x + 10, 0.05)
				tw.tween_property(b, "position:x", b.position.x - 10, 0.05)
				tw.tween_property(b, "position:x", b.position.x, 0.05))
		h.add_child(b)


# --- кування: бий, коли стрілка в зеленому (5 влучних ударів)
var _rh_bar: Control
var _rh_t := 0.0
var _rh_hits := 0
var _rh_zone := Vector2(0.4, 0.6)


var _rh_need := 5
var _rh_title := ""
var _rh_ok := ""


func _puzzle_rhythm(title: String, ok_text: String, need: int, btn: String) -> void:
	_rh_need = need
	_rh_title = title
	_rh_ok = ok_text
	_ptitle.text = "%s (0/%d)" % [title, need]
	_rh_hits = 0
	_rh_t = 0.0
	_rh_bar = Control.new()
	_rh_bar.custom_minimum_size = Vector2(640, 70)
	_rh_bar.draw.connect(_rh_draw)
	var cc := CenterContainer.new()
	cc.add_child(_rh_bar)
	_pbox.add_child(cc)
	var b := _button(btn, Color(0.85, 0.35, 0.2), 34)
	b.custom_minimum_size = Vector2(0, 90)
	b.pressed.connect(_rh_hit)
	_pbox.add_child(b)
	_rh_new_zone()


func _rh_new_zone() -> void:
	var w := 0.2 - _rh_hits * 0.02
	var c := randf_range(0.2, 0.8)
	_rh_zone = Vector2(c - w / 2.0, c + w / 2.0)


func _rh_pos() -> float:
	return 0.5 + 0.5 * sin(_rh_t * (2.2 + _rh_hits * 0.25))


func _rh_draw() -> void:
	if _rh_bar == null or not is_instance_valid(_rh_bar):
		return
	var s := _rh_bar.size
	_rh_bar.draw_rect(Rect2(Vector2.ZERO, s), Color(0.35, 0.25, 0.2))
	_rh_bar.draw_rect(Rect2(Vector2(_rh_zone.x * s.x, 0), Vector2((_rh_zone.y - _rh_zone.x) * s.x, s.y)), Color(0.3, 0.8, 0.35))
	var x := _rh_pos() * s.x
	_rh_bar.draw_rect(Rect2(Vector2(x - 5, -8), Vector2(10, s.y + 16)), Color(1, 0.85, 0.2))


func _rh_hit() -> void:
	var p := _rh_pos()
	if p >= _rh_zone.x and p <= _rh_zone.y:
		_rh_hits += 1
		story._audio("metal_drop", -4.0, 1.3)
		_ptitle.text = "Влучно! (%d/%d)" % [_rh_hits, _rh_need]
		if _rh_hits >= _rh_need:
			_solved(_rh_ok)
			return
		_rh_new_zone()
	else:
		story._audio("chop", -8.0, 0.8)
		_ptitle.text = "Мимо! Чекай на зелене. (%d/%d)" % [_rh_hits, _rh_need]


func _physics_process(delta: float) -> void:
	if not _puzzle.visible:
		return
	if _rh_bar and is_instance_valid(_rh_bar):
		_rh_t += delta
		_rh_bar.queue_redraw()
	if _tug_bar and is_instance_valid(_tug_bar):
		_tug_tick(delta)
	if _bal_bar and is_instance_valid(_bal_bar):
		_bal_tick(delta)


# --- перетягування каната: тисни швидко, щоб перетягнути
var _tug_bar: Control
var _tug := 0.5
var _tug_left := 0.0


func _puzzle_tug() -> void:
	_ptitle.text = "Тягни! Тисни швидко-швидко, доки стрічка не перейде на твій бік"
	_tug = 0.5
	_tug_left = 15.0
	_tug_bar = Control.new()
	_tug_bar.custom_minimum_size = Vector2(640, 60)
	_tug_bar.draw.connect(func():
		if _tug_bar == null:
			return
		var sz := _tug_bar.size
		_tug_bar.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.85, 0.75, 0.55))
		_tug_bar.draw_rect(Rect2(Vector2(sz.x * 0.85, 0), Vector2(sz.x * 0.15, sz.y)), Color(0.4, 0.75, 0.4))
		_tug_bar.draw_rect(Rect2(Vector2(sz.x * _tug - 6, -6), Vector2(12, sz.y + 12)), Color(0.85, 0.2, 0.2)))
	var cc := CenterContainer.new()
	cc.add_child(_tug_bar)
	_pbox.add_child(cc)
	var b := _button("Тягни!", Color(0.85, 0.45, 0.2), 34)
	b.custom_minimum_size = Vector2(0, 90)
	b.pressed.connect(func():
		_tug = minf(1.0, _tug + 0.035)
		if _tug >= 0.85:
			_tug_bar = null
			_solved("Перетягну[ла|в]! Колосок твій!"))
	_pbox.add_child(b)


func _tug_tick(delta: float) -> void:
	_tug = maxf(0.0, _tug - delta * 0.09)                  # суперник тягне назад
	_tug_left -= delta
	if _tug_left <= 0.0:
		_tug = 0.5
		_tug_left = 15.0
		_ptitle.text = story.fx("Ох, не встиг[ла|]! Ще раз — тисни швидше!")
	_tug_bar.queue_redraw()


# --- біг з яйцем у ложці: тримай яйце посередині (◀ ▶), 12 секунд
var _bal_bar: Control
var _bal := 0.0
var _bal_v := 0.0
var _bal_left := 0.0


func _puzzle_balance() -> void:
	_ptitle.text = "Біг з яйцем у ложці: не дай яйцю скотитися! (12 с)"
	_bal = 0.0
	_bal_v = 0.0
	_bal_left = 12.0
	_bal_bar = Control.new()
	_bal_bar.custom_minimum_size = Vector2(640, 60)
	_bal_bar.draw.connect(func():
		if _bal_bar == null:
			return
		var sz := _bal_bar.size
		_bal_bar.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.75, 0.7, 0.6))
		_bal_bar.draw_rect(Rect2(Vector2(sz.x * 0.3, 0), Vector2(sz.x * 0.4, sz.y)), Color(0.55, 0.8, 0.5))
		_bal_bar.draw_circle(Vector2(sz.x * (0.5 + _bal * 0.5), sz.y / 2.0), 22.0, Color(0.98, 0.95, 0.88)))
	var cc := CenterContainer.new()
	cc.add_child(_bal_bar)
	_pbox.add_child(cc)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 30)
	var l := _button("◀", Color(0.45, 0.55, 0.85), 40)
	l.custom_minimum_size = Vector2(160, 90)
	l.pressed.connect(func(): _bal_v -= 0.35)
	var r := _button("▶", Color(0.45, 0.55, 0.85), 40)
	r.custom_minimum_size = Vector2(160, 90)
	r.pressed.connect(func(): _bal_v += 0.35)
	h.add_child(l)
	h.add_child(r)
	_pbox.add_child(h)


func _bal_tick(delta: float) -> void:
	_bal_v += randf_range(-1.0, 1.0) * delta * 1.6 + _bal * delta * 1.2      # яйце котиться саме
	_bal_v = clampf(_bal_v, -1.2, 1.2)
	_bal += _bal_v * delta
	_bal_left -= delta
	if absf(_bal) >= 1.0:
		_bal = 0.0
		_bal_v = 0.0
		_bal_left = 12.0
		_ptitle.text = "Ой, яйце впало! Ще раз — тримай його в зеленому."
		story._audio("pop", -4.0, 0.6)
	elif _bal_left <= 0.0:
		_bal_bar = null
		_solved("Добіг[ла|] з цілим яйцем!")
		return
	else:
		_ptitle.text = "Тримай яйце в зеленому! Лишилось %d с" % ceili(_bal_left)
	_bal_bar.queue_redraw()


# --- по порядку: торкайся крижин від 1 до 6
var _ord_next := 1


func _puzzle_order() -> void:
	_ptitle.text = "Торкайся крижин по порядку: від 1 до 6"
	_ord_next = 1
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	var cc := CenterContainer.new()
	cc.add_child(g)
	_pbox.add_child(cc)
	var nums := [1, 2, 3, 4, 5, 6]
	nums.shuffle()
	for k in nums:
		var b := _button(str(k), Color(0.55, 0.75, 0.95), 46)
		b.custom_minimum_size = Vector2(150, 110)
		b.pressed.connect(func():
			if k == _ord_next:
				story._audio("pop", -6.0, 0.8 + k * 0.1)
				b.disabled = true
				b.modulate = Color(1, 1, 1, 0.35)
				_ord_next += 1
				if _ord_next > 6:
					_solved("Крижини стали на місце — шестерня твоя!")
			else:
				_ptitle.text = "Ковзнуло! Шукай число %d" % _ord_next)
		g.add_child(b)


# --- пари: знайди однакові картки
var _pr_open: Array = []
var _pr_left := 0


func _puzzle_pairs() -> void:
	_ptitle.text = "Знайди пари однакових квіток для віночка"
	var sym := ["✿", "❀", "☀", "♥", "★", "❄"]
	var deck: Array = []
	for x in sym:
		deck.append(x)
		deck.append(x)
	deck.shuffle()
	_pr_open.clear()
	_pr_left = sym.size()
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	var cc := CenterContainer.new()
	cc.add_child(g)
	_pbox.add_child(cc)
	for x in deck:
		var b := _button("?", Color(0.6, 0.45, 0.75), 44)
		b.custom_minimum_size = Vector2(120, 100)
		b.set_meta("sym", x)
		b.pressed.connect(func():
			if b.text != "?" or _pr_open.size() >= 2:
				return
			b.text = String(b.get_meta("sym"))
			_pr_open.append(b)
			if _pr_open.size() == 2:
				var a: Button = _pr_open[0]
				var c: Button = _pr_open[1]
				if a.text == c.text:
					story._audio("sparkle", -6.0)
					a.disabled = true
					c.disabled = true
					_pr_open.clear()
					_pr_left -= 1
					if _pr_left <= 0:
						_solved("Віночок сплетено!")
				else:
					get_tree().create_timer(0.7).timeout.connect(func():
						a.text = "?"
						c.text = "?"
						_pr_open.clear()))
		g.add_child(b)


# ------------------------------------------------------------------ вибір відповіді
func open_choice(q: String, options: Array, done: Callable) -> void:
	_pdone = Callable()
	for c in _pbox.get_children():
		c.queue_free()
	_ptitle = _label(story.fx(q), 26, Color(0.45, 0.25, 0.6))
	_ptitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pbox.add_child(_ptitle)
	for i in options.size():
		var b := _button(story.fx(String(options[i])), Color(0.45, 0.55, 0.8), 22)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(func():
			_click()
			_puzzle.visible = false
			done.call(i))
		_pbox.add_child(b)
	var close := _button("Подумаю пізніше", Color(0.6, 0.55, 0.65), 20)
	close.pressed.connect(func():
		_click()
		_puzzle.visible = false)
	_pbox.add_child(close)
	_puzzle.visible = true
	_journal.visible = false
	move_to_front()



# ------------------------------------------------------------------ автокран: кнопка «Сісти» й пульт
var _crane_btn: Button
var _crane_pad: Control
var _crane_info: Label
var _crane_in := {}
var _crane_id := ""
var _crane_drive_g: Control
var _crane_boom_g: Control


func _build_crane() -> void:
	_crane_btn = _button("Сісти в автокран", Color(0.9, 0.6, 0.1), 24)
	_crane_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_crane_btn.offset_top = -190
	_crane_btn.offset_bottom = -120
	_crane_btn.offset_left = -170
	_crane_btn.offset_right = 170
	_crane_btn.visible = false
	_crane_btn.pressed.connect(func():
		_click()
		_crane_btn.visible = false
		story.crane_enter(_crane_id))
	add_child(_crane_btn)
	_crane_pad = PanelContainer.new()
	_crane_pad.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_crane_pad.offset_top = -250
	_crane_pad.offset_left = 20
	_crane_pad.offset_right = -20
	_crane_pad.offset_bottom = -12
	_crane_pad.add_theme_stylebox_override("panel", _panel(Color(0.2, 0.15, 0.1, 0.82)))
	_crane_pad.visible = false
	add_child(_crane_pad)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_crane_pad.add_child(v)
	_crane_info = _label("", 20, Color(1, 0.9, 0.6))
	_crane_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_crane_info)
	_crane_drive_g = _crane_grid(v, 3, [["◀ Кермо", "sl"], ["Вперед ▲", "fwd"], ["Кермо ▶", "sr"],
			["@boom", "Стріла й гак"], ["Назад ▼", "back"], ["@exit", "Вийти з кабіни"]])
	_crane_boom_g = _crane_grid(v, 5, [["⟲ Ліворуч", "left"], ["Стріла ▲", "up"], ["Висунути", "out"], ["Гак ▼", "lower"], ["@grab", "Зачепити / Відпустити"],
			["Праворуч ⟳", "right"], ["Стріла ▼", "down"], ["Засунути", "in"], ["Гак ▲", "raise"], ["@drive", "За кермо"]])


func _crane_grid(v: VBoxContainer, cols: int, items: Array) -> Control:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	var cc := CenterContainer.new()
	cc.add_child(g)
	v.add_child(cc)
	for e in items:
		var key: String = e[1] if not String(e[0]).begins_with("@") else String(e[0]).substr(1)
		if String(e[0]).begins_with("@"):
			var col: Color = {"grab": Color(0.85, 0.35, 0.2), "exit": Color(0.55, 0.5, 0.6)}.get(key, Color(0.9, 0.6, 0.1))
			var ab := _button(e[1], col, 20)
			ab.custom_minimum_size = Vector2(230, 70)
			ab.pressed.connect(_crane_act.bind(key))
			g.add_child(ab)
			continue
		var b := _button(e[0], Color(0.45, 0.55, 0.8), 20)
		b.custom_minimum_size = Vector2(160, 70)
		b.button_down.connect(func(): _crane_in[key] = true)
		b.button_up.connect(func(): _crane_in[key] = false)
		g.add_child(b)
	return cc


func _crane_act(key: String) -> void:
	_click()
	if key == "grab":
		story.crane_grab()
	elif key == "exit":
		story.crane_leave()
	else:
		crane_mode(key)


func crane_mode(mode: String) -> void:
	_crane_in.clear()
	_crane_drive_g.visible = mode == "drive"
	_crane_boom_g.visible = mode == "boom"


func crane_offer(show: bool, id: String) -> void:
	_crane_id = id
	_crane_btn.visible = show and not _puzzle.visible and not _journal.visible


func crane_panel(on: bool) -> void:
	_crane_pad.visible = on
	_crane_in.clear()
	if on:
		_crane_btn.visible = false
		crane_mode("drive")
		move_to_front()
