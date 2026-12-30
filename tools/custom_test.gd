extends Node
## The garage customiser: checking and saving designs, the panel, the car itself and aero.
##   godot --headless --path . res://tools/custom_test.tscn

const DT := 1.0 / 60.0
const FILE := "user://custom_car_test.cfg"

var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

## Colours lose a few last digits on their way through a text file.
static func _same(a: Dictionary, b: Dictionary) -> bool:
	for key: String in a:
		if a[key] is Color:
			if not (a[key] as Color).is_equal_approx(b[key]):
				return false
		elif a[key] != b[key]:
			return false
	return a.size() == b.size()

static func sample() -> Dictionary:
	return {"custom": true, "pattern": 4, "finish": 3, "number": 7, "tag": "ZZT", "aero": 2,
		"primary": Color(0, 0.5, 1), "secondary": Color(1, 1, 0), "accent": Color(1, 0, 1), "rim": Color(0, 1, 0),
		"helmet": Color(1, 0.5, 0), "helmet_trim": Color(0, 0, 1)}

func _run() -> void:
	var bad := CarCustom.sanitize({"custom": "yes", "pattern": 99, "finish": -3, "number": 1000, "tag": "a<b!cdef", "aero": "x", "primary": "red", "rim": Color(4, -1, 0.5)})
	_check(bad["custom"] == false and bad["pattern"] == 5 and bad["finish"] == 0 and bad["number"] == 99 and bad["aero"] == 0, "out-of-range values are pulled into range")
	_check(bad["tag"] == "ABC" and bad["primary"] == CarCustom.defaults()["primary"] and bad["rim"] == Color(1, 0, 0.5), "text and colours are cleaned")
	_check(CarCustom.sanitize(null) == CarCustom.defaults() and CarCustom.sanitize([1, 2]) == CarCustom.defaults(), "junk becomes the default design")

	_check(CarCustom.save_file(sample(), FILE) and CarCustom.load_file(FILE) == CarCustom.sanitize(sample()), "a design survives saving and loading")
	_check(CarCustom.load_file("user://no_such_design.cfg") == CarCustom.defaults(), "no file means the default design")

	var panel := Customizer.new()
	panel.path = FILE
	panel.setup(0)
	add_child(panel)
	var changes := [0]
	panel.changed.connect(func() -> void: changes[0] += 1)
	panel._pattern.item_selected.emit(2)
	_check(panel.data["custom"] and panel.data["pattern"] == 2 and panel._livery.selected == 1, "picking a pattern switches to the custom design")
	var before: Color = panel.data["primary"]
	panel.cycle("primary", 1)
	_check(panel.data["primary"] != before and panel._swatches["primary"].color == panel.data["primary"], "arrows walk the palette")
	panel._number.value = 63
	panel._tag.text = "ab1x"
	panel._tag.text_changed.emit(panel._tag.text)
	panel._aero.item_selected.emit(1)
	var stored := CarCustom.load_file(FILE)
	_check(stored["number"] == 63 and stored["tag"] == "AB1" and stored["aero"] == 1 and stored["pattern"] == 2, "every change is saved")
	_check(changes[0] == 5 and _same(Settings.custom_car, stored), "and announced")
	_check(PadFocus.focusables(panel).size() >= 20, "everything is reachable by gamepad")
	panel.reset()
	_check(_same(CarCustom.load_file(FILE), CarCustom.defaults()), "reset restores the default")
	panel.queue_free()

	var visual := CarVisual.new()
	add_child(visual)
	visual.setup(0, sample())
	var paint: ShaderMaterial = visual._paint
	_check(paint.get_shader_parameter("pattern") == 4 and paint.get_shader_parameter("finish") == 3 and paint.get_shader_parameter("primary") == Color(0, 0.5, 1), "the car wears the pattern, finish and colours")
	var texts := visual.find_children("*", "Label3D", true, false).map(func(n: Node) -> String: return (n as Label3D).text)
	_check(texts.has("7") and texts.has("ZZT") and not texts.has(str(RosterData.driver(0)["number"])) and visual.number_shown() == 7, "with its number and tag")
	visual.setup(0)
	_check(visual.number_shown() == int(RosterData.driver(0)["number"]) and visual._paint.get_shader_parameter("pattern") == null, "no design means the team's paint")
	visual.queue_free()

	await _distant()
	_aero()
	_race()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	print("CUSTOM TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

## A distant car's parts are out of the tree; nothing may forget about them.
func _distant() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var car := CarVisual.new()
	add_child(car)
	car.setup(0, sample())
	var all := car.find_children("*", "GeometryInstance3D", true, false).size()
	car.set_detailed(false)
	_check(car.find_children("*", "GeometryInstance3D", true, false).size() == 2, "far away only the merged car and its shadow remain")
	car.set_ghost(true)
	car.set_detailed(true)
	var meshes := car.find_children("*", "MeshInstance3D", true, false)
	var ghosted := meshes.filter(func(m: Node) -> bool: return (m as MeshInstance3D).material_overlay != null)
	_check(car.find_children("*", "GeometryInstance3D", true, false).size() == all, "every part comes back")
	_check(ghosted.size() == meshes.size() - 1, "ghosted while away, it is still a hologram up close")
	car.set_detailed(false)
	car.setup(0, sample())
	_check(car.detailed() and car.find_children("*", "GeometryInstance3D", true, false).size() == all, "redressing a distant car works")
	# Sound cars wear one body; damage splits it into its zones, a repair joins it again.
	var damage := DamageModel.new()
	damage.zones[DamageModel.Zone.NOSE] = 0.4
	car.set_damage(damage)
	var split := car.find_children("*", "MeshInstance3D", true, false).size()
	damage.zones[DamageModel.Zone.NOSE] = 1.0
	car.set_damage(damage)
	var joined := car.find_children("*", "MeshInstance3D", true, false).size()
	_check(split - joined >= 20, "%d fewer meshes to draw while sound" % (split - joined))
	car.set_detailed(false)
	car.free()
	await get_tree().process_frame      # parts replaced by setup are freed at the frame's end
	await get_tree().process_frame
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= orphans, "nothing is left behind when it goes")

## Each aero preset on the same straight and the same corner.
func _aero() -> void:
	var track := TrackGenerator.new()
	add_child(track)
	track.build(0, false)
	var top: Array[float] = []
	var grip: Array[float] = []
	for preset in 3:
		var car := FormulaCarController.new()
		add_child(car)
		car.setup(0, track, true, false, {"aero": preset})
		car.idx = 0
		car.place(track.point_at(0.0), track.yaw_at(0.0))
		car.vx = 78.0
		for i in 60 * 30:
			# Held on an endless straight: only speed is of interest.
			car.throttle = 1.0
			car.step(DT)
			var at := fposmod(car.s, track.length)
			if at > 120.0 or car.wall_hit > 0.0:
				var speed := car.vx
				car.idx = 0
				car.place(track.point_at(0.0), track.yaw_at(0.0))
				car.vx = speed
				car.gear = 8
		top.append(car.vx * 3.6)
		# Downforce shows as how hard the car can turn at speed.
		car.idx = 0
		car.place(track.point_at(0.0), track.yaw_at(0.0))
		car.vx = 75.0
		var hardest := 0.0
		for i in 45:
			car.throttle = 0.5
			# Away from the pit wall, which stands close to the line.
			car.steer_input = -track.pit_side
			car.step(DT)
			hardest = maxf(hardest, absf(car.yaw_rate * car.vx))
		grip.append(hardest)
		car.free()
	print("    top speed %.0f / %.0f / %.0f km/h, cornering %.1f / %.1f / %.1f m/s2" % [top[0], top[1], top[2], grip[0], grip[1], grip[2]])
	_check(top[2] > top[0] + 5.0 and top[0] > top[1] + 5.0, "low drag is fastest, high downforce slowest")
	_check(grip[1] > grip[0] * 1.01 and grip[0] > grip[2] * 1.01, "high downforce corners hardest, low drag least")
	track.free()

func _race() -> void:
	Settings.custom_car = CarCustom.sanitize(sample())
	GameState.config = {"track": 0, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": true, "damage": 2}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 1, {1: Settings.custom_car})
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.force_visuals = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	var me: FormulaCarController = race.local_car()
	_check(me.visual.number_shown() == 7 and me.aero_drag == CarCustom.AERO_DRAG[2], "the design and aero go into the race")
	_check(GameState.code_of(0) == "ZZT" and GameState.colour_of(0) == Color(0, 0.5, 1), "tower and map show the tag and colour")
	var other: FormulaCarController = race.cars[0]
	_check(not GameState.design_of(other.driver_index)["custom"] and other.aero_drag == 1.0, "computer cars keep team paint and balanced aero")
	race.free()
