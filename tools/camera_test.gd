extends Node
## The T-cam's framing on a 16:9 screen, its field of view, and that the chosen view is remembered.
##   godot --headless --path . res://tools/camera_test.tscn

const DT := 1.0 / 60.0

var _failures := 0
var race: Node

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	_failures += 0 if ok else 1

## Where a point in the car's frame (x right, y up, z back) lands, as fractions of the screen
## from its left and top edges.  Negative depth gives a point far off screen.
func _screen(car: FormulaCarController, point: Vector3) -> Vector2:
	var camera: Camera3D = race.rig.camera
	var local := camera.global_transform.affine_inverse() * (car.global_transform * point)
	if local.z >= -camera.near:
		return Vector2(-9, -9)
	var half := tan(deg_to_rad(camera.fov) * 0.5) * -local.z
	return Vector2(0.5 + local.x / (2.0 * half * 16.0 / 9.0), 0.5 - local.y / (2.0 * half))

func _on_screen(p: Vector2) -> bool:
	return p.x >= 0.0 and p.x <= 1.0 and p.y >= 0.0 and p.y <= 1.0

func _start_race() -> void:
	race = load("res://scenes/race.tscn").instantiate()
	race.force_visuals = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	race.set_process(false)
	race._place_beacon()

func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	race._unhandled_input(event)

func _run() -> void:
	Settings.save_path = "user://camera_test.cfg"
	Settings.use_default_assists()
	GameState.config = {"track": 0, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": true}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 1)
	_start_race()
	var car: FormulaCarController = race.local_car()
	var rig: CameraRig = race.rig
	_check(CameraRig.MODES[rig.mode] == "tcam", "a race starts in the T-cam by default")

	var t: TrackGenerator = race.track
	car.idx = t.index_at(120.0)
	car.place(t.point_at(120.0, 0.0), t.yaw_at(120.0))
	car.s = 120.0
	rig.set_target(car)
	rig.update_camera(1.0)
	var camera := rig.camera
	var eye: Vector3 = car.global_transform.affine_inverse() * camera.global_position
	_check(absf(eye.x) < 0.01 and eye.y > 1.15 and eye.y < 1.4 and eye.z > 0.3, "it sits on the air intake, dead centre (%.2f, %.2f, %.2f)" % [eye.x, eye.y, eye.z])
	var down := rad_to_deg(asin(clampf((car.global_transform.basis.inverse() * -camera.global_transform.basis.z).y * -1.0, -1.0, 1.0)))
	_check(down > 13.0 and down < 15.0, "looking %.1f degrees down" % down)
	_check(camera.fov >= 58.0 and camera.fov <= 60.0, "vertical field of view %.1f at rest" % camera.fov)

	var horizon := _screen(car, eye + Vector3(0, 0, -2000.0))
	_check(horizon.y > 0.25 and horizon.y < 0.30, "horizon %.0f%% from the top" % (horizon.y * 100.0))
	var halo := _screen(car, Vector3(0, 0.945, -0.55))
	_check(absf(halo.x - 0.5) < 0.01 and halo.y > 0.45 and halo.y < 0.55, "top of the halo in the middle (%.0f%%, %.0f%%)" % [halo.x * 100.0, halo.y * 100.0])
	for side in [-1.0, 1.0]:
		var name := "left" if side < 0.0 else "right"
		var x: float = side * CarMeshBuilder.TRACK_X
		var centre := _screen(car, Vector3(x, CarMeshBuilder.WHEEL_R, CarMeshBuilder.FRONT_Z))
		var from_middle := absf(centre.x - 0.5)
		_check(from_middle > 0.14 and from_middle < 0.23, "%s front tyre at %.0f%% across" % [name, centre.x * 100.0])
		var whole := true
		for dy in [-0.34, 0.34]:
			for dz in [-0.34, 0.34]:
				whole = whole and _on_screen(_screen(car, Vector3(x + side * 0.17, CarMeshBuilder.WHEEL_R + dy * 0.9, CarMeshBuilder.FRONT_Z + dz * 0.9)))
		_check(whole, "%s front tyre entirely in view" % name)
		var mirror := _screen(car, Vector3(side * 0.55, 0.74, -0.42))
		_check(_on_screen(mirror) and mirror.y > 0.52 and mirror.y < 0.72, "%s mirror a little below mid height (%.0f%%, %.0f%%)" % [name, mirror.x * 100.0, mirror.y * 100.0])
	# The helmet may peek in at the bottom but must not stand between the camera and the dash.
	var head: Node3D = car.visual._helmet.get_child(0)
	var centre := car.to_local(head.global_position)
	var wheel := car.to_local(car.visual._helm.global_position)
	var sight := Geometry3D.get_closest_point_to_segment(centre, eye, wheel)
	_check(sight.distance_to(centre) > 0.17, "the steering wheel is seen over the helmet (clear by %.2f m)" % (sight.distance_to(centre) - 0.15))
	var helmet := _screen(car, centre + Vector3.UP * 0.15)
	_check(_on_screen(helmet) and helmet.y > 0.78 and car.visual._helmet.visible, "top of the helmet shows, %.0f%% down" % (helmet.y * 100.0))
	var dash := _screen(car, Vector3(0, 0.70, -0.29))
	_check(_on_screen(dash) and dash.y > 0.55, "steering wheel in view, %.0f%% down" % (dash.y * 100.0))

	# Speed widens the view a little, no more.
	var rest := camera.fov
	car.vx = 95.0
	rig.update_camera(DT)
	_check(camera.fov > rest + 1.0 and camera.fov <= rest + 5.01, "field of view %.1f at speed" % camera.fov)
	car.vx = 0.0

	rig.look_back = true
	rig.update_camera(DT)
	_check((-camera.global_transform.basis.z).dot(car.forward()) < -0.9, "look back looks back")
	var wing := _screen(car, Vector3(0, 1.1, 2.3))
	_check(wing.y > 0.6, "over the car's own rear wing (its top %.0f%% down)" % (wing.y * 100.0))
	rig.look_back = false

	# The player's choice survives to the next race.
	_press("camera")
	var chosen: int = rig.mode
	_check(CameraRig.MODES[chosen] == "cockpit", "the camera key still steps through the views")
	Settings.camera_mode = 0
	Settings.load_settings()
	_check(Settings.camera_mode == chosen, "the choice is written to the settings file")
	race.free()
	_start_race()
	_check(race.rig.mode == chosen, "the next race starts in it")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.save_path))

	print("CAMERA TEST: %d failure(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
