class_name ENetTransport
extends NetworkTransport

func create_host(port: int, max_clients: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	last_error = peer.create_server(port, max_clients)
	return peer if last_error == OK else null

func create_client(host: String, port: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	last_error = peer.create_client(host, port)
	return peer if last_error == OK else null
