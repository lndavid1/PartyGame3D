class_name BoardGameManager
extends Node

enum TurnState {
	MATCH_INTRO,
	ROUND_START,
	TURN_START,
	WAITING_ROLL,
	DICE_ROLLING,
	STEP_MOVING,
	CHOOSE_BRANCH,
	QUICK_DRAW_DUEL,
	PASS_CHEST_PROMPT,
	SHOP_PROMPT,
	TILE_EFFECT,
	PLAYER_KO_RESPAWN,
	ROUND_END,
	BONUS_AWARDS,
	PODIUM_RESULT,
}

const BRANCH_ARROW_SCENE := preload("res://assets/models/branch_arrow.glb")
const TROPHY_CUP_SCENE := preload("res://assets/models/trophy_cup.glb")
const COIN_SCENE := preload("res://assets/models/coin.glb")
const CHEST_SPAWN_IDS := [9, 16, 25]

var state: TurnState = TurnState.MATCH_INTRO
var turn_order: Array[int] = []
var turn_cursor: int = 0
var active_player_id: int = -1
var remaining_steps: int = 0
var _duel_used_this_turn: bool = false
var _shop_used_this_turn: bool = false

# External references injected by BoardMapSunnyArchipelago
var map_node: Node3D
var tiles: Array[BoardTile] = []
var pawns_by_id: Dictionary = {} # player_id -> Node3D
var step_labels_by_id: Dictionary = {} # player_id -> Label3D
var chest_node: Node3D
var dice_ctrl: Dice3DController
var cam_rig: BoardCameraRig
var hud: CanvasLayer
var quick_draw_ui: CanvasLayer
var lighting_ctrl: BoardLightingController

# Branch selection state
var _branch_options: Array[int] = []
var _branch_highlight_idx: int = 0
var _branch_arrows: Array[Node3D] = []
var _branch_time: float = 0.0

# Quick-Draw state (Host-authoritative)
var _duel_left_id: int = -1
var _duel_right_id: int = -1
var _duel_fire_ready: bool = false
var _duel_resolved: bool = false
var _duel_token: int = 0

var _rng := RandomNumberGenerator.new()


func setup(refs: Dictionary) -> void:
	map_node = refs["map"]
	tiles = refs["tiles"]
	pawns_by_id = refs["pawns"]
	step_labels_by_id = refs["step_labels"]
	chest_node = refs["chest"]
	dice_ctrl = refs["dice"]
	cam_rig = refs["cam_rig"]
	hud = refs["hud"]
	quick_draw_ui = refs["quick_draw"]
	lighting_ctrl = refs["lighting"]
	_rng.randomize()

	hud.roll_pressed.connect(_on_local_roll_pressed)
	hud.branch_selected.connect(_on_local_branch_selected)
	hud.chest_decision.connect(_on_local_chest_decision)
	hud.shop_action_selected.connect(_on_local_shop_action)
	quick_draw_ui.duel_press_triggered.connect(_on_local_duel_press)
	NetworkManager.player_converted_to_bot.connect(_on_player_converted_to_bot)

	# Build sorted turn order by seat_index
	turn_order.clear()
	for p in GameState.get_sorted_players():
		turn_order.append(int(p["id"]))

	if NetworkManager.is_host():
		_start_match_sequence()


func _process(delta: float) -> void:
	if not _branch_arrows.is_empty():
		_branch_time += delta
		for i in range(_branch_arrows.size()):
			var arr := _branch_arrows[i]
			if is_instance_valid(arr):
				var is_hl := (i == _branch_highlight_idx)
				var base_y := 1.05 if is_hl else 0.78
				arr.position.y = base_y + sin(_branch_time * 5.0 + float(i)) * 0.14
				var s := 1.25 if is_hl else 0.92
				arr.scale = arr.scale.lerp(Vector3(s, s, s), minf(1.0, delta * 10.0))


func handle_input(event: InputEvent, input_blocked: bool) -> void:
	if input_blocked:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if state == TurnState.WAITING_ROLL and event.keycode == KEY_SPACE:
			if _can_local_control_active():
				_on_local_roll_pressed()
				get_viewport().set_input_as_handled()
		elif state == TurnState.CHOOSE_BRANCH and _can_local_control_active():
			if event.keycode == KEY_A or event.keycode == KEY_LEFT:
				_branch_highlight_idx = posmod(_branch_highlight_idx - 1, _branch_options.size())
				_refresh_branch_hud()
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_D or event.keycode == KEY_RIGHT:
				_branch_highlight_idx = posmod(_branch_highlight_idx + 1, _branch_options.size())
				_refresh_branch_hud()
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
				_on_local_branch_selected(_branch_options[_branch_highlight_idx])
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if state == TurnState.CHOOSE_BRANCH and _can_local_control_active() and cam_rig.camera != null:
			_try_click_3d_branch_arrow(event.position)


func _try_click_3d_branch_arrow(screen_pos: Vector2) -> void:
	var best_idx := -1
	var best_px := 75.0
	for i in range(_branch_arrows.size()):
		var arr := _branch_arrows[i]
		if is_instance_valid(arr) and not cam_rig.camera.is_position_behind(arr.global_position):
			var sp := cam_rig.camera.unproject_position(arr.global_position)
			var d := sp.distance_to(screen_pos)
			if d < best_px:
				best_px = d
				best_idx = i
	if best_idx >= 0 and best_idx < _branch_options.size():
		_on_local_branch_selected(_branch_options[best_idx])


func _can_local_control_active() -> bool:
	if active_player_id == -1 or not GameState.players.has(active_player_id):
		return false
	var p: Dictionary = GameState.players[active_player_id]
	if bool(p.get("is_bot", false)):
		return false
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		return true
	return active_player_id == NetworkManager.get_my_peer_id()


# ==============================================================================
# HOST STATE MACHINE FLOW
# ==============================================================================

func _start_match_sequence() -> void:
	state = TurnState.MATCH_INTRO
	GameState.current_round = 1
	GameState.active_chest_tile_id = CHEST_SPAWN_IDS[0]
	_sync_all_state()
	_rpc_show_banner.rpc("ĐẢO NHIỆT ĐỚI NỔI", "Sẵn sàng săn Rương Cúp Vàng! (20 Xu = 1 Cúp)", Color("#FACC15"), 1.8)
	await get_tree().create_timer(2.0).timeout
	_begin_round()


func _begin_round() -> void:
	if not NetworkManager.is_host():
		return
	state = TurnState.ROUND_START
	turn_cursor = 0

	# Decrement Engineer shield cooldown each round
	for pid in GameState.players.keys():
		var cd := int(GameState.players[pid].get("engineer_shield_cooldown", 0))
		if cd > 0:
			GameState.players[pid]["engineer_shield_cooldown"] = cd - 1

	var blood := (GameState.current_round % 4 == 0)
	_rpc_set_round_and_cycle.rpc(GameState.current_round, blood)
	_sync_all_state()

	if blood:
		_rpc_show_banner.rpc(
			"🌙 ĐÊM HUYẾT NGUYỆT — Vòng %d" % GameState.current_round,
			"Ô Xanh bị khóa • Sát thương x1.5 • Đi ngang nhau = Đấu Tay Đôi cướp 5 Xu!",
			Color("#F87171"),
			2.2
		)
		await get_tree().create_timer(2.6).timeout
	else:
		var total_r := int(GameState.match_settings.get("total_rounds", 10))
		_rpc_show_banner.rpc("☀ VÒNG %d / %d" % [GameState.current_round, total_r], "Ban ngày tươi sáng — Ô Xanh thưởng +3 Xu!", Color("#38BDF8"), 1.3)
		await get_tree().create_timer(1.6).timeout

	_begin_next_turn()


func _begin_next_turn() -> void:
	if not NetworkManager.is_host():
		return
	if turn_cursor >= turn_order.size():
		_finish_round()
		return

	active_player_id = turn_order[turn_cursor]
	turn_cursor += 1
	remaining_steps = 0
	_duel_used_this_turn = false
	_shop_used_this_turn = false
	state = TurnState.TURN_START

	# Hook for Phase 4 Item usage before rolling
	await _hook_pre_roll_items()

	state = TurnState.WAITING_ROLL
	_rpc_begin_waiting_roll.rpc(active_player_id)

	var p: Dictionary = GameState.players[active_player_id]
	if bool(p.get("is_bot", false)):
		await get_tree().create_timer(0.65).timeout
		if state == TurnState.WAITING_ROLL and active_player_id == int(p["id"]):
			_host_execute_roll(active_player_id)


func _hook_pre_roll_items() -> void:
	# Reserved hook for Phase 4 tactical items
	await get_tree().process_frame


func _host_execute_roll(pid: int) -> void:
	if state != TurnState.WAITING_ROLL or pid != active_player_id:
		return
	state = TurnState.DICE_ROLLING
	var roll_val := _rng.randi_range(1, 6)
	remaining_steps = roll_val
	_rpc_play_dice_roll.rpc(pid, roll_val)

	await get_tree().create_timer(1.05).timeout

	# Jester Hat Perk (index 3): Rolling a 1 grants +5 consolation coins!
	var p: Dictionary = GameState.players[pid]
	if roll_val == 1 and int(p.get("hat_index", 0)) == 3:
		p["coins"] = int(p["coins"]) + 5
		_sync_all_state()
		_rpc_spawn_coin_burst.rpc(pid, "+5 Xu (Mũ Hề!)")
		_rpc_show_toast.rpc("🃏 Mũ Hề phát huy! %s nhận +5 Xu an ủi!" % str(p["name"]), Color("#FDE047"))
		await get_tree().create_timer(0.8).timeout

	_host_continue_stepping()


func _host_continue_stepping() -> void:
	if not NetworkManager.is_host():
		return
	if remaining_steps <= 0:
		_rpc_set_step_counter.rpc(active_player_id, 0)
		_host_resolve_landing_tile()
		return

	var p: Dictionary = GameState.players[active_player_id]
	var cur_tile := tiles[int(p["tile_id"])]
	var next_ids: Array[int] = []
	for np in cur_tile.next_tiles:
		var nxt := cur_tile.get_node_or_null(np) as BoardTile
		if nxt != null:
			next_ids.append(nxt.tile_id)

	if next_ids.is_empty():
		remaining_steps = 0
		_host_resolve_landing_tile()
		return

	if next_ids.size() > 1:
		state = TurnState.CHOOSE_BRANCH
		_rpc_prompt_branch.rpc(active_player_id, next_ids, GameState.active_chest_tile_id)
		if bool(p.get("is_bot", false)):
			await get_tree().create_timer(0.75).timeout
			if state == TurnState.CHOOSE_BRANCH:
				var bot_choice := BoardBotAI.choose_branch(tiles, next_ids, GameState.active_chest_tile_id, p)
				_host_apply_branch_choice(active_player_id, bot_choice)
		return

	_host_take_single_step(next_ids[0])


func _host_apply_branch_choice(pid: int, chosen_tile_id: int) -> void:
	if state != TurnState.CHOOSE_BRANCH or pid != active_player_id:
		return
	_rpc_clear_branch_prompt.rpc()
	_host_take_single_step(chosen_tile_id)


func _host_take_single_step(next_tile_id: int) -> void:
	state = TurnState.STEP_MOVING
	var p: Dictionary = GameState.players[active_player_id]
	p["tile_id"] = next_tile_id
	remaining_steps -= 1
	p["stats"]["steps_walked"] = int(p["stats"].get("steps_walked", 0)) + 1
	_sync_all_state()

	_rpc_step_pawn.rpc(active_player_id, next_tile_id, remaining_steps)
	await get_tree().create_timer(0.36).timeout

	# 1. Blood Moon Quick-Draw Duel when passing/landing on another player (max 1/turn)
	if GameState.is_blood_moon and not _duel_used_this_turn:
		var opp_id := _find_opponent_on_tile(next_tile_id, active_player_id)
		if opp_id != -1:
			_duel_used_this_turn = true
			await _host_run_quick_draw(active_player_id, opp_id)
			# If active player got KO'd during duel, end their movement!
			if int(GameState.players[active_player_id]["hp"]) <= 0:
				await _host_handle_ko(active_player_id)
				_begin_next_turn()
				return
			if int(GameState.players[opp_id]["hp"]) <= 0:
				await _host_handle_ko(opp_id)

	# 2. Passing active Trophy Chest (does not consume movement stop!)
	if next_tile_id == GameState.active_chest_tile_id:
		var coins := int(GameState.players[active_player_id]["coins"])
		if coins >= 20:
			state = TurnState.PASS_CHEST_PROMPT
			_rpc_prompt_chest.rpc(active_player_id)
			if bool(GameState.players[active_player_id].get("is_bot", false)):
				await get_tree().create_timer(0.7).timeout
				if state == TurnState.PASS_CHEST_PROMPT:
					_host_apply_chest_decision(active_player_id, BoardBotAI.should_buy_chest(GameState.players[active_player_id]))
			return
		else:
			_rpc_floating_text.rpc(active_player_id, "Cần 20 Xu để mở Rương!", Color("#FCA5A5"))
			await get_tree().create_timer(0.55).timeout

	# 3. Passing SHOP tile (optional quick shop visit, max 1/turn)
	if tiles[next_tile_id].tile_type == "SHOP" and not _shop_used_this_turn:
		_shop_used_this_turn = true
		state = TurnState.SHOP_PROMPT
		_rpc_prompt_shop.rpc(active_player_id)
		if bool(GameState.players[active_player_id].get("is_bot", false)):
			await get_tree().create_timer(0.7).timeout
			if state == TurnState.SHOP_PROMPT:
				var act := BoardBotAI.choose_shop_action(tiles, GameState.players[active_player_id], GameState.active_chest_tile_id)
				_host_apply_shop_action(active_player_id, act)
		return

	_host_continue_stepping()


func _host_apply_chest_decision(pid: int, buy: bool) -> void:
	if state != TurnState.PASS_CHEST_PROMPT or pid != active_player_id:
		return
	_rpc_hide_chest_prompt.rpc()

	var p: Dictionary = GameState.players[pid]
	if buy and int(p["coins"]) >= 20:
		p["coins"] = int(p["coins"]) - 20
		p["trophies"] = int(p["trophies"]) + 1
		var old_chest_id := GameState.active_chest_tile_id
		var candidates: Array[int] = []
		for cid in CHEST_SPAWN_IDS:
			if cid != old_chest_id:
				candidates.append(cid)
		var new_chest_id: int = candidates[_rng.randi_range(0, candidates.size() - 1)]
		GameState.active_chest_tile_id = new_chest_id
		_sync_all_state()

		_rpc_play_chest_opened.rpc(pid, old_chest_id, new_chest_id)
		await get_tree().create_timer(3.2).timeout

	_host_continue_stepping()


func _host_apply_shop_action(pid: int, action_id: String) -> void:
	if state != TurnState.SHOP_PROMPT or pid != active_player_id:
		return
	_rpc_hide_shop_prompt.rpc()
	var p: Dictionary = GameState.players[pid]

	if action_id == "heal" and int(p["coins"]) >= 5:
		p["coins"] = int(p["coins"]) - 5
		var max_hp := int(p.get("max_hp", 30))
		p["hp"] = mini(max_hp, int(p["hp"]) + 12)
		_sync_all_state()
		_rpc_floating_text.rpc(pid, "+12 HP!", Color("#4ADE80"))
		_rpc_show_toast.rpc("🧪 %s mua Bình Hồi Máu (+12 HP)!" % str(p["name"]), Color("#4ADE80"))
		await get_tree().create_timer(0.65).timeout
	elif action_id == "speed_dice" and int(p["coins"]) >= 8:
		p["coins"] = int(p["coins"]) - 8
		remaining_steps += 3
		_sync_all_state()
		_rpc_set_step_counter.rpc(pid, remaining_steps)
		_rpc_floating_text.rpc(pid, "+3 Bước!", Color("#38BDF8"))
		_rpc_show_toast.rpc("⚡ %s mua Xúc Xắc Tốc Hành (+3 bước)!" % str(p["name"]), Color("#38BDF8"))
		await get_tree().create_timer(0.65).timeout

	_host_continue_stepping()


# ==============================================================================
# TILE LANDING EFFECTS & KO RESPAWN
# ==============================================================================

func _host_resolve_landing_tile() -> void:
	state = TurnState.TILE_EFFECT
	var p: Dictionary = GameState.players[active_player_id]
	var tile := tiles[int(p["tile_id"])]
	var dmg_blood := 8 if GameState.is_blood_moon else 5

	match tile.tile_type:
		"BLUE":
			if GameState.is_blood_moon:
				_rpc_floating_text.rpc(active_player_id, "Huyết Nguyệt khóa Ô Xanh!", Color("#C084FC"))
				_rpc_show_toast.rpc("🌙 Ô Xanh bị Huyết Nguyệt phong ấn (0 Xu).", Color("#C084FC"))
			else:
				p["coins"] = int(p["coins"]) + 3
				_sync_all_state()
				_rpc_spawn_coin_burst.rpc(active_player_id, "+3 Xu")
			await get_tree().create_timer(0.85).timeout

		"RED":
			p["stats"]["red_chaos_hits"] = int(p["stats"].get("red_chaos_hits", 0)) + 1
			if _rng.randf() < 0.5:
				var lost := mini(3, int(p["coins"]))
				p["coins"] = int(p["coins"]) - lost
				_sync_all_state()
				_rpc_floating_text.rpc(active_player_id, "-%d Xu" % lost, Color("#FCA5A5"))
				_rpc_show_toast.rpc("💥 Ô Đỏ! %s bị rơi mất %d Xu!" % [str(p["name"]), lost], Color("#F87171"))
			else:
				p["hp"] = int(p["hp"]) - dmg_blood
				p["stats"]["damage_taken"] = int(p["stats"].get("damage_taken", 0)) + dmg_blood
				_sync_all_state()
				_rpc_damage_feedback.rpc(active_player_id, dmg_blood)
				_rpc_show_toast.rpc("🔥 Ô Đỏ! %s mất %d HP!" % [str(p["name"]), dmg_blood], Color("#F87171"))
			await get_tree().create_timer(0.9).timeout

		"CHAOS":
			p["stats"]["red_chaos_hits"] = int(p["stats"].get("red_chaos_hits", 0)) + 1
			var evt := _rng.randi_range(0, 2)
			if evt == 0:
				p["coins"] = int(p["coins"]) + 5
				_sync_all_state()
				_rpc_spawn_coin_burst.rpc(active_player_id, "+5 Xu!")
				_rpc_show_toast.rpc("✨ Mưa Xu Nhiệt Đới! %s nhận +5 Xu!" % str(p["name"]), Color("#FACC15"))
				await get_tree().create_timer(0.9).timeout
			elif evt == 1:
				# Lốc Xoáy Đẩy Lùi 2 ô (Check Engineer Hat index 2!)
				if int(p.get("hat_index", 0)) == 2 and int(p.get("engineer_shield_cooldown", 0)) == 0:
					p["engineer_shield_cooldown"] = 3
					_sync_all_state()
					_rpc_floating_text.rpc(active_player_id, "🛡 Mũ Công Binh chặn đẩy lùi!", Color("#38BDF8"))
					_rpc_show_toast.rpc("🛡 Mũ Công Binh của %s kích hoạt khiên chặn Lốc Xoáy!" % str(p["name"]), Color("#38BDF8"))
					await get_tree().create_timer(1.0).timeout
				else:
					_rpc_show_toast.rpc("🌪 Lốc Xoáy! %s bị thổi lùi 2 ô!" % str(p["name"]), Color("#FB923C"))
					for _step in range(2):
						var prev_id := BoardBotAI.find_prev_tile_id(tiles, int(p["tile_id"]))
						p["tile_id"] = prev_id
						_sync_all_state()
						_rpc_step_pawn.rpc(active_player_id, prev_id, 0)
						await get_tree().create_timer(0.38).timeout
			else:
				# Sóng Xung Kích Đảo (radius <= 2 tiles)
				_rpc_show_toast.rpc("⚡ Sóng Xung Kích Đảo! Gây -%d HP trong bán kính 2 ô!" % dmg_blood, Color("#F87171"))
				var origin_id := int(p["tile_id"])
				for other_id in GameState.players.keys():
					var op: Dictionary = GameState.players[other_id]
					var dist_a := BoardBotAI.bfs_distance(tiles, origin_id, int(op["tile_id"]))
					var dist_b := BoardBotAI.bfs_distance(tiles, int(op["tile_id"]), origin_id)
					if mini(dist_a, dist_b) <= 2:
						op["hp"] = int(op["hp"]) - dmg_blood
						op["stats"]["damage_taken"] = int(op["stats"].get("damage_taken", 0)) + dmg_blood
						if int(other_id) != active_player_id:
							p["stats"]["damage_dealt"] = int(p["stats"].get("damage_dealt", 0)) + dmg_blood
						_rpc_damage_feedback.rpc(int(other_id), dmg_blood)
				_sync_all_state()
				await get_tree().create_timer(1.0).timeout

		"ITEM":
			if _rng.randf() < 0.55:
				p["coins"] = int(p["coins"]) + 4
				_sync_all_state()
				_rpc_spawn_coin_burst.rpc(active_player_id, "+4 Xu (Quà!)")
				_rpc_show_toast.rpc("🎁 Hộp Quà Bí Ẩn (Phase 4): %s nhận +4 Xu!" % str(p["name"]), Color("#C084FC"))
			else:
				var max_hp := int(p.get("max_hp", 30))
				p["hp"] = mini(max_hp, int(p["hp"]) + 6)
				_sync_all_state()
				_rpc_floating_text.rpc(active_player_id, "+6 HP (Quà!)", Color("#4ADE80"))
				_rpc_show_toast.rpc("🎁 Hộp Quà Bí Ẩn (Phase 4): %s hồi +6 HP!" % str(p["name"]), Color("#4ADE80"))
			await get_tree().create_timer(0.9).timeout

		_:
			await get_tree().create_timer(0.45).timeout

	# Check KO for ALL players (in case Shockwave KO'd someone)
	for pid in turn_order:
		if GameState.players.has(pid) and int(GameState.players[pid]["hp"]) <= 0:
			await _host_handle_ko(pid)

	_begin_next_turn()


func _host_handle_ko(pid: int) -> void:
	state = TurnState.PLAYER_KO_RESPAWN
	var p: Dictionary = GameState.players[pid]
	var dropped := mini(5, int(p["coins"]))
	p["coins"] = int(p["coins"]) - dropped
	p["hp"] = int(p.get("max_hp", 30))
	p["tile_id"] = 0
	_sync_all_state()
	_rpc_play_ko_respawn.rpc(pid, dropped)
	await get_tree().create_timer(1.35).timeout


# ==============================================================================
# BLOOD MOON QUICK-DRAW DUEL (HOST-AUTHORITATIVE)
# ==============================================================================

func _find_opponent_on_tile(tile_id: int, mover_id: int) -> int:
	for pid in GameState.players.keys():
		if int(pid) == mover_id:
			continue
		if int(GameState.players[pid].get("tile_id", -1)) == tile_id:
			return int(pid)
	return -1


func _host_run_quick_draw(left_id: int, right_id: int) -> void:
	state = TurnState.QUICK_DRAW_DUEL
	_duel_left_id = left_id
	_duel_right_id = right_id
	_duel_fire_ready = false
	_duel_resolved = false
	_duel_token += 1
	var my_token := _duel_token

	_rpc_start_quick_draw.rpc(left_id, right_id)

	var wait_time := _rng.randf_range(1.6, 3.2)
	var elapsed := 0.0
	while elapsed < wait_time and not _duel_resolved and _duel_token == my_token:
		await get_tree().create_timer(0.05).timeout
		elapsed += 0.05
		# Small 5% chance a Bot false-starts for comedic tension!
		if elapsed > 0.7 and elapsed < 0.76:
			for bid in [left_id, right_id]:
				if bool(GameState.players[bid].get("is_bot", false)) and _rng.randf() < 0.05:
					_host_process_duel_press(bid)
					break

	if not _duel_resolved and _duel_token == my_token:
		_duel_fire_ready = true
		_rpc_quick_draw_fire.rpc()
		# Schedule Bot reaction times (0.28s - 0.52s)
		for bid in [left_id, right_id]:
			if bool(GameState.players[bid].get("is_bot", false)):
				_schedule_bot_duel_press(bid, my_token, _rng.randf_range(0.28, 0.52))

	# Wait until resolved (safety timeout 6s)
	var timeout := 0.0
	while not _duel_resolved and _duel_token == my_token and timeout < 6.0:
		await get_tree().create_timer(0.05).timeout
		timeout += 0.05

	if not _duel_resolved and _duel_token == my_token:
		_host_finish_duel(left_id, right_id, false)

	await get_tree().create_timer(1.85).timeout
	_rpc_close_quick_draw.rpc()


func _schedule_bot_duel_press(bot_id: int, token: int, delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	if _duel_token == token and not _duel_resolved and state == TurnState.QUICK_DRAW_DUEL:
		_host_process_duel_press(bot_id)


func _host_process_duel_press(presser_id: int) -> void:
	if state != TurnState.QUICK_DRAW_DUEL or _duel_resolved:
		return
	if presser_id != _duel_left_id and presser_id != _duel_right_id:
		return
	var other_id := _duel_right_id if presser_id == _duel_left_id else _duel_left_id
	if not _duel_fire_ready:
		# False start -> presser loses immediately!
		_host_finish_duel(other_id, presser_id, true)
	else:
		_host_finish_duel(presser_id, other_id, false)


func _host_finish_duel(winner_id: int, loser_id: int, was_false_start: bool) -> void:
	if _duel_resolved:
		return
	_duel_resolved = true

	var w: Dictionary = GameState.players[winner_id]
	var l: Dictionary = GameState.players[loser_id]
	var stolen := mini(5, int(l["coins"]))
	l["coins"] = int(l["coins"]) - stolen
	w["coins"] = int(w["coins"]) + stolen
	l["hp"] = int(l["hp"]) - 3
	l["stats"]["damage_taken"] = int(l["stats"].get("damage_taken", 0)) + 3
	w["stats"]["damage_dealt"] = int(w["stats"].get("damage_dealt", 0)) + 3
	w["stats"]["duels_won"] = int(w["stats"].get("duels_won", 0)) + 1

	var pirate_bonus_msg := ""
	# Pirate Hat Perk (index 0): +2 bonus coins when stealing!
	if int(w.get("hat_index", 0)) == 0:
		w["coins"] = int(w["coins"]) + 2
		pirate_bonus_msg = " • 🏴‍☠️ Mũ Hải Tặc cướp thêm +2 Xu!"

	_sync_all_state()
	var reason := "PHẠM QUY (Bấm sớm)! " if was_false_start else ""
	var msg := "%s%s THẮNG! Cướp %d Xu & gây -3 HP cho %s%s" % [
		reason, str(w["name"]), stolen, str(l["name"]), pirate_bonus_msg
	]
	_rpc_quick_draw_result.rpc(winner_id, loser_id, msg)


# ==============================================================================
# ROUND END, HOOK FOR PHASE 5 MINIGAMES & BONUS TROPHIES -> PODIUM
# ==============================================================================

func _finish_round() -> void:
	state = TurnState.ROUND_END
	await on_round_finished()

	GameState.current_round += 1
	var total_rounds := int(GameState.match_settings.get("total_rounds", 10))
	if GameState.current_round > total_rounds:
		_host_finalize_match_and_go_podium()
	else:
		_begin_round()


func on_round_finished() -> void:
	# Reserved hook for Phase 5 Minigames after every round
	await get_tree().create_timer(0.6).timeout


func _host_finalize_match_and_go_podium() -> void:
	state = TurnState.BONUS_AWARDS
	var all_players := GameState.get_sorted_players()

	# 1. Cúp Chiến Thần Bứt Phá (Most duels won, fallback most steps walked)
	var best_breaker_id := int(all_players[0]["id"])
	var best_breaker_score := -1
	var best_breaker_desc := ""
	for p in all_players:
		var st: Dictionary = p.get("stats", {})
		var score := int(st.get("duels_won", 0)) * 100 + int(st.get("steps_walked", 0))
		if score > best_breaker_score:
			best_breaker_score = score
			best_breaker_id = int(p["id"])
			best_breaker_desc = "%d bước đi, %d trận thắng Đấu Tay Đôi" % [
				int(st.get("steps_walked", 0)), int(st.get("duels_won", 0))
			]

	# 2. Cúp Thánh Đen Đủi (Most red/chaos hits + damage taken)
	var best_unlucky_id := int(all_players[0]["id"])
	var best_unlucky_score := -1
	var best_unlucky_desc := ""
	for p in all_players:
		var st: Dictionary = p.get("stats", {})
		var score := int(st.get("red_chaos_hits", 0)) * 10 + int(st.get("damage_taken", 0))
		if score > best_unlucky_score:
			best_unlucky_score = score
			best_unlucky_id = int(p["id"])
			best_unlucky_desc = "%d lần Ô Đỏ/Chaos, chịu %d sát thương" % [
				int(st.get("red_chaos_hits", 0)), int(st.get("damage_taken", 0))
			]

	var awards_data: Array = [
		{
			"title": "Cúp Chiến Thần Bứt Phá",
			"winner_id": best_breaker_id,
			"winner_name": str(GameState.players[best_breaker_id]["name"]),
			"detail": best_breaker_desc,
		},
		{
			"title": "Cúp Thánh Đen Đủi",
			"winner_id": best_unlucky_id,
			"winner_name": str(GameState.players[best_unlucky_id]["name"]),
			"detail": best_unlucky_desc,
		},
	]

	# Apply +1 bonus trophy for final ranking computation (PodiumAwards reveals them dramatically!)
	var final_list: Array = []
	for p in all_players:
		var copy_p: Dictionary = p.duplicate(true)
		var bonus := 0
		if int(copy_p["id"]) == best_breaker_id:
			bonus += 1
		if int(copy_p["id"]) == best_unlucky_id:
			bonus += 1
		copy_p["final_trophies"] = int(copy_p["trophies"]) + bonus
		final_list.append(copy_p)

	final_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["final_trophies"]) != int(b["final_trophies"]):
			return int(a["final_trophies"]) > int(b["final_trophies"])
		if int(a["coins"]) != int(b["coins"]):
			return int(a["coins"]) > int(b["coins"])
		return int(a["hp"]) > int(b["hp"])
	)

	state = TurnState.PODIUM_RESULT
	_rpc_show_banner.rpc("🏁 KẾT THÚC TRẬN ĐẤU!", "Chuyển sang Sân Khấu Trao Giải 3D...", Color("#FACC15"), 1.6)
	await get_tree().create_timer(1.8).timeout
	NetworkManager.host_load_podium(awards_data, final_list)


# ==============================================================================
# MID-MATCH DISCONNECT -> BOT AI TAKEOVER HANDLER
# ==============================================================================

func _on_player_converted_to_bot(pid: int) -> void:
	if not NetworkManager.is_host():
		return
	_rpc_show_toast.rpc("🤖 %s bị rớt mạng — Bot AI đã tiếp quản tự động!" % str(GameState.players[pid]["name"]), Color("#93C5FD"))
	if state == TurnState.WAITING_ROLL and active_player_id == pid:
		await get_tree().create_timer(0.6).timeout
		if state == TurnState.WAITING_ROLL and active_player_id == pid:
			_host_execute_roll(pid)
	elif state == TurnState.CHOOSE_BRANCH and active_player_id == pid:
		var choice := BoardBotAI.choose_branch(tiles, _branch_options, GameState.active_chest_tile_id, GameState.players[pid])
		_host_apply_branch_choice(pid, choice)
	elif state == TurnState.PASS_CHEST_PROMPT and active_player_id == pid:
		_host_apply_chest_decision(pid, BoardBotAI.should_buy_chest(GameState.players[pid]))
	elif state == TurnState.SHOP_PROMPT and active_player_id == pid:
		var act := BoardBotAI.choose_shop_action(tiles, GameState.players[pid], GameState.active_chest_tile_id)
		_host_apply_shop_action(pid, act)
	elif state == TurnState.QUICK_DRAW_DUEL and (pid == _duel_left_id or pid == _duel_right_id) and _duel_fire_ready:
		_schedule_bot_duel_press(pid, _duel_token, 0.35)


# ==============================================================================
# CLIENT -> HOST INPUT REQUESTS
# ==============================================================================

func _on_local_roll_pressed() -> void:
	if not _can_local_control_active():
		return
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		_host_execute_roll(active_player_id)
	else:
		rpc_request_roll_dice.rpc_id(1)


func _on_local_branch_selected(tile_id: int) -> void:
	if not _can_local_control_active():
		return
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		_host_apply_branch_choice(active_player_id, tile_id)
	else:
		rpc_request_choose_branch.rpc_id(1, tile_id)


func _on_local_chest_decision(buy: bool) -> void:
	if not _can_local_control_active():
		return
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		_host_apply_chest_decision(active_player_id, buy)
	else:
		rpc_request_buy_chest.rpc_id(1, buy)


func _on_local_shop_action(action_id: String) -> void:
	if not _can_local_control_active():
		return
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		_host_apply_shop_action(active_player_id, action_id)
	else:
		rpc_request_shop_action.rpc_id(1, action_id)


func _on_local_duel_press(pid: int) -> void:
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		_host_process_duel_press(pid)
	else:
		rpc_request_quick_draw_press.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func rpc_request_roll_dice() -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_host_execute_roll(sender_id)


@rpc("any_peer", "call_local", "reliable")
func rpc_request_choose_branch(tile_id: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_host_apply_branch_choice(sender_id, tile_id)


@rpc("any_peer", "call_local", "reliable")
func rpc_request_buy_chest(buy: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_host_apply_chest_decision(sender_id, buy)


@rpc("any_peer", "call_local", "reliable")
func rpc_request_shop_action(action_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_host_apply_shop_action(sender_id, action_id)


@rpc("any_peer", "call_local", "reliable")
func rpc_request_quick_draw_press() -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_host_process_duel_press(sender_id)


# ==============================================================================
# HOST -> ALL CLIENTS VISUAL & STATE RPCS
# ==============================================================================

func _sync_all_state() -> void:
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		_rpc_sync_board_state(GameState.players, GameState.current_round, GameState.is_blood_moon, GameState.active_chest_tile_id)
	else:
		_rpc_sync_board_state.rpc(GameState.players, GameState.current_round, GameState.is_blood_moon, GameState.active_chest_tile_id)


@rpc("authority", "call_local", "reliable")
func _rpc_sync_board_state(players_dict: Dictionary, round_num: int, blood_moon: bool, chest_id: int) -> void:
	GameState.players = players_dict.duplicate(true)
	GameState.current_round = round_num
	GameState.active_chest_tile_id = chest_id
	GameState.set_blood_moon(blood_moon)
	hud.refresh_players(active_player_id)
	hud.refresh_round_status(round_num, int(GameState.match_settings.get("total_rounds", 10)), blood_moon)


@rpc("authority", "call_local", "reliable")
func _rpc_set_round_and_cycle(round_num: int, blood_moon: bool) -> void:
	GameState.current_round = round_num
	GameState.set_blood_moon(blood_moon)
	hud.refresh_round_status(round_num, int(GameState.match_settings.get("total_rounds", 10)), blood_moon)


@rpc("authority", "call_local", "reliable")
func _rpc_show_banner(title_txt: String, sub_txt: String, col: Color, dur: float) -> void:
	hud.show_banner(title_txt, sub_txt, col, dur)


@rpc("authority", "call_local", "reliable")
func _rpc_show_toast(msg: String, col: Color) -> void:
	hud.show_toast(msg, col)


@rpc("authority", "call_local", "reliable")
func _rpc_begin_waiting_roll(pid: int) -> void:
	active_player_id = pid
	state = TurnState.WAITING_ROLL
	hud.refresh_players(active_player_id)
	var pawn: Node3D = pawns_by_id.get(pid)
	if pawn != null:
		cam_rig.focus_on(pawn.global_position, 10.5, -0.68)
		dice_ctrl.show_idle_above(pawn.global_position)
	var p: Dictionary = GameState.players[pid]
	var can_roll := _can_local_control_active()
	var hint := "Lượt của bạn (%s)! Bấm [SPACE] để tung xúc xắc!" % str(p["name"]) if can_roll else "Đang tới lượt: %s..." % str(p["name"])
	hud.set_roll_controls(can_roll, hint)


@rpc("authority", "call_local", "reliable")
func _rpc_play_dice_roll(pid: int, result: int) -> void:
	state = TurnState.DICE_ROLLING
	hud.set_roll_controls(false, "%s tung được %d!" % [str(GameState.players[pid]["name"]), result])
	var pawn: Node3D = pawns_by_id.get(pid)
	if pawn != null:
		cam_rig.focus_on(pawn.global_position + Vector3(0, 1.0, 0), 8.2, -0.52)
		# Pawn jumps up to bonk the dice!
		var base_y := pawn.position.y
		var tw := create_tween()
		tw.tween_property(pawn, "scale", Vector3(1.18, 0.78, 1.18), 0.08)
		tw.tween_property(pawn, "scale", Vector3(0.88, 1.20, 0.88), 0.12)
		tw.parallel().tween_property(pawn, "position:y", base_y + 0.95, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(pawn, "position:y", base_y, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(pawn, "scale", Vector3.ONE, 0.14)
	dice_ctrl.roll_to_result(result, cam_rig.get_current_yaw())
	await get_tree().create_timer(0.95).timeout
	dice_ctrl.hide_dice()
	_rpc_set_step_counter(pid, result)


@rpc("authority", "call_local", "reliable")
func _rpc_set_step_counter(pid: int, steps_left: int) -> void:
	var lbl: Label3D = step_labels_by_id.get(pid)
	if lbl != null:
		lbl.visible = steps_left > 0
		lbl.text = str(steps_left)


@rpc("authority", "call_local", "reliable")
func _rpc_step_pawn(pid: int, target_tile_id: int, steps_left: int) -> void:
	state = TurnState.STEP_MOVING
	var pawn: Node3D = pawns_by_id.get(pid)
	if pawn == null:
		return
	var seat := int(GameState.players[pid].get("seat_index", 0))
	var dest := tiles[target_tile_id].get_stand_position(seat)
	var start_pos := pawn.global_position

	# Face travel direction
	var dir := Vector3(dest.x - start_pos.x, 0.0, dest.z - start_pos.z)
	if dir.length_squared() > 0.01:
		pawn.rotation.y = atan2(-dir.x, -dir.z)

	var tw := create_tween()
	tw.tween_method(func(t: float):
		var p_pos := start_pos.lerp(dest, t)
		p_pos.y += sin(t * PI) * 0.85
		pawn.global_position = p_pos
	, 0.0, 1.0, 0.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(pawn, "scale", Vector3(1.16, 0.82, 1.16), 0.05)
	tw.tween_property(pawn, "scale", Vector3.ONE, 0.08)

	cam_rig.focus_on(dest, 11.2, -0.72)
	_rpc_set_step_counter(pid, steps_left)


@rpc("authority", "call_local", "reliable")
func _rpc_prompt_branch(pid: int, option_ids: Array, chest_id: int) -> void:
	state = TurnState.CHOOSE_BRANCH
	_branch_options.clear()
	for oid in option_ids:
		_branch_options.append(int(oid))
	_branch_highlight_idx = 0
	_spawn_3d_branch_arrows(pid)
	if _can_local_control_active():
		_refresh_branch_hud()
	else:
		hud.show_toast("%s đang chọn ngã rẽ..." % str(GameState.players[pid]["name"]), Color("#93C5FD"))


func _spawn_3d_branch_arrows(pid: int) -> void:
	_clear_branch_arrows()
	var cur_pos := tiles[int(GameState.players[pid]["tile_id"])].global_position
	for oid in _branch_options:
		var target_pos := tiles[oid].global_position
		var arrow: Node3D = BRANCH_ARROW_SCENE.instantiate()
		var mid := cur_pos.lerp(target_pos, 0.55)
		arrow.position = Vector3(mid.x, 0.9, mid.z)
		var dir := Vector3(target_pos.x - cur_pos.x, 0.0, target_pos.z - cur_pos.z)
		if dir.length_squared() > 0.01:
			arrow.rotation.y = atan2(-dir.x, -dir.z)
		map_node.add_child(arrow)
		_branch_arrows.append(arrow)


func _refresh_branch_hud() -> void:
	var infos: Array[Dictionary] = []
	for oid in _branch_options:
		var t := tiles[oid]
		var lbl := "🔥 Nhánh Tắt (Nguy hiểm)" if t.is_shortcut_branch else "☀ Đường Chính (An toàn)"
		var dist := BoardBotAI.bfs_distance(tiles, oid, GameState.active_chest_tile_id)
		infos.append({"tile_id": oid, "label": lbl, "dist": dist})
	hud.show_branch_prompt(infos, _branch_highlight_idx)


func _clear_branch_arrows() -> void:
	for a in _branch_arrows:
		if is_instance_valid(a):
			a.queue_free()
	_branch_arrows.clear()


@rpc("authority", "call_local", "reliable")
func _rpc_clear_branch_prompt() -> void:
	_clear_branch_arrows()
	hud.hide_branch_prompt()


@rpc("authority", "call_local", "reliable")
func _rpc_prompt_chest(pid: int) -> void:
	state = TurnState.PASS_CHEST_PROMPT
	if _can_local_control_active():
		var p: Dictionary = GameState.players[pid]
		hud.show_chest_prompt(str(p["name"]), int(p["coins"]))


@rpc("authority", "call_local", "reliable")
func _rpc_hide_chest_prompt() -> void:
	hud.hide_chest_prompt()


@rpc("authority", "call_local", "reliable")
func _rpc_play_chest_opened(pid: int, old_tile_id: int, new_tile_id: int) -> void:
	hud.hide_chest_prompt()
	var old_pos := tiles[old_tile_id].global_position
	cam_rig.focus_on(old_pos + Vector3(0, 1.0, 0), 7.5, -0.45)
	hud.show_toast("🏆 %s MỞ RƯƠNG THÀNH CÔNG! +1 CÚP VÀNG!" % str(GameState.players[pid]["name"]), Color("#FACC15"))
	hud.show_floating_text(cam_rig.camera, old_pos + Vector3(0, 2.0, 0), "+1 CÚP VÀNG!", Color("#FACC15"))

	# Open ChestLid + rise Trophy Cup
	var lid := chest_node.find_child("ChestLid", true, false) as Node3D
	if lid != null:
		var tw_lid := create_tween()
		tw_lid.tween_property(lid, "rotation_degrees:x", -72.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var cup: Node3D = TROPHY_CUP_SCENE.instantiate()
	cup.position = old_pos + Vector3(0.0, 0.85, 0.0)
	map_node.add_child(cup)
	var tw_cup := create_tween()
	tw_cup.set_parallel(true)
	tw_cup.tween_property(cup, "position:y", old_pos.y + 2.8, 1.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_cup.tween_property(cup, "rotation_degrees:y", 540.0, 1.35)
	await get_tree().create_timer(1.5).timeout
	cup.queue_free()

	# Shrink chest & relocate to new CHEST_SPAWN tile
	var tw_hide := create_tween()
	tw_hide.tween_property(chest_node, "scale", Vector3(0.05, 0.05, 0.05), 0.25)
	await tw_hide.finished
	if lid != null:
		lid.rotation_degrees.x = 0.0

	var new_pos := tiles[new_tile_id].global_position
	chest_node.position = new_pos + Vector3(0.0, 0.45, 0.0)
	cam_rig.focus_on(new_pos, 10.5, -0.65)
	var tw_show := create_tween()
	tw_show.tween_property(chest_node, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	hud.show_toast("📍 Rương Cúp mới đã xuất hiện ở vị trí khác!", Color("#38BDF8"))


@rpc("authority", "call_local", "reliable")
func _rpc_prompt_shop(pid: int) -> void:
	state = TurnState.SHOP_PROMPT
	if _can_local_control_active():
		var p: Dictionary = GameState.players[pid]
		hud.show_shop_prompt(int(p["coins"]), int(p["hp"]), int(p.get("max_hp", 30)))


@rpc("authority", "call_local", "reliable")
func _rpc_hide_shop_prompt() -> void:
	hud.hide_shop_prompt()


@rpc("authority", "call_local", "reliable")
func _rpc_spawn_coin_burst(pid: int, label_text: String) -> void:
	var pawn: Node3D = pawns_by_id.get(pid)
	if pawn == null:
		return
	hud.show_floating_text(cam_rig.camera, pawn.global_position + Vector3(0, 1.8, 0), label_text, Color("#FACC15"))
	var coin: Node3D = COIN_SCENE.instantiate()
	coin.position = pawn.global_position + Vector3(0.0, 1.2, 0.0)
	map_node.add_child(coin)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(coin, "position:y", coin.position.y + 1.4, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(coin, "rotation_degrees:y", 720.0, 0.65)
	tw.chain().tween_callback(coin.queue_free)


@rpc("authority", "call_local", "reliable")
func _rpc_floating_text(pid: int, text: String, color: Color) -> void:
	var pawn: Node3D = pawns_by_id.get(pid)
	if pawn != null:
		hud.show_floating_text(cam_rig.camera, pawn.global_position + Vector3(0, 1.8, 0), text, color)


@rpc("authority", "call_local", "reliable")
func _rpc_damage_feedback(pid: int, dmg: int) -> void:
	cam_rig.add_shake(0.65)
	var pawn: Node3D = pawns_by_id.get(pid)
	if pawn != null:
		hud.show_floating_text(cam_rig.camera, pawn.global_position + Vector3(0, 1.8, 0), "-%d HP!" % dmg, Color("#F87171"))
		var tw := create_tween()
		tw.tween_property(pawn, "scale", Vector3(1.25, 0.72, 1.25), 0.08)
		tw.tween_property(pawn, "scale", Vector3.ONE, 0.16)


@rpc("authority", "call_local", "reliable")
func _rpc_play_ko_respawn(pid: int, dropped_coins: int) -> void:
	cam_rig.add_shake(0.95)
	var pawn: Node3D = pawns_by_id.get(pid)
	var p: Dictionary = GameState.players[pid]
	hud.show_toast("💀 %s BAY MÀU! Rơi %d Xu và hồi sinh tại ô Xuất Phát!" % [str(p["name"]), dropped_coins], Color("#F87171"))
	if pawn != null:
		var start_y := pawn.position.y
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(pawn, "position:y", start_y + 2.2, 0.45)
		tw.tween_property(pawn, "rotation_degrees:z", 360.0, 0.45)
		await tw.finished
		pawn.rotation_degrees.z = 0.0
		var seat := int(p.get("seat_index", 0))
		pawn.global_position = tiles[0].get_stand_position(seat)
		cam_rig.focus_on(pawn.global_position, 11.0, -0.70)


@rpc("authority", "call_local", "reliable")
func _rpc_start_quick_draw(left_id: int, right_id: int) -> void:
	state = TurnState.QUICK_DRAW_DUEL
	var lp: Node3D = pawns_by_id.get(left_id)
	var rp: Node3D = pawns_by_id.get(right_id)
	if lp != null and rp != null:
		var mid := lp.global_position.lerp(rp.global_position, 0.5)
		cam_rig.focus_on(mid + Vector3(0, 0.8, 0), 6.8, -0.38)
	quick_draw_ui.start_duel_ui(GameState.players[left_id], GameState.players[right_id])


@rpc("authority", "call_local", "reliable")
func _rpc_quick_draw_fire() -> void:
	quick_draw_ui.show_fire_signal()


@rpc("authority", "call_local", "reliable")
func _rpc_quick_draw_result(_winner_id: int, loser_id: int, msg: String) -> void:
	cam_rig.add_shake(0.75)
	quick_draw_ui.show_result(msg)
	var lp: Node3D = pawns_by_id.get(loser_id)
	if lp != null:
		hud.show_floating_text(cam_rig.camera, lp.global_position + Vector3(0, 1.9, 0), "-3 HP!", Color("#F87171"))


@rpc("authority", "call_local", "reliable")
func _rpc_close_quick_draw() -> void:
	quick_draw_ui.close_duel_ui()
