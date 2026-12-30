extends Node
## Autoload "Net": lobby state and every RPC.  The host is authoritative.

signal lobby_changed
signal joined
signal failed(message_key: String)
signal snapshot_received(data: PackedByteArray)
signal race_event(event: Dictionary)
signal debris_received(data: PackedByteArray)

enum Mode { OFFLINE, HOST, CLIENT }

var mode: Mode = Mode.OFFLINE
var transport: NetworkTransport = ENetTransport.new()
## peer_id -> {"driver": int, "ready": bool, "custom": design}
var players: Dictionary = {}
## peer_id -> latest input dictionary (host only)
var inputs: Dictionary = {}
var loaded: Dictionary = {}
var in_race := false
var port := GameConfig.DEFAULT_PORT
var _peer: MultiplayerPeer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _fail("connect_failed"))
	multiplayer.server_disconnected.connect(func() -> void: _fail("disconnected"))
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)

func is_active() -> bool:
	return mode != Mode.OFFLINE

func my_id() -> int:
	return multiplayer.get_unique_id() if is_active() else 1

func host(listen_port: int) -> bool:
	leave()
	_peer = transport.create_host(listen_port, GameConfig.MAX_PLAYERS - 1)
	if _peer == null:
		return false
	port = listen_port
	multiplayer.multiplayer_peer = _peer
	mode = Mode.HOST
	players = {1: {"driver": GameState.local_driver, "ready": true, "custom": Settings.custom_car.duplicate()}}
	lobby_changed.emit()
	return true

func join(address: String) -> bool:
	leave()
	var parsed := NetworkTransport.parse_address(address, GameConfig.DEFAULT_PORT)
	if parsed.is_empty():
		failed.emit("bad_address")
		return false
	_peer = transport.create_client(parsed[0], parsed[1])
	if _peer == null:
		failed.emit("connect_failed")
		return false
	multiplayer.multiplayer_peer = _peer
	mode = Mode.CLIENT
	return true

func leave() -> void:
	if _peer != null:
		transport.close(_peer)
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = Mode.OFFLINE
	players = {}
	inputs = {}
	loaded = {}
	in_race = false

func _fail(key: String) -> void:
	var was_racing := in_race
	leave()
	failed.emit(key)
	if was_racing:
		GameState.goto("menu")

func _on_connected() -> void:
	_hello.rpc_id(1, GameConfig.version(), GameState.local_driver, Settings.custom_car)

func _on_peer_disconnected(id: int) -> void:
	if mode != Mode.HOST:
		return
	players.erase(id)
	inputs.erase(id)
	loaded.erase(id)
	race_event.emit({"type": "left", "peer": id})
	_broadcast_lobby()

func free_driver(preferred: int, except_peer: int) -> int:
	var used := {}
	for p in players:
		if p != except_peer:
			used[players[p]["driver"]] = true
	if not used.has(preferred):
		return preferred
	for i in RosterData.DRIVERS.size():
		if not used.has(i):
			return i
	return preferred

@rpc("any_peer", "reliable")
func _hello(version: String, preferred: int, custom: Dictionary) -> void:
	if mode != Mode.HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	if version != GameConfig.version() or in_race or players.size() >= GameConfig.MAX_PLAYERS:
		_peer.disconnect_peer(id)
		return
	players[id] = {"driver": free_driver(clampi(preferred, 0, 23), id), "ready": false, "custom": CarCustom.sanitize(custom)}
	_broadcast_lobby()

func _broadcast_lobby() -> void:
	if mode != Mode.HOST:
		return
	_sync_lobby.rpc(players, GameState.config)
	lobby_changed.emit()

@rpc("authority", "reliable")
func _sync_lobby(new_players: Dictionary, config: Dictionary) -> void:
	var first := players.is_empty()
	players = new_players
	GameState.config = config
	if players.has(my_id()):
		GameState.local_driver = players[my_id()]["driver"]
	if first:
		joined.emit()
	lobby_changed.emit()

func set_config(key: String, value: Variant) -> void:
	GameState.config[key] = value
	_broadcast_lobby()

func request_driver(index: int) -> void:
	GameState.local_driver = index
	if mode == Mode.HOST:
		_apply_driver(1, index)
	elif mode == Mode.CLIENT:
		_request_driver.rpc_id(1, index)

@rpc("any_peer", "reliable")
func _request_driver(index: int) -> void:
	if mode == Mode.HOST:
		_apply_driver(multiplayer.get_remote_sender_id(), index)

## Duplicate picks are refused: the player keeps their current driver.
func _apply_driver(id: int, index: int) -> void:
	if not players.has(id) or index < 0 or index >= RosterData.DRIVERS.size():
		return
	if free_driver(index, id) == index:
		players[id]["driver"] = index
	if id == 1:
		GameState.local_driver = players[1]["driver"]
	_broadcast_lobby()

func set_ready(value: bool) -> void:
	if mode == Mode.CLIENT:
		_set_ready.rpc_id(1, value)

@rpc("any_peer", "reliable")
func _set_ready(value: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode == Mode.HOST and players.has(id):
		players[id]["ready"] = value
		_broadcast_lobby()

func all_ready() -> bool:
	for p in players:
		if not players[p]["ready"]:
			return false
	return true

func start_race() -> bool:
	if mode != Mode.HOST or not all_ready():
		return false
	var humans := {}
	var designs := {}
	for p in players:
		humans[p] = players[p]["driver"]
		designs[p] = players[p].get("custom")
	var grid := GameState.build_grid(humans, GameState.config["ai_fill"], randi(), designs)
	loaded = {}
	inputs = {}
	_begin_race.rpc(GameState.config, grid)
	_begin_race(GameState.config, grid)
	return true

@rpc("authority", "reliable")
func _begin_race(config: Dictionary, grid: Array) -> void:
	GameState.config = config
	GameState.grid.assign(grid)
	in_race = true
	GameState.goto("race")

func report_loaded() -> void:
	if mode == Mode.HOST:
		loaded[1] = true
	elif mode == Mode.CLIENT:
		_loaded.rpc_id(1)

@rpc("any_peer", "reliable")
func _loaded() -> void:
	loaded[multiplayer.get_remote_sender_id()] = true

func everyone_loaded() -> bool:
	for p in players:
		if not loaded.has(p):
			return false
	return true

func send_input(seq: int, throttle: float, brake: float, steer: float, flags: int) -> void:
	_input_rpc.rpc_id(1, seq, throttle, brake, steer, flags)

@rpc("any_peer", "unreliable_ordered", "call_remote", 1)
func _input_rpc(seq: int, throttle: float, brake: float, steer: float, flags: int) -> void:
	if mode != Mode.HOST:
		return
	inputs[multiplayer.get_remote_sender_id()] = {"seq": seq, "throttle": clampf(throttle, 0.0, 1.0),
		"brake": clampf(brake, 0.0, 1.0), "steer": clampf(steer, -1.0, 1.0), "flags": flags}

func request_reset() -> void:
	_reset.rpc_id(1)

@rpc("any_peer", "reliable")
func _reset() -> void:
	if mode == Mode.HOST:
		race_event.emit({"type": "reset", "peer": multiplayer.get_remote_sender_id()})

func send_snapshot(peer: int, data: PackedByteArray) -> void:
	_snapshot.rpc_id(peer, data)

@rpc("authority", "unreliable_ordered", "call_remote", 2)
func _snapshot(data: PackedByteArray) -> void:
	snapshot_received.emit(data)

func broadcast_event(event: Dictionary) -> void:
	if mode == Mode.HOST:
		_event.rpc(event)

@rpc("authority", "reliable")
func _event(event: Dictionary) -> void:
	race_event.emit(event)

func broadcast_debris(data: PackedByteArray) -> void:
	if mode == Mode.HOST:
		_debris.rpc(data)

@rpc("authority", "unreliable_ordered", "call_remote", 3)
func _debris(data: PackedByteArray) -> void:
	debris_received.emit(data)

func end_race(results: Array) -> void:
	if mode == Mode.HOST:
		_end_race.rpc(results)
		_end_race(results)

@rpc("authority", "reliable")
func _end_race(results: Array) -> void:
	in_race = false
	GameState.results.assign(results)
	GameState.goto("results")

func return_to_lobby() -> void:
	if mode == Mode.HOST:
		for p in players:
			players[p]["ready"] = p == 1
		_return.rpc()
		_return()
		_broadcast_lobby()

@rpc("authority", "reliable")
func _return() -> void:
	in_race = false
	GameState.goto("lobby")

## This machine's IPv4 addresses, the one friends are most likely to reach first: Radmin VPN
## (26.x), then the home network, then whatever else there is.
static func rank_addresses(all: PackedStringArray) -> Array:
	var radmin: Array = []
	var home: Array = []
	var other: Array = []
	for ip in all:
		if ip.count(".") != 3 or ip.begins_with("127.") or ip.begins_with("169.254."):
			continue
		var second := int(ip.get_slice(".", 1))
		if ip.begins_with("26."):
			radmin.append(ip)
		elif ip.begins_with("192.168.") or ip.begins_with("10.") or (ip.begins_with("172.") and second >= 16 and second <= 31):
			home.append(ip)
		else:
			other.append(ip)
	var out: Array = radmin + home + other
	return out if not out.is_empty() else ["127.0.0.1"]

## The same, ready to hand to a friend.
func local_addresses() -> Array:
	return rank_addresses(IP.get_local_addresses()).map(func(ip: String) -> String: return "%s:%d" % [ip, port])

func local_address() -> String:
	return local_addresses()[0]
