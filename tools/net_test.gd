extends Node
## Multiplayer integration test, one process per role:
##   godot --headless --path . res://tools/net_test.tscn -- host 2
##   godot --headless --path . res://tools/net_test.tscn -- client

const PORT := 24311

var role := "host"
var expected_clients := 2
var _time := 0.0
var _ready_sent := false
var _started := false
var _snapshots := 0
var _done := false

func _ready() -> void:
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
		GameState.config = {"track": 3, "laps": 1, "weather": "rain", "equal": true, "difficulty": 2, "ai_fill": true}
		if not Net.host(PORT):
			_finish(false, "could not host")
	else:
		# Both clients ask for the host's driver: the lobby must hand out free ones.
		GameState.local_driver = 0
		Net.snapshot_received.connect(func(_d: PackedByteArray) -> void: _snapshots += 1)
		Net.join("127.0.0.1:%d" % PORT)

func _physics_process(delta: float) -> void:
	_time += delta
	if _time > 170.0:
		_finish(false, "timeout")
		return
	var scene := get_tree().current_scene
	if scene != null and scene.scene_file_path.ends_with("race.tscn"):
		scene.autopilot = true
		_started = true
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

func _check_results() -> void:
	var results: Array = GameState.results
	var finished := results.filter(func(r: Dictionary) -> bool: return r["finished"]).size()
	var unique := {}
	for r in results:
		unique[r["driver"]] = true
	var ok := results.size() == 24 and unique.size() == 24 and finished >= 22
	if role != "host":
		ok = ok and _snapshots > 300
	_finish(ok, "results=%d unique=%d finished=%d snapshots=%d driver=%d" % [results.size(), unique.size(), finished, _snapshots, GameState.local_driver])

func _finish(ok: bool, message: String) -> void:
	_done = true
	set_physics_process(false)
	print("NET TEST %s %s: %s (t=%.0fs)" % [role, "PASS" if ok else "FAIL", message, _time])
	# Give the last reliable packets time to leave.
	await get_tree().create_timer(3.0).timeout
	Net.leave()
	get_tree().quit(0 if ok else 1)
