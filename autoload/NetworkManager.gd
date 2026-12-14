extends Node

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 3

const MAIN_MENU_SCENE := "res://scenes/ui/MainMenu.tscn"
const LOBBY_SCENE := "res://scenes/ui/Lobby.tscn"
const BOARD_SCENE := "res://scenes/game/BoardMap_SunnyArchipelago.tscn"
const PODIUM_SCENE := "res://scenes/game/PodiumAwards.tscn"

signal connection_succeeded
signal connection_failed(reason: String)
signal server_disconnected_signal(reason: String)
signal ping_counter_updated(new_count: int, last_sender_name: String)
signal player_converted_to_bot(player_id: int)

var peer: ENetMultiplayerPeer = null
var host_port: int = DEFAULT_PORT
var pending_player_name: String = ""
var sync_ping_count: int = 0
var sync_ping_last_sender: String = ""

var _next_bot_id: int = -1
var _next_local_human_id: int = 100


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func is_host() -> bool:
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		return true
	return multiplayer.multiplayer_peer != null and multiplayer.is_server()


func get_my_peer_id() -> int:
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		return 1
	if multiplayer.multiplayer_peer == null:
		return 1
	return multiplayer.get_unique_id()


func _clear_network_peer() -> void:
	if peer != null:
		peer.close()
		peer = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func start_local_mode() -> void:
	_clear_network_peer()
	GameState.play_mode = GameState.PlayMode.LOCAL_HOTSEAT
	GameState.reset_lobby_state()
	_next_bot_id = -1
	_next_local_human_id = 100
	sync_ping_count = 0
	sync_ping_last_sender = ""

	var p1_name := GameState.local_player_name.strip_edges()
	if p1_name.is_empty():
		p1_name = "Người chơi 1"

	GameState.players[1] = GameState.create_player_dict(1, p1_name, 0, false, 0, true, 0)
	GameState.players[2] = GameState.create_player_dict(2, "Người chơi 2", 1, false, 1, true, 1)
	GameState.players_updated.emit()
	GameState.settings_updated.emit()


func host_game(port: int, host_name: String) -> Error:
	_clear_network_peer()
	GameState.play_mode = GameState.PlayMode.ONLINE_ENET
	GameState.reset_lobby_state()
	_next_bot_id = -1
	sync_ping_count = 0
	sync_ping_last_sender = ""
	host_port = clampi(port, 1024, 65535)

	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(host_port, MAX_CLIENTS)
	if err != OK:
		peer = null
		return err

	multiplayer.multiplayer_peer = peer
	var clean_name := host_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Chủ phòng"
	clean_name = clean_name.substr(0, 20)

	GameState.players[1] = GameState.create_player_dict(1, clean_name, 0, false, 0, false, 0)
	GameState.players_updated.emit()
	GameState.settings_updated.emit()
	return OK


func join_game(ip: String, port: int, player_name: String) -> Error:
	_clear_network_peer()
	GameState.play_mode = GameState.PlayMode.ONLINE_ENET
	GameState.reset_lobby_state()
	sync_ping_count = 0
	sync_ping_last_sender = ""

	var clean_ip := ip.strip_edges()
	if clean_ip.is_empty():
		return ERR_INVALID_PARAMETER
	host_port = clampi(port, 1024, 65535)
	pending_player_name = player_name.strip_edges()
	if pending_player_name.is_empty():
		pending_player_name = "Người chơi"
	pending_player_name = pending_player_name.substr(0, 20)

	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_ip, host_port)
	if err != OK:
		peer = null
		return err

	multiplayer.multiplayer_peer = peer
	return OK


func disconnect_session(reason_message: String = "") -> void:
	_clear_network_peer()
	GameState.reset_lobby_state()
	GameState.last_status_message = reason_message
	sync_ping_count = 0
	sync_ping_last_sender = ""
	if get_tree().current_scene == null or get_tree().current_scene.scene_file_path != MAIN_MENU_SCENE:
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func get_local_ipv4_list() -> Array[String]:
	var ips: Array[String] = []
	for addr in IP.get_local_addresses():
		var ip_str := str(addr)
		if ":" in ip_str:
			continue
		if ip_str == "127.0.0.1" or ip_str.begins_with("127.") or ip_str.begins_with("169.254."):
			continue
		if not ips.has(ip_str):
			ips.append(ip_str)
	ips.sort()
	return ips


# ==============================================================================
# PUBLIC ACTIONS (CALLED BY UI)
# ==============================================================================

func request_update_profile(target_player_id: int, new_name: String, color_index: int, hat_index: int = -1) -> void:
	var clean_name := new_name.strip_edges().substr(0, 20)
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		_apply_profile_update(target_player_id, clean_name, color_index, hat_index)
		return
	rpc_request_update_profile.rpc_id(1, clean_name, color_index, hat_index)


func request_toggle_ready(target_player_id: int = -1) -> void:
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		var pid := target_player_id if target_player_id != -1 else 1
		if GameState.players.has(pid):
			GameState.players[pid]["is_ready"] = not bool(GameState.players[pid]["is_ready"])
			GameState.players_updated.emit()
		return
	rpc_request_toggle_ready.rpc_id(1)


func local_add_human() -> void:
	if GameState.play_mode != GameState.PlayMode.LOCAL_HOTSEAT:
		return
	var seat := GameState.get_first_free_seat()
	if seat == -1:
		return
	var new_id := _next_local_human_id
	_next_local_human_id += 1
	var color_idx := GameState.get_first_free_color()
	var label := "Người chơi %d" % (seat + 1)
	GameState.players[new_id] = GameState.create_player_dict(new_id, label, color_idx, false, seat, true, seat)
	GameState.players_updated.emit()


func host_add_bot() -> void:
	if not is_host():
		return
	var seat := GameState.get_first_free_seat()
	if seat == -1:
		return
	var bot_id := _next_bot_id
	_next_bot_id -= 1
	var color_idx := GameState.get_first_free_color()
	var random_hat := randi() % GameState.HAT_PERKS.size()
	var bot_name := "Bot %d" % (absi(bot_id))
	GameState.players[bot_id] = GameState.create_player_dict(bot_id, bot_name, color_idx, true, seat, true, random_hat)
	_broadcast_lobby_state()


func host_remove_slot(player_id: int) -> void:
	if not is_host():
		return
	if not GameState.players.has(player_id):
		return
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		if GameState.players.size() <= 1:
			return
		GameState.players.erase(player_id)
		GameState.players_updated.emit()
		return

	if player_id == 1:
		return
	var p: Dictionary = GameState.players[player_id]
	if bool(p.get("is_bot", false)):
		GameState.players.erase(player_id)
		_broadcast_lobby_state()
	else:
		host_kick_player(player_id)


func host_kick_player(peer_id: int) -> void:
	if not is_host() or GameState.play_mode != GameState.PlayMode.ONLINE_ENET:
		return
	if peer_id <= 1:
		return
	GameState.players.erase(peer_id)
	if peer != null:
		peer.disconnect_peer(peer_id, false)
	_broadcast_lobby_state()


func host_update_settings(new_settings: Dictionary) -> void:
	if not is_host():
		return
	for k in new_settings.keys():
		GameState.match_settings[k] = new_settings[k]
	var start_coins := int(GameState.match_settings.get("starting_coins", 10))
	var max_hp := int(GameState.match_settings.get("max_hp", 30))
	for pid in GameState.players.keys():
		GameState.players[pid]["coins"] = start_coins
		GameState.players[pid]["hp"] = max_hp
	_broadcast_lobby_state()


func host_start_match() -> bool:
	if not is_host():
		return false
	if not GameState.can_start_match():
		return false

	GameState.reset_match_stats()
	sync_ping_count = 0
	sync_ping_last_sender = ""

	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		GameState.match_started.emit()
		get_tree().change_scene_to_file(BOARD_SCENE)
		return true

	_broadcast_lobby_state()
	rpc_load_game_scene.rpc()
	return true


func host_return_to_lobby() -> void:
	if not is_host():
		return
	GameState.in_match = false
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		get_tree().change_scene_to_file(LOBBY_SCENE)
		return
	for pid in GameState.players.keys():
		if not bool(GameState.players[pid].get("is_bot", false)):
			GameState.players[pid]["is_ready"] = false
	_broadcast_lobby_state()
	rpc_return_to_lobby.rpc()


func host_load_podium(awards_data: Array, rankings_data: Array) -> void:
	if not is_host():
		return
	GameState.bonus_awards = awards_data.duplicate(true)
	GameState.final_rankings = rankings_data.duplicate(true)
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		get_tree().change_scene_to_file(PODIUM_SCENE)
		return
	rpc_load_podium_scene.rpc(GameState.players, awards_data, rankings_data)


func request_test_ping() -> void:
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		sync_ping_count += 1
		sync_ping_last_sender = "Local"
		ping_counter_updated.emit(sync_ping_count, sync_ping_last_sender)
		return
	rpc_request_test_ping.rpc_id(1)


func request_toggle_blood_moon() -> void:
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		GameState.set_blood_moon(not GameState.is_blood_moon)
		return
	rpc_request_toggle_blood_moon.rpc_id(1)


# ==============================================================================
# INTERNAL HOST HELPERS
# ==============================================================================

func _apply_profile_update(player_id: int, new_name: String, requested_color: int, requested_hat: int) -> void:
	if not GameState.players.has(player_id):
		return
	var p: Dictionary = GameState.players[player_id]
	if not new_name.is_empty():
		p["name"] = new_name

	var clamped_color := clampi(requested_color, 0, GameState.PLAYER_COLORS.size() - 1)
	if clamped_color != int(p["color_index"]):
		if not GameState.is_color_taken(clamped_color, player_id):
			p["color_index"] = clamped_color
		else:
			p["color_index"] = GameState.get_next_available_color(clamped_color, 1, player_id)

	if requested_hat >= 0:
		p["hat_index"] = clampi(requested_hat, 0, GameState.HAT_PERKS.size() - 1)

	GameState.players[player_id] = p
	_broadcast_lobby_state()


func _broadcast_lobby_state() -> void:
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		GameState.players_updated.emit()
		GameState.settings_updated.emit()
		return
	if multiplayer.is_server():
		rpc_sync_lobby_state.rpc(GameState.players, GameState.match_settings)


# ==============================================================================
# RPCS (HOST-AUTHORITATIVE)
# ==============================================================================

@rpc("any_peer", "call_local", "reliable")
func rpc_request_register_player(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1

	if GameState.players.has(sender_id):
		_broadcast_lobby_state()
		return

	var seat := GameState.get_first_free_seat()
	if seat == -1:
		if sender_id != 1 and peer != null:
			peer.disconnect_peer(sender_id, false)
		return

	var clean_name := player_name.strip_edges().substr(0, 20)
	if clean_name.is_empty():
		clean_name = "Người chơi %d" % (seat + 1)
	var color_idx := GameState.get_first_free_color(sender_id)
	GameState.players[sender_id] = GameState.create_player_dict(sender_id, clean_name, color_idx, false, seat, false, seat)
	_broadcast_lobby_state()


@rpc("any_peer", "call_local", "reliable")
func rpc_request_update_profile(new_name: String, color_index: int, hat_index: int = -1) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_apply_profile_update(sender_id, new_name.strip_edges().substr(0, 20), color_index, hat_index)


@rpc("any_peer", "call_local", "reliable")
func rpc_request_toggle_ready() -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	if not GameState.players.has(sender_id):
		return
	GameState.players[sender_id]["is_ready"] = not bool(GameState.players[sender_id]["is_ready"])
	_broadcast_lobby_state()


@rpc("authority", "call_local", "reliable")
func rpc_sync_lobby_state(players_dict: Dictionary, settings_dict: Dictionary) -> void:
	GameState.apply_synced_state(players_dict, settings_dict)


@rpc("authority", "call_local", "reliable")
func rpc_load_game_scene() -> void:
	GameState.in_match = true
	GameState.match_started.emit()
	get_tree().change_scene_to_file(BOARD_SCENE)


@rpc("authority", "call_local", "reliable")
func rpc_return_to_lobby() -> void:
	GameState.in_match = false
	get_tree().change_scene_to_file(LOBBY_SCENE)


@rpc("authority", "call_local", "reliable")
func rpc_load_podium_scene(players_dict: Dictionary, awards_data: Array, rankings_data: Array) -> void:
	GameState.players = players_dict.duplicate(true)
	GameState.bonus_awards = awards_data.duplicate(true)
	GameState.final_rankings = rankings_data.duplicate(true)
	get_tree().change_scene_to_file(PODIUM_SCENE)


@rpc("any_peer", "call_local", "reliable")
func rpc_request_test_ping() -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	var sender_name := "Peer %d" % sender_id
	if GameState.players.has(sender_id):
		sender_name = str(GameState.players[sender_id].get("name", sender_name))
	sync_ping_count += 1
	rpc_sync_test_ping.rpc(sync_ping_count, sender_name)


@rpc("authority", "call_local", "reliable")
func rpc_sync_test_ping(new_count: int, last_sender_name: String) -> void:
	sync_ping_count = new_count
	sync_ping_last_sender = last_sender_name
	ping_counter_updated.emit(sync_ping_count, sync_ping_last_sender)


@rpc("any_peer", "call_local", "reliable")
func rpc_request_toggle_blood_moon() -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	var next_state := not GameState.is_blood_moon
	rpc_sync_blood_moon.rpc(next_state)


@rpc("authority", "call_local", "reliable")
func rpc_sync_blood_moon(enabled: bool) -> void:
	GameState.set_blood_moon(enabled)


# ==============================================================================
# MULTIPLAYER SIGNALS
# ==============================================================================

func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	if not GameState.players.has(id):
		return
	if GameState.in_match:
		# Seamless Bot AI takeover so the match never deadlocks when a client drops!
		GameState.players[id]["is_bot"] = true
		var cur_name := str(GameState.players[id].get("name", "Player"))
		if not cur_name.ends_with(" (Bot)"):
			GameState.players[id]["name"] = cur_name + " (Bot)"
		_broadcast_lobby_state()
		player_converted_to_bot.emit(id)
	else:
		GameState.players.erase(id)
		_broadcast_lobby_state()


func _on_connected_to_server() -> void:
	rpc_request_register_player.rpc_id(1, pending_player_name)
	connection_succeeded.emit()


func _on_connection_failed() -> void:
	_clear_network_peer()
	connection_failed.emit("Không thể kết nối tới phòng. Hãy kiểm tra IP, cổng (Port) hoặc tường lửa.")


func _on_server_disconnected() -> void:
	server_disconnected_signal.emit("Chủ phòng đã đóng kết nối.")
	disconnect_session("Chủ phòng đã đóng kết nối.")
