extends SceneTree
## Знімки автокрана: xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/crane_shot.gd -- --shot=/tmp/x.png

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
	main._shot = ""
	story = root.get_node("/root/Story")
	var game = root.get_node("/root/Game")
	game.state["time"] = 11.0
	game.state["story"] = {"started": true, "level": 3, "done": {"l4_smith": true}, "prog": {}, "picked": {}, "shown": {"l4_smith": true, "l4_log": true}}
	main.start_girl_control(true)
	await _wait(20)
	var m: Dictionary = story._mission_by_id("l4_log")
	story._sync_world()
	for i in 60:
		if story._cranes.has("l4_log"):
			break
		await process_frame
		if main.hud.dialog.visible:
			main.hud._close_dialog()
	var cr: Dictionary = story._cranes["l4_log"]
	main.girl.global_position = (cr["node"] as Node3D).global_position + Vector3(0, 0, 6)
	await _wait(10)
	story.crane_enter("l4_log")
	print("ON ", story._crane_on, " ui ", story.ui)
	for i in 20:
		story.crane_tick({}, 0.03)
		await process_frame
	main.rig._want_dist = 12.0
	main.rig.yaw = rad_to_deg((cr["node"] as Node3D).rotation.y) + 20.0
	await _wait(5)
	await _snap("/tmp/crane_1.png")
	story.ui._crane_in = {"fwd": true, "sl": true}
	for i in 90:
		await process_frame
	story.ui._crane_in["fwd"] = false
	story.ui._crane_pad.visible = false
	cr["door_t"] = 5.0
	var h: Node3D = cr["node"]
	main.rig.yaw = rad_to_deg(h.rotation.y) + 150.0
	main.rig._want_dist = 11.0
	await _wait(20)
	await _snap("/tmp/crane_2b.png")
	story.ui._crane_pad.visible = true
	print("ONNOW ", story._crane_on)
	print("POS ", (cr["node"] as Node3D).global_position, " yaw ", (cr["node"] as Node3D).rotation.y, " spd ", cr["spd"])
	await _snap("/tmp/crane_2.png")
	story.crane_leave()
	main.rig.yaw = rad_to_deg(h.rotation.y) + 70.0
	main.rig._want_dist = 9.0
	for i in 8:
		await process_frame
	await _snap("/tmp/crane_3.png")
	print("GIRL ", main.girl.global_position, " vis ", main.girl.visible, " ms ", main._mount_state)
	var ck: Node3D = story._make_prop("clockmaker")
	story.root3d.add_child(ck)
	ck.global_position = main.girl.global_position + Vector3(2, 0, 0)
	ck.rotation.y = -PI / 2.0
	main.rig.yaw = 90.0
	main.rig._want_dist = 5.0
	await _wait(40)
	await _snap("/tmp/clock_1.png")
	quit()
