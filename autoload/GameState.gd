extends Node

enum PlayMode {
	LOCAL_HOTSEAT,
	ONLINE_ENET,
}

const MAX_PLAYERS := 4
const PROFILE_PATH := "user://profile.cfg"

const PLAYER_COLORS: Array[Color] = [
	Color("#E63946"), # 0: Đỏ
	Color("#2A7DE1"), # 1: Xanh Dương
	Color("#F4B942"), # 2: Vàng
	Color("#2EB85C"), # 3: Xanh Lá
	Color("#9B5DE5"), # 4: Tím
	Color("#F77F00"), # 5: Cam
	Color("#00BBF9"), # 6: Xanh Ngọc
	Color("#F15BB5"), # 7: Hồng
]

const PLAYER_COLOR_NAMES: Array[String] = [
	"Đỏ",
	"Xanh Dương",
	"Vàng",
	"Xanh Lá",
	"Tím",
	"Cam",
	"Xanh Ngọc",
	"Hồng",
]

const HAT_PERKS: Array[Dictionary] = [
	{
		"id": "pirate",
		"name": "Mũ Hải Tặc",
		"desc": "Cướp hoặc đánh rơi xu đối thủ được thưởng thêm +2 Xu",
		"model": "res://assets/models/hat_pirate.glb",
	},
	{
		"id": "wizard",
		"name": "Mũ Pháp Sư",
		"desc": "Mang tối đa 4 vật phẩm thay vì 3",
		"model": "res://assets/models/hat_wizard.glb",
	},
	{
		"id": "engineer",
		"name": "Mũ Công Binh",
		"desc": "Thấy bóng mờ Mìn Ẩn & miễn nhiễm đẩy lùi 1 lần / 3 vòng",
		"model": "res://assets/models/hat_engineer.glb",
	},
	{
		"id": "jester",
		"name": "Mũ Hề",
		"desc": "Tung xúc xắc ra số 1 tự động thưởng bù +5 Xu",
		"model": "res://assets/models/hat_jester.glb",
	},
]

signal players_updated
signal settings_updated
signal match_started
signal blood_moon_changed(is_blood_moon: bool)

var play_mode: PlayMode = PlayMode.LOCAL_HOTSEAT
var players: Dictionary = {} # { player_id (int): Dictionary }
var match_settings: Dictionary = {
	"total_rounds": 10,
	"starting_coins": 10,
	"max_hp": 30,
}
var current_round: int = 1
var is_blood_moon: bool = false
var in_match: bool = false
var active_chest_tile_id: int = 9
var final_rankings: Array = []
var bonus_awards: Array = []
var local_player_name: String = "Người chơi"
var last_status_message: String = ""


func _ready() -> void:
	load_profile()


func load_profile() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PROFILE_PATH) == OK:
		var saved_name := str(cfg.get_value("profile", "player_name", "Người chơi")).strip_edges()
		if not saved_name.is_empty():
			local_player_name = saved_name


func save_profile(new_name: String = "") -> void:
	if not new_name.strip_edges().is_empty():
		local_player_name = new_name.strip_edges().substr(0, 20)
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "player_name", local_player_name)
	cfg.save(PROFILE_PATH)


func create_player_dict(
	id: int,
	p_name: String,
	color_index: int,
	is_bot: bool,
	seat_index: int,
	is_ready: bool = false,
	hat_index: int = -1
) -> Dictionary:
	var clamped_seat := clampi(seat_index, 0, MAX_PLAYERS - 1)
	var final_hat := clamped_seat % HAT_PERKS.size() if hat_index < 0 else clampi(hat_index, 0, HAT_PERKS.size() - 1)
	var max_hp_val := int(match_settings.get("max_hp", 30))
	return {
		"id": id,
		"name": p_name,
		"color_index": clampi(color_index, 0, PLAYER_COLORS.size() - 1),
		"hat_index": final_hat,
		"is_bot": is_bot,
		"is_ready": is_ready,
		"seat_index": clamped_seat,
		"tile_id": 0,
		"coins": int(match_settings.get("starting_coins", 10)),
		"trophies": 0,
		"hp": max_hp_val,
		"max_hp": max_hp_val,
		"engineer_shield_cooldown": 0,
		"stats": {
			"steps_walked": 0,
			"red_chaos_hits": 0,
			"damage_dealt": 0,
			"damage_taken": 0,
			"duels_won": 0,
			"minigames_won": 0,
		},
	}


func get_hat_perk(hat_index: int) -> Dictionary:
	return HAT_PERKS[clampi(hat_index, 0, HAT_PERKS.size() - 1)]


func reset_lobby_state() -> void:
	players.clear()
	match_settings = {
		"total_rounds": 10,
		"starting_coins": 10,
		"max_hp": 30,
	}
	current_round = 1
	is_blood_moon = false
	in_match = false
	active_chest_tile_id = 9
	final_rankings.clear()
	bonus_awards.clear()
	players_updated.emit()
	settings_updated.emit()


func reset_match_stats() -> void:
	current_round = 1
	is_blood_moon = false
	in_match = true
	active_chest_tile_id = 9
	final_rankings.clear()
	bonus_awards.clear()
	var start_coins := int(match_settings.get("starting_coins", 10))
	var max_hp := int(match_settings.get("max_hp", 30))
	for pid in players.keys():
		players[pid]["tile_id"] = 0
		players[pid]["coins"] = start_coins
		players[pid]["trophies"] = 0
		players[pid]["hp"] = max_hp
		players[pid]["max_hp"] = max_hp
		players[pid]["engineer_shield_cooldown"] = 0
		players[pid]["stats"] = {
			"steps_walked": 0,
			"red_chaos_hits": 0,
			"damage_dealt": 0,
			"damage_taken": 0,
			"duels_won": 0,
			"minigames_won": 0,
		}
	players_updated.emit()


func set_blood_moon(enabled: bool) -> void:
	if is_blood_moon == enabled:
		return
	is_blood_moon = enabled
	blood_moon_changed.emit(is_blood_moon)


func apply_synced_state(new_players: Dictionary, new_settings: Dictionary) -> void:
	players = new_players.duplicate(true)
	match_settings = new_settings.duplicate(true)
	players_updated.emit()
	settings_updated.emit()


func get_player_color(color_index: int) -> Color:
	return PLAYER_COLORS[clampi(color_index, 0, PLAYER_COLORS.size() - 1)]


func get_player_by_seat(seat_index: int) -> Dictionary:
	for pid in players.keys():
		var p: Dictionary = players[pid]
		if int(p.get("seat_index", -1)) == seat_index:
			return p
	return {}


func get_sorted_players() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for seat in range(MAX_PLAYERS):
		var p := get_player_by_seat(seat)
		if not p.is_empty():
			result.append(p)
	return result


func get_first_free_seat() -> int:
	var used_seats: Dictionary = {}
	for pid in players.keys():
		used_seats[int(players[pid].get("seat_index", -1))] = true
	for seat in range(MAX_PLAYERS):
		if not used_seats.has(seat):
			return seat
	return -1


func is_color_taken(color_index: int, exclude_player_id: int = -1) -> bool:
	for pid in players.keys():
		if int(pid) == exclude_player_id:
			continue
		if int(players[pid].get("color_index", -1)) == color_index:
			return true
	return false


func get_first_free_color(exclude_player_id: int = -1) -> int:
	for idx in range(PLAYER_COLORS.size()):
		if not is_color_taken(idx, exclude_player_id):
			return idx
	return 0


func get_next_available_color(current_color: int, direction: int, exclude_player_id: int = -1) -> int:
	var total := PLAYER_COLORS.size()
	var step := 1 if direction >= 0 else -1
	for offset in range(1, total + 1):
		var candidate := posmod(current_color + step * offset, total)
		if not is_color_taken(candidate, exclude_player_id):
			return candidate
	return current_color


func can_start_match() -> bool:
	if players.size() < 2:
		return false
	for pid in players.keys():
		var p: Dictionary = players[pid]
		if not bool(p.get("is_bot", false)) and not bool(p.get("is_ready", false)):
			return false
	return true
