extends Node
## The studio behind the menus and the podium after a race.
##   godot --headless --path . res://tools/showroom_test.tscn

var _failures := 0

func _check(ok: bool, what: String) -> void:
	if ok:
		print("  ok   ", what)
	else:
		_failures += 1
		print("  FAIL ", what)

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	Settings.save_path = "user://showroom_test.cfg"
	GameState.config = {"track": 1, "laps": 3, "weather": "sunny"}
	GameState.local_driver = 0
	GameState.results = []
	for i in 24:
		GameState.results.append({"driver": i, "finished": true, "time": 180.0 + i, "best": 58.0 + i * 0.1, "laps": 3})
	var scene: Node = load(GameState.SCENES["results"]).instantiate()
	add_child(scene)
	for i in 5:
		await get_tree().process_frame

	var show: Showroom = scene.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n is Showroom)[0]
	var camera := show.camera
	var walls: Array = show.find_children("Backdrop", "MeshInstance3D", true, false)
	_check(walls.size() == 1, "a studio wall stands behind the stage")
	if walls.size() == 1:
		var round_wall: AABB = (walls[0] as MeshInstance3D).global_transform * (walls[0] as MeshInstance3D).get_aabb()
		_check(round_wall.size.x * 0.5 > camera.position.length() + 2.0 and round_wall.end.y > 12.0,
				"big enough to fill the picture (radius %.0f m, %.0f m high)" % [round_wall.size.x * 0.5, round_wall.end.y])

	var cars: Array = scene.find_children("*", "Node3D", false, false).filter(func(n: Node) -> bool: return n is CarVisual)
	_check(cars.size() == 3, "three cars on the podium")
	if cars.size() == 3:
		# Where each lands across a 16:9 screen, 0 at the left edge (the headless window is square).
		var across: Array = cars.map(func(c: Node3D) -> float:
			var local := camera.global_transform.affine_inverse() * c.global_position
			return 0.5 + local.x / (2.0 * tan(deg_to_rad(camera.fov) * 0.5) * -local.z * 16.0 / 9.0))
		_check(across[1] < across[0] and across[0] < across[2], "second left of the winner, third right (%s)" % [across])
		_check(across.all(func(x: float) -> bool: return x > 0.08 and x < 0.62), "all on screen, clear of the classification (%s)" % [across])
		_check(cars[0].position.y > cars[1].position.y and cars[1].position.y > cars[2].position.y, "each step lower than the last")
	var steps: Array = scene.find_children("Step*", "MeshInstance3D", true, false)
	var numbers: Array = scene.find_children("Number*", "Label3D", true, false).map(func(l: Label3D) -> String: return l.text)
	_check(steps.size() == 3 and numbers == ["1", "2", "3"], "three numbered steps (%d, %s)" % [steps.size(), numbers])
	var confetti: Array = scene.find_children("Confetti", "CPUParticles3D", true, false)
	_check(confetti.size() == 1 and confetti[0].emitting and confetti[0].amount >= 200, "confetti falls")
	scene.free()

	# The menu and garage share the studio, with their turntable and no confetti.
	var menu := Showroom.new()
	add_child(menu)
	await get_tree().process_frame
	_check(menu.find_children("Backdrop", "MeshInstance3D", true, false).size() == 1 and menu.turntable.visible, "the menu has the wall and its turntable")
	menu.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://showroom_test.cfg"))
	print("SHOWROOM TEST: %d failure(s)" % _failures)
	get_tree().quit(_failures)
