extends Node
## Multiplayer integration test, one process per role.  During the race the host damages
## cars, changes tyres, holds a car in its box and ghosts another; each client must see all
## of it, and its own damaged car must get repaired through a real pit stop.
##   godot --headless --path . res://tools/net_test.tscn -- host 2
##   godot --headless --path . res://tools/net_test.tscn -- client

const PORT := 24311

var _touches := 0
var role := "host"
var expected_clients := 2
var _time := 0.0
var _ready_sent := false
var _started := false
var _snapshots := 0
var _done := false
var _race_time := 0.0
var _staged := false
var _sc_step := 0
var _seen: Dictionary = {}
var _own_damaged := false
var _finish_events: Dictionary = {}
var _early_finish := ""

func _ready() -> void:
	Settings.use_default_assists()
	var args := OS.get_cmdline_user_args()
	role = args[0] if args.size() > 0 else role
	expected_clients = int(args[1]) if args.size() > 1 else expected_clients
	_setup.call_deferred()

func _setup() -> void:
	# Stay alive across scene changes.
	reparent(get_tree().root)
	get_tree().current_scene = null
	Net.failed.connect(func(key: String) -> void:
		if not _done:
			_finish(false, "network failure: " + key))
	if role == "host":
		GameState.local_driver = 0
		GameState.config = {"track": 3, "laps": 2, "weather": "rain", "equal": true, "difficulty": 2, "ai_fill": true, "damage": 2, "ghost_rule": SmartGhostDirector.Rule.FULL if "full" in OS.get_cmdline_user_args() else 0}
		if not Net.host(PORT):
			_finish(false, "could not host")
	else:
		# Both clients ask for the host's driver: the lobby must hand out free ones.
		GameState.local_driver = 0
		# Each client brings its own design; everyone else must see it.
		Settings.custom_car = CarCustom.sanitize({"custom": true, "pattern": 4, "tag": "CL%d" % (OS.get_process_id() % 10), "number": 7, "aero": 2, "primary": Color(0, 0.5, 1)})
		Net.snapshot_received.connect(func(_d: PackedByteArray) -> void: _snapshots += 1)
		Net.race_event.connect(func(event: Dictionary) -> void:
			if event.get("type", "") == "finish":
				_finish_events[int(event["car"])] = true)
		Net.join("127.0.0.1:%d" % PORT)

func _physics_process(delta: float) -> void:
	_time += delta
	# The race stays open for a lap and a half after the winner, so this is generous.
	if _time > 520.0:
		_finish(false, "timeout")
		return
	var scene := get_tree().current_scene
	if scene != null and scene.scene_file_path.ends_with("race.tscn"):
		scene.autopilot = true
		_started = true
		if scene.director != null and (scene.director.state == "racing" or scene.director.state == "finished"):
			_race_time += delta
			if role == "host":
				_stage(scene)
			else:
				_observe(scene)
		return
	if scene != null and scene.scene_file_path.ends_with("results.tscn"):
		_check_results()
		return
	if role == "host":
		if not _started and Net.players.size() == expected_clients + 1 and Net.all_ready():
			var drivers := {}
			for p in Net.players:
				drivers[Net.players[p]["driver"]] = true
			if drivers.size() != Net.players.size():
				_finish(false, "duplicate drivers in lobby")
				return
			_started = Net.start_race()
	elif not _ready_sent and Net.players.has(Net.my_id()):
		_ready_sent = true
		Net.set_ready(true)

## Host: fixed car indices the clients can look for (AI cars sit after the humans).
func _stage(race: Node) -> void:
	if _race_time < 12.0:
		return
	_stage_control(race)
	var picks := _picks(race)
	# A pile-up zone that follows one car, so clients see it ghosted.
	var haunted: FormulaCarController = race.cars[picks[3]]
	race.ghosts.zones.clear()
	race.ghosts.zones.append({"pos": haunted.position, "s": haunted.s, "time": 1.0})
	if not _staged:
		_staged = true
		var hurt: FormulaCarController = race.cars[picks[0]]
		hurt.damage.zones[DamageModel.Zone.REAR_WING] = 0.3
		hurt.apply_condition()
		race.cars[picks[1]].tyres.fit(TireSet.Compound.HARD)
		var boxed: FormulaCarController = race.cars[picks[2]]
		boxed.s = race.track.pit_s(race.track.pit_box_u(PitSystem.team_index(boxed)))
		boxed.idx = race.track.index_at(boxed.s)
		boxed.place(race.track.point_at(boxed.s, race.track.pit_lateral(TrackGenerator.PIT_BOX_OFFSET)), race.track.yaw_at(boxed.s))
		boxed.lateral = race.track.pit_lateral(TrackGenerator.PIT_BOX_OFFSET)
		boxed.pit_state = PitSystem.State.SERVICE
		boxed.pit_timer = 20.0
		for i in race.cars.size():
			if race.peers[i] > 1:
				var car: FormulaCarController = race.cars[i]
				car.damage.zones[DamageModel.Zone.FRONT_WING_L] = 0.2
				car.apply_condition()

## A Safety Car period, called and then ended by the host, for the clients to follow.
func _stage_control(race: Node) -> void:
	if _sc_step == 0 and _race_time > 30.0:
		_sc_step = 1
		var leader: FormulaCarController = race.cars[race.director.order()[0]]
		race.control.force_crash(fposmod(leader.s + race.track.length * 0.5, race.track.length))
		if race.control.phase == RaceControl.Phase.SC:
			var pace: RaceControl.Pace = race.control.safety_car
			pace.active = true
			pace.leading = true
			pace.s = fposmod(leader.s + 60.0, race.track.length)
			pace.speed = 30.0
	elif _sc_step == 1 and _race_time > 50.0:
		_sc_step = 2
		if race.control.phase == RaceControl.Phase.SC:
			race.control._end_neutral()

## Four AI cars by grid index, the same on every peer.
func _picks(race: Node) -> Array:
	var ai: Array = []
	for i in race.cars.size():
		if race.peers[i] == 0:
			ai.append(i)
	return [ai[2], ai[5], ai[8], ai[11]]

func _observe(race: Node) -> void:
	_touches = maxi(_touches, race.touches)
	# A client must never decide on its own that a car has finished.
	for i in race.cars.size():
		if race.director.info[i]["finished"] and not _finish_events.has(i) and _early_finish == "":
			_early_finish = "car %d marked finished at t=%.0f without a host event (completed=%d)" % [i, _race_time, race.director.info[i]["completed"]]
	if _race_time < 12.0:
		return
	var picks := _picks(race)
	if race.control.phase == RaceControl.Phase.SC and race.control.safety_car.active and race.control.safety_car.s > 0.0:
		_seen["safety_car"] = true
	if _seen.has("safety_car") and race.control.phase == RaceControl.Phase.GREEN:
		_seen["restart"] = true
	for entry: Array in race.control.log:
		if entry[0] == "sc_out":
			_seen["sc_message"] = true
	if race.cars[picks[0]].damage.zones[DamageModel.Zone.REAR_WING] < 0.5:
		_seen["damage"] = true
	if race.cars[picks[1]].tyres.compound == TireSet.Compound.HARD:
		_seen["tyre"] = true
	if race.cars[picks[2]].pit_state == PitSystem.State.SERVICE:
		_seen["pit"] = true
	if race.cars[picks[3]].ghost and _race_time > 16.0:
		_seen["ghost"] = true
	var designed := 0
	for i in race.cars.size():
		var theirs: FormulaCarController = race.cars[i]
		var design := GameState.design_of(theirs.driver_index)
		if race.peers[i] > 1 and design["custom"] and design["tag"].begins_with("CL") and design["number"] == 7 \
				and theirs.aero_drag == CarCustom.AERO_DRAG[2]:
			designed += 1
	if designed == 2:
		_seen["design"] = true
	var me: FormulaCarController = race.local_car()
	if me.damage.zones[DamageModel.Zone.FRONT_WING_L] < 0.4:
		_own_damaged = true
		_seen["own_damage"] = true
	elif _own_damaged and me.damage.total_loss() < 0.05:
		_seen["own_repair"] = true

func _check_results() -> void:
	var results: Array = GameState.results
	var finished := results.filter(func(r: Dictionary) -> bool: return r["finished"]).size()
	var unique := {}
	for r in results:
		unique[r["driver"]] = true
	var ok := results.size() == 24 and unique.size() == 24 and finished >= 22
	if role != "host":
		var wanted := ["damage", "tyre", "pit", "ghost", "own_damage", "own_repair", "design", "safety_car", "restart", "sc_message"]
		if int(GameState.config.get("ghost_rule", 0)) == SmartGhostDirector.Rule.FULL:
			# No pile-up zones in a full ghost room, and nothing to touch on any machine.
			wanted.erase("ghost")
			for key: String in ["safety_car", "restart", "sc_message"]:
				wanted.erase(key)
			print("NET TEST client full ghost, touches=%d" % _touches)
			ok = ok and _touches == 0
		var missing := wanted.filter(func(k: String) -> bool: return not _seen.has(k))
		ok = ok and _snapshots > 300 and missing.is_empty() and _early_finish == ""
		if _early_finish != "":
			print("NET TEST client early finish: ", _early_finish)
		print("NET TEST client replicated: ", _seen.keys(), " missing: ", missing)
	_finish(ok, "results=%d unique=%d finished=%d snapshots=%d driver=%d" % [results.size(), unique.size(), finished, _snapshots, GameState.local_driver])

func _finish(ok: bool, message: String) -> void:
	_done = true
	set_physics_process(false)
	print("NET TEST %s %s: %s (t=%.0fs)" % [role, "PASS" if ok else "FAIL", message, _time])
	# Give the last reliable packets time to leave.
	await get_tree().create_timer(3.0).timeout
	Net.leave()
	get_tree().quit(0 if ok else 1)
