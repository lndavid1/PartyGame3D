class_name BoardBotAI
extends RefCounted


static func bfs_distance(tiles: Array[BoardTile], start_id: int, goal_id: int) -> int:
	if start_id == goal_id:
		return 0
	if start_id < 0 or start_id >= tiles.size():
		return 999
	var visited: Dictionary = {start_id: 0}
	var queue: Array[int] = [start_id]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var dist := int(visited[cur])
		var tile := tiles[cur]
		for np in tile.next_tiles:
			var nxt := tile.get_node_or_null(np) as BoardTile
			if nxt == null:
				continue
			if nxt.tile_id == goal_id:
				return dist + 1
			if not visited.has(nxt.tile_id):
				visited[nxt.tile_id] = dist + 1
				queue.append(nxt.tile_id)
	return 999


static func find_prev_tile_id(tiles: Array[BoardTile], current_id: int) -> int:
	# Prefer main loop predecessor when pushing backward
	var fallback := current_id
	for t in tiles:
		for np in t.next_tiles:
			var nxt := t.get_node_or_null(np) as BoardTile
			if nxt != null and nxt.tile_id == current_id:
				if not t.is_shortcut_branch:
					return t.tile_id
				fallback = t.tile_id
	return fallback


static func choose_branch(tiles: Array[BoardTile], option_ids: Array[int], chest_tile_id: int, player: Dictionary) -> int:
	if option_ids.is_empty():
		return 0
	if option_ids.size() == 1:
		return option_ids[0]

	var coins := int(player.get("coins", 0))
	var hp := int(player.get("hp", 30))

	# If enough or nearly enough coins for chest (>= 14) and healthy, pick shortest path to chest!
	if coins >= 14 and hp > 12:
		var best_id := option_ids[0]
		var best_dist := 999
		for oid in option_ids:
			var d := bfs_distance(tiles, oid, chest_tile_id)
			if d < best_dist:
				best_dist = d
				best_id = oid
		return best_id

	# Low coins or low HP -> evaluate safety over the next 4 tiles on each branch
	var safest_id := option_ids[0]
	var best_score := -999
	for oid in option_ids:
		var score := _evaluate_branch_safety(tiles, oid, 4)
		if score > best_score:
			best_score = score
			safest_id = oid
	return safest_id


static func _evaluate_branch_safety(tiles: Array[BoardTile], start_id: int, depth: int) -> int:
	var score := 0
	var cur := start_id
	for _i in range(depth):
		if cur < 0 or cur >= tiles.size():
			break
		var t := tiles[cur]
		match t.tile_type:
			"BLUE":
				score += 3
			"ITEM", "SHOP":
				score += 2
			"RED":
				score -= 4
			"CHAOS":
				score -= 3
		if t.next_tiles.is_empty():
			break
		var nxt := t.get_node_or_null(t.next_tiles[0]) as BoardTile
		if nxt == null:
			break
		cur = nxt.tile_id
	return score


static func should_buy_chest(player: Dictionary) -> bool:
	return int(player.get("coins", 0)) >= 20


static func choose_shop_action(tiles: Array[BoardTile], player: Dictionary, chest_tile_id: int) -> String:
	var coins := int(player.get("coins", 0))
	var hp := int(player.get("hp", 30))
	var tile_id := int(player.get("tile_id", 0))

	if hp <= 16 and coins >= 5:
		return "heal"
	var dist_to_chest := bfs_distance(tiles, tile_id, chest_tile_id)
	if dist_to_chest >= 1 and dist_to_chest <= 4 and coins >= 28:
		return "speed_dice"
	return "leave"
