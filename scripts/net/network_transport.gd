class_name NetworkTransport
extends RefCounted
## Transport abstraction.  The game only sees a MultiplayerPeer, so a GodotSteam
## transport can be added by overriding these three methods.

var last_error := OK

func create_host(_port: int, _max_clients: int) -> MultiplayerPeer:
	push_error("NetworkTransport.create_host must be overridden")
	last_error = ERR_UNAVAILABLE
	return null

func create_client(_host: String, _port: int) -> MultiplayerPeer:
	push_error("NetworkTransport.create_client must be overridden")
	last_error = ERR_UNAVAILABLE
	return null

func close(peer: MultiplayerPeer) -> void:
	if peer != null:
		peer.close()

## Parses "host:port" (port optional).  Returns [] when invalid.
static func parse_address(text: String, default_port: int) -> Array:
	var cleaned := text.strip_edges()
	for prefix in ["udp://", "tcp://", "http://", "https://"]:
		cleaned = cleaned.trim_prefix(prefix)
	cleaned = cleaned.trim_suffix("/")
	if cleaned.is_empty() or cleaned.contains(" "):
		return []
	var parts := cleaned.split(":")
	if parts.size() == 1:
		return [parts[0], default_port]
	if parts.size() != 2 or parts[0].is_empty() or not parts[1].is_valid_int():
		return []
	var port := parts[1].to_int()
	if port < 1 or port > 65535:
		return []
	return [parts[0], port]
