extends SceneTree
## Прогін сюжету без гравця: godot --headless --path . -s tools/story_test.gd -- --shot=/tmp/x.png
## Ніку переносить до кожної цілі, діалоги закриває, головоломки «розв'язує». Друкує, які місії зроблено.

var main
var story


func _initialize() -> void:
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(30)
	main = current_scene
	for i in 3000:
		if main and main.hud and main.girl:
			break
		await process_frame
		main = current_scene
	story = root.get_node("/root/Story")
	var game = root.get_node("/root/Game")
	game.state["story"] = {}
	await _wait(10)
	main.start_girl_control(true)
	await _wait(20)
	print("TEST girl ", main._ctl_girl, " pos ", main._player_pos())
	story.debug_ignore_need = true
	story.begin()
	var last := ""
	var stuck := 0
	for step in 4000:
		await _wait(3)
		if main.hud.dialog.visible:
			main.hud._close_dialog()
			continue
		if story.ui and story.ui.puzzle_open():
			var cm: Dictionary = story.main_mission()
			if not cm.is_empty() and cm["kind"] == "choice":
				story.ui._puzzle.visible = false
				story.complete(cm)
			else:
				story.ui._finish(true)
			continue
		if story.chapter_done():
			print("TEST CHAPTER DONE coins=", game.state["coins"], " stars=", story.st().get("stars"))
			break
		var m: Dictionary = story.main_mission()
		if m.is_empty():
			continue
		if m["id"] != last:
			print("TEST mission ", m["id"], " -> ", story.mission_point(m))
			last = m["id"]
			stuck = 0
		stuck += 1
		if stuck > 900:
			print("TEST STUCK on ", m["id"], " point ", story.mission_point(m), " me ", main._player_pos())
			break
		if m["kind"] == "event":
			game.emit_event(m["ev"])
			continue
		if m["kind"] == "ride" and story._rides.has(m["id"]):
			continue
		if m["kind"] == "crane" and story._cranes.has(m["id"]):
			await _crane(m)
			continue
		var p: Vector3 = story.mission_point(m)
		if p == Vector3.INF:
			continue
		main.girl.global_position = Vector3(p.x, p.y, p.z)
		main._girl_goal = Vector3.INF
	# побічні місії: де лежать предмети
	for lv in story.Data.LEVELS:
		for m in lv["missions"]:
			if m["kind"] == "collect" and not m.get("main", false):
				print("TEST side ", m["id"], " target ", story.target(m["target"]))
	print("TEST end")
	quit()


func _reach(cr: Dictionary, goal: Vector3, h: float) -> float:
	## Підбирає поворот, кут стріли й висув так, щоб гак опинився над goal; трос — щоб гак був на висоті h.
	var best := INF
	var bp := [0.0, 0.0, 0.0]
	for t in 64:
		for a in 12:
			for e in 4:
				cr["a_turn"] = TAU * t / 64.0
				cr["a_boom"] = 1.3 * a / 11.0
				cr["ext"] = story.CRANE_SLIDE * e / 3.0
				story._crane_pose(cr)
				var tip: Vector3 = cr["tip"].global_position
				var d := Vector2(tip.x - goal.x, tip.z - goal.z).length()
				if d < best:
					best = d
					bp = [cr["a_turn"], cr["a_boom"], cr["ext"]]
	cr["a_turn"] = bp[0]
	cr["a_boom"] = bp[1]
	cr["ext"] = bp[2]
	story._crane_pose(cr)
	cr["len"] = cr["tip"].global_position.y - goal.y - h
	story._crane_pose(cr)
	return best


func _crane(m: Dictionary) -> void:
	var cr: Dictionary = story._cranes[m["id"]]
	story.crane_enter(m["id"])
	for c in cr["cargo"]:
		var d1 := _reach(cr, c.global_position, 1.0)
		story.crane_grab()
		var d2 := _reach(cr, cr["drop"] + Vector3(0, float(m.get("drop_h", 0.0)), 0), 1.0)
		print("TEST crane ", m["id"], " to cargo ", snappedf(d1, 0.1), " m, to ring ", snappedf(d2, 0.1), " m, held ", cr["held"] != null)
		story.crane_grab()
		await process_frame
