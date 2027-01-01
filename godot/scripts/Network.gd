extends Node
## Optional ENet UDP multiplayer helper (true UDP — zero TCP head-of-line blocking)
## Call Network.host_server(7777) for a headless dedicated server or Network.join_server("127.0.0.1", 7777)

signal player_connected(peer_id: int)
signal player_disconnected(peer_id: int)

var peer: ENetMultiplayerPeer = null
var is_dedicated_server: bool = false

func host_server(port: int = 7777, max_clients: int = 24) -> Error:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_clients)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
		is_dedicated_server = true
		print("[ERANGEL-3D] ENet UDP server listening on port %d" % port)
	return err

func join_server(address: String = "127.0.0.1", port: int = 7777) -> Error:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		print("[ERANGEL-3D] Connecting to ENet UDP server %s:%d" % [address, port])
	return err

func _on_peer_connected(id: int) -> void:
	player_connected.emit(id)

func _on_peer_disconnected(id: int) -> void:
	player_disconnected.emit(id)
