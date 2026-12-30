extends Node
## Back-to-track: only on a held button, never from a car that can be driven, never into
## traffic, and three seconds of ghost afterwards.
##   godot --headless --path . res://tools/reset_test.tscn

const DT := 1.0 / 60.0

var race: Node
var t: TrackGenerator
var me: FormulaCarController
var other: FormulaCarController
var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

func _tick(seconds: float) -> void:
	for i in int(round(seconds / DT)):
		race.sim_step(DT)

func _put(car: FormulaCarController, s: float, lateral: float, speed: float) -> void:
	car.idx = t.index_at(s)
	car.place(t.point_at(s, lateral), t.yaw_at(s))
	car.s = s
	car.lateral = lateral
	car.vx = speed

## Stuck on the grass, with the other car parked well out of the way.
func _stranded() -> void:
	for car in [me, other]:
		car.recover_timer = 0.0
		car.ghost = false
		car.set("reset_wanted", false)
	_put(other, 900.0, 0.0, 0.0)
	_put(me, 400.0, t.half_width + 3.0, 0.0)
	Input.action_release("reset_car")
	_tick(0.1)

func _on_road(car: FormulaCarController) -> bool:
	return absf(car.lateral) <= 2.1

func _hold(seconds: float) -> void:
	Input.action_press("reset_car")
	_tick(seconds)

func _release() -> void:
	Input.action_release("reset_car")
	_tick(0.05)

func _run() -> void:
	GameState.config = {"track": 0, "laps": 5, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": false, "damage": 2}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0, 2: 1}, false, 1)
	race = load("res://scenes/race.tscn").instantiate()
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	_tick(10.0)
	t = race.track
	me = race.local_car()
	other = race.cars[1 - race.local_index]
	_check(race.director.state == "racing", "race is running")

	# Driving normally: on the road, upright, over 30 km/h.
	_put(other, 900.0, 0.0, 0.0)
	_put(me, 200.0, 0.5, 40.0)
	_hold(2.0)
	_check(float(race.get("reset_progress")) == 0.0 and me.recover_timer == 0.0 and me.speed() > 8.0, "held while driving: nothing happens (%.0f km/h)" % me.speed_kmh())
	_release()

	_stranded()
	_hold(0.1)
	_release()
	_check(me.lateral > t.half_width + 2.0 and me.recover_timer == 0.0, "a tap does nothing")

	_hold(0.75)
	var half: float = race.get("reset_progress")
	_check(half > 0.4 and half < 0.6, "the ring is half full after 0.75 s (%.2f)" % half)
	_release()
	_check(float(race.get("reset_progress")) == 0.0 and me.lateral > t.half_width + 2.0, "letting go cancels")

	_hold(1.6)
	_check(_on_road(me) and me.speed() < 1.0, "held 1.5 s: back on the road (lateral %.1f)" % me.lateral)
	_check(me.ghost and me.recover_timer > 2.7, "and a ghost (%.1f s left)" % me.recover_timer)
	_release()
	_tick(2.5)
	_check(me.ghost, "still a ghost after 2.6 s")
	_tick(1.6)
	_check(not me.ghost, "solid again after 3 s plus the linger")

	# Once it has fired, the button has to be let go before it counts again.
	_stranded()
	_hold(1.6)
	_put(me, 400.0, t.half_width + 3.0, 0.0)
	_tick(2.0)
	_check(me.lateral > t.half_width + 2.0, "holding on does not fire a second time")
	_release()

	# A car on its way: wait for it to pass.
	_stranded()
	_put(other, 310.0, 0.0, 45.0)
	_hold(1.55)
	_check(me.lateral > t.half_width + 2.0 and me.get("reset_wanted") == true, "not put down in front of a car (%.0f m behind)" % (400.0 - other.s))
	_release()
	var waited := 0.0
	while waited < 8.0 and not _on_road(me):
		other.vx = 45.0
		other.lateral = 0.0
		_tick(0.1)
		waited += 0.1
	_check(_on_road(me) and fposmod(other.s - me.s, t.length) < t.length * 0.5, "put down once it has gone by (%.1f s)" % waited)

	# Stopped on the road counts as stuck; so does pointing the wrong way.
	_stranded()
	_put(me, 400.0, 3.0, 0.0)
	_hold(1.6)
	_check(me.ghost and _on_road(me), "stopped on the road: allowed")
	_release()

	_stranded()
	me.pit_state = PitSystem.State.ENTRY
	Input.action_press("reset_car")
	for i in 100:
		me.pit_state = PitSystem.State.ENTRY
		race.sim_step(DT)
	_check(float(race.get("reset_progress")) == 0.0 and me.get("reset_wanted") != true, "refused in the pit lane")
	me.pit_state = PitSystem.State.NONE
	_release()

	_stranded()
	me.wrecked = true
	_hold(1.7)
	_check(me.lateral > t.half_width + 2.0, "refused to a retired car")
	me.wrecked = false
	_release()

	# A client's request is checked by the host just the same.
	_stranded()
	_put(me, 800.0, 0.0, 0.0)
	_put(other, 200.0, 0.0, 40.0)
	race._on_race_event({"type": "reset", "peer": 2})
	_tick(0.1)
	_check(other.speed() > 30.0 and other.recover_timer == 0.0, "host refuses a driving client")
	_put(other, 200.0, t.half_width + 3.0, 0.0)
	race._on_race_event({"type": "reset", "peer": 2})
	_tick(0.1)
	_check(_on_road(other) and other.ghost, "host resets a stranded client")

	print("RESET TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
