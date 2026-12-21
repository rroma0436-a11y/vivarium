extends SceneTree
## Знімки сюжету (потрібен екран, напр. xvfb-run):
## godot --path . -s tools/story_shot.gd -- --shot=/tmp/x.png
## /tmp/story_1.png — Ніка біля церкви з Дзвіночком і підказкою; /tmp/story_2.png — журнал; /tmp/story_3.png — записка.

var main
var story


func _initialize() -> void:
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _snap(path: String) -> void:
	await _wait(3)
	var img := root.get_viewport().get_texture().get_image()
	img.resize(img.get_width() / 2, img.get_height() / 2)
	img.save_png(path)
	print("SNAP ", path)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(30)
	main = current_scene
	main._shot = ""                            # не виходити після першого знімка main.gd
	story = root.get_node("/root/Story")
	var game = root.get_node("/root/Game")
	game.state["story"] = {"started": true, "level": 0, "done": {"l1_granny": true, "l1_eggs": true, "l1_eggs_back": true}, "prog": {}, "picked": {}, "shown": {"l1_granny": true, "l1_eggs": true, "l1_eggs_back": true}}
	game.state["time"] = 11.0
	main.start_girl_control(true)
	await _wait(20)
	var p: Vector3 = story.target("church")
	main.girl.global_position = p + Vector3(1.5, 0, 0)
	story._sync_world()
	story.complete(story.main_mission())         # l1_church
	for i in 30:
		await _wait(2)
		if main.hud.dialog.visible:
			main.hud._close_dialog()
	story.complete(story.main_mission())         # l1_gear → Дзвіночок
	for i in 30:
		await _wait(2)
		if main.hud.dialog.visible:
			main.hud._close_dialog()
	await _wait(60)
	await _snap("/tmp/story_1.png")
	story.ui.toggle_journal()
	await _snap("/tmp/story_2.png")
	story.ui.toggle_journal()
	story.ui.open_puzzle("note", func(_ok): pass)
	await _snap("/tmp/story_3.png")
	quit()
