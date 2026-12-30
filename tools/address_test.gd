extends Node
## The room address a host hands out: Radmin VPN first, then the home network, all listed.
##   godot --headless --path . res://tools/address_test.tscn

var failures := 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

func _run() -> void:
	var rank := func(all: Array) -> Array: return Net.rank_addresses(PackedStringArray(all))
	_check(rank.call(["127.0.0.1", "192.168.1.20", "26.44.3.9", "fe80::1"]) == ["26.44.3.9", "192.168.1.20"], "Radmin VPN comes first")
	_check(rank.call(["169.254.3.3", "10.0.0.5", "172.20.1.1", "8.8.4.4"]) == ["10.0.0.5", "172.20.1.1", "8.8.4.4"], "home networks before the rest, no link-local")
	_check(rank.call(["192.168.1.20", "192.168.56.1"]) == ["192.168.1.20", "192.168.56.1"], "every address is kept")
	_check(rank.call(["127.0.0.1", "::1"]) == ["127.0.0.1"], "nothing else: this machine")
	_check(Net.local_address().ends_with(":%d" % Net.port), "the first one carries the port (%s)" % Net.local_address())
	_check(not Net.local_addresses().is_empty() and Net.local_addresses()[0] == Net.local_address(), "and heads the list")
	print("ADDRESS TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
