extends Node2D

# ── Constants ──────────────────────────────────────────────────────────────
const COLS        = 10
const ROWS        = 8
const TILE        = 160
const OFFSET_X    = 40
const OFFSET_Y    = 80

# Colors
const C_GRASS     = Color(0.33, 0.55, 0.25)
const C_GRID      = Color(0.0,  0.0,  0.0,  0.25)
const C_SELECT    = Color(1.0,  1.0,  0.0,  0.5)
const C_MOVE      = Color(0.2,  0.6,  1.0,  0.35)
const C_ATTACK    = Color(1.0,  0.2,  0.2,  0.35)

const C_PLAYER    = Color(0.2,  0.4,  0.9)
const C_ENEMY     = Color(0.85, 0.2,  0.2)
const C_BASE_P    = Color(0.1,  0.3,  0.8)
const C_BASE_E    = Color(0.75, 0.1,  0.1)
const C_SOLDIER   = Color(0.3,  0.5,  1.0)
const C_ARCHER    = Color(0.5,  0.8,  1.0)
const C_E_SOLDIER = Color(1.0,  0.35, 0.35)
const C_E_ARCHER  = Color(1.0,  0.6,  0.6)

# ── Unit type definitions ───────────────────────────────────────────────────
# { name, hp, atk, move, range }
const UNIT_TYPES = {
	"soldier": { "name": "Soldier", "hp": 3, "atk": 1, "move": 2, "range": 1 },
	"archer":  { "name": "Archer",  "hp": 2, "atk": 2, "move": 1, "range": 2 },
}

# ── Game state ──────────────────────────────────────────────────────────────
var units        = []          # list of all unit dicts
var selected     = null        # currently selected unit dict
var move_tiles   = []          # highlighted moveable tiles
var attack_tiles = []          # highlighted attackable tiles

var player_supplies = 6
var enemy_supplies  = 6
var supply_per_turn = 3        # gained each turn

var player_base_hp = 10
var enemy_base_hp  = 10
const PLAYER_BASE  = Vector2i(0, 3)
const ENEMY_BASE   = Vector2i(9, 4)

var current_turn   = "player"  # "player" or "enemy"
var game_over      = false
var game_over_msg  = ""
var status_msg     = "Your turn – select a unit"
var turn_number    = 1

# ── Label nodes (created in code) ──────────────────────────────────────────
var lbl_status : Label
var lbl_info   : Label
var btn_end    : Button

# ═══════════════════════════════════════════════════════════════════════════
func _ready():
	_build_ui()
	_spawn_initial_units()
	queue_redraw()

# ── UI ──────────────────────────────────────────────────────────────────────
func _build_ui():
	# Status label (top)
	lbl_status = Label.new()
	lbl_status.position = Vector2(OFFSET_X, 8)
	lbl_status.size = Vector2(700, 28)
	lbl_status.add_theme_font_size_override("font_size", 16)
	add_child(lbl_status)

	# Info label (right side)
	lbl_info = Label.new()
	lbl_info.position = Vector2(OFFSET_X + COLS * TILE + 12, OFFSET_Y)
	lbl_info.size = Vector2(180, 400)
	lbl_info.add_theme_font_size_override("font_size", 14)
	lbl_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	add_child(lbl_info)

	# End turn button
	btn_end = Button.new()
	btn_end.text = "End Turn"
	btn_end.position = Vector2(OFFSET_X + COLS * TILE + 12, OFFSET_Y + 420)
	btn_end.size = Vector2(120, 36)
	btn_end.pressed.connect(_on_end_turn)
	add_child(btn_end)

func _update_labels():
	lbl_status.text = "Turn %d  |  %s  |  Supplies: %d" % [
		turn_number,
		("YOUR TURN" if current_turn == "player" else "ENEMY TURN"),
		(player_supplies if current_turn == "player" else enemy_supplies)
	]
	lbl_status.text += "   |  " + status_msg

	var info = "=== BASES ===\nYour base: %d HP\nEnemy base: %d HP\n\n" % [player_base_hp, enemy_base_hp]
	info += "=== UNITS ===\n"
	for u in units:
		var side = "P" if u.team == "player" else "E"
		info += "[%s] %s (%d,%d) HP:%d\n" % [side, u.type_name, u.gx, u.gy, u.hp]
	lbl_info.text = info

# ── Unit factory ────────────────────────────────────────────────────────────
func _make_unit(team: String, type: String, gx: int, gy: int) -> Dictionary:
	var t = UNIT_TYPES[type]
	return {
		"team":      team,
		"type":      type,
		"type_name": t.name,
		"hp":        t.hp,
		"max_hp":    t.hp,
		"atk":       t.atk,
		"move":      t.move,
		"range":     t.range,
		"gx":        gx,
		"gy":        gy,
		"moved":     false,
		"attacked":  false,
	}

func _spawn_initial_units():
	units.append(_make_unit("player", "soldier", 1, 2))
	units.append(_make_unit("player", "soldier", 1, 4))
	units.append(_make_unit("player", "archer",  1, 6))
	units.append(_make_unit("enemy",  "soldier", 8, 1))
	units.append(_make_unit("enemy",  "soldier", 8, 5))
	units.append(_make_unit("enemy",  "archer",  8, 3))

# ── Coordinate helpers ───────────────────────────────────────────────────────
func _grid_to_screen(gx: int, gy: int) -> Vector2:
	return Vector2(OFFSET_X + gx * TILE, OFFSET_Y + gy * TILE)

func _screen_to_grid(pos: Vector2) -> Vector2i:
	var gx = int((pos.x - OFFSET_X) / TILE)
	var gy = int((pos.y - OFFSET_Y) / TILE)
	return Vector2i(gx, gy)

func _in_bounds(gx: int, gy: int) -> bool:
	return gx >= 0 and gx < COLS and gy >= 0 and gy < ROWS

func _unit_at(gx: int, gy: int) -> Variant:
	for u in units:
		if u.gx == gx and u.gy == gy:
			return u
	return null

func _manhattan(ax, ay, bx, by) -> int:
	return abs(ax - bx) + abs(ay - by)

# ── Reachable tiles (simple BFS flood) ──────────────────────────────────────
func _reachable(u: Dictionary) -> Array:
	var result = []
	var visited = {}
	var queue = [Vector2i(u.gx, u.gy)]
	var dist = { Vector2i(u.gx, u.gy): 0 }
	while queue.size() > 0:
		var cur = queue.pop_front()
		var d = dist[cur]
		if d > 0:
			result.append(cur)
		if d >= u.move:
			continue
		for nb in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var nx = cur + nb
			if not _in_bounds(nx.x, nx.y):
				continue
			if nx in visited:
				continue
			var occ = _unit_at(nx.x, nx.y)
			if occ != null and occ.team != u.team:
				continue   # blocked by enemy (can't walk through)
			if occ != null and occ.team == u.team:
				visited[nx] = true
				continue   # friendly blocks path but don't add as destination
			visited[nx] = true
			dist[nx] = d + 1
			queue.append(nx)
	return result

func _attackable(u: Dictionary) -> Array:
	var result = []
	for gx in range(COLS):
		for gy in range(ROWS):
			if _manhattan(u.gx, u.gy, gx, gy) <= u.range:
				var occ = _unit_at(gx, gy)
				if occ != null and occ.team != u.team:
					result.append(Vector2i(gx, gy))
				# Can also attack enemy base
				if u.team == "player" and Vector2i(gx, gy) == ENEMY_BASE:
					result.append(Vector2i(gx, gy))
				if u.team == "enemy" and Vector2i(gx, gy) == PLAYER_BASE:
					result.append(Vector2i(gx, gy))
	return result

# ── Input ────────────────────────────────────────────────────────────────────
func _input(event):
	if game_over:
		return
	if current_turn != "player":
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var g = _screen_to_grid(event.position)
		if not _in_bounds(g.x, g.y):
			return
		_handle_click(g)

func _handle_click(g: Vector2i):
	# If a unit is selected
	if selected != null:
		# Try to attack
		if g in attack_tiles and not selected.attacked:
			_do_attack(selected, g)
			return
		# Try to move
		if g in move_tiles and not selected.moved:
			_do_move(selected, g)
			return
		# Clicked own unit → re-select
		var occ = _unit_at(g.x, g.y)
		if occ != null and occ.team == "player":
			_select(occ)
			return
		# Deselect
		_deselect()
		return

	# Nothing selected – try to select player unit
	var occ = _unit_at(g.x, g.y)
	if occ != null and occ.team == "player":
		_select(occ)

func _select(u: Dictionary):
	selected = u
	move_tiles   = [] if u.moved    else _reachable(u)
	attack_tiles = [] if u.attacked else _attackable(u)
	status_msg = "Selected %s – click to move/attack" % u.type_name
	queue_redraw()
	_update_labels()

func _deselect():
	selected     = null
	move_tiles   = []
	attack_tiles = []
	status_msg   = "Select a unit"
	queue_redraw()
	_update_labels()

# ── Actions ──────────────────────────────────────────────────────────────────
func _do_move(u: Dictionary, g: Vector2i):
	u.gx    = g.x
	u.gy    = g.y
	u.moved = true
	# After moving, refresh attack tiles
	attack_tiles = [] if u.attacked else _attackable(u)
	move_tiles   = []
	status_msg   = "%s moved – click to attack or select another" % u.type_name
	queue_redraw()
	_update_labels()

func _do_attack(u: Dictionary, g: Vector2i):
	# Supply check
	if player_supplies <= 0:
		status_msg = "No supplies! Cannot attack."
		_update_labels()
		return

	player_supplies -= 1

	# Attack enemy base?
	if g == ENEMY_BASE:
		enemy_base_hp -= u.atk
		status_msg = "%s attacked enemy base! Base HP: %d" % [u.type_name, enemy_base_hp]
		u.attacked = true
		attack_tiles = []
		_check_game_over()
		queue_redraw()
		_update_labels()
		return

	# Attack unit
	var target = _unit_at(g.x, g.y)
	if target == null:
		return
	target.hp -= u.atk
	status_msg = "%s attacked %s for %d dmg!" % [u.type_name, target.type_name, u.atk]
	if target.hp <= 0:
		units.erase(target)
		status_msg += " Enemy destroyed!"
	u.attacked = true
	attack_tiles = []
	_check_game_over()
	queue_redraw()
	_update_labels()

# ── Turn management ──────────────────────────────────────────────────────────
func _on_end_turn():
	if game_over or current_turn != "player":
		return
	_deselect()
	current_turn = "enemy"
	status_msg   = "Enemy is thinking..."
	_update_labels()
	queue_redraw()
	# Slight delay then enemy acts
	await get_tree().create_timer(0.6).timeout
	_enemy_turn()

func _enemy_turn():
	enemy_supplies += supply_per_turn

	var enemy_units = units.filter(func(u): return u.team == "enemy")
	for u in enemy_units:
		if not u in units:
			continue
		_enemy_act(u)
		await get_tree().create_timer(0.3).timeout
		if game_over:
			return

	# Player gets supplies at start of their turn
	player_supplies += supply_per_turn
	turn_number    += 1
	current_turn    = "player"
	status_msg      = "Your turn – select a unit"

	# Reset moved/attacked flags
	for u in units:
		u.moved   = false
		u.attacked = false

	queue_redraw()
	_update_labels()

func _enemy_act(u: Dictionary):
	# Simple AI: attack if in range, else move toward player base / nearest unit
	var targets = _attackable(u)
	if targets.size() > 0 and enemy_supplies > 0:
		# Pick first target
		var t = targets[0]
		enemy_supplies -= 1
		if t == PLAYER_BASE:
			player_base_hp -= u.atk
			status_msg = "Enemy %s attacked YOUR BASE! Base HP: %d" % [u.type_name, player_base_hp]
			u.attacked = true
			_check_game_over()
			queue_redraw()
			_update_labels()
			return
		var victim = _unit_at(t.x, t.y)
		if victim:
			victim.hp -= u.atk
			if victim.hp <= 0:
				units.erase(victim)
		u.attacked = true
	else:
		# Move toward nearest player unit or player base
		var dest = _best_move_toward_player(u)
		if dest != Vector2i(-1, -1):
			u.gx   = dest.x
			u.gy   = dest.y
			u.moved = true
	queue_redraw()
	_update_labels()

func _best_move_toward_player(u: Dictionary) -> Vector2i:
	var reachable = _reachable(u)
	if reachable.is_empty():
		return Vector2i(-1, -1)
	# Find nearest player unit or base
	var targets_pos = [PLAYER_BASE]
	for pu in units:
		if pu.team == "player":
			targets_pos.append(Vector2i(pu.gx, pu.gy))
	var best = Vector2i(-1, -1)
	var best_dist = 9999
	for tile in reachable:
		for tp in targets_pos:
			var d = _manhattan(tile.x, tile.y, tp.x, tp.y)
			if d < best_dist:
				best_dist = d
				best = tile
	return best

# ── Game over ────────────────────────────────────────────────────────────────
func _check_game_over():
	if enemy_base_hp <= 0:
		game_over     = true
		game_over_msg = "🏆 YOU WIN!\nEnemy base destroyed!"
	elif player_base_hp <= 0:
		game_over     = true
		game_over_msg = "💀 YOU LOSE!\nYour base was destroyed."
	if game_over:
		status_msg = game_over_msg
		_update_labels()
		queue_redraw()

# ── Drawing ───────────────────────────────────────────────────────────────────
func _draw():
	_draw_grid()
	_draw_highlights()
	_draw_bases()
	_draw_units()
	if game_over:
		_draw_game_over()

func _draw_grid():
	for gx in range(COLS):
		for gy in range(ROWS):
			var r = Rect2(_grid_to_screen(gx, gy), Vector2(TILE, TILE))
			draw_rect(r, C_GRASS)
			draw_rect(r, C_GRID, false, 1.0)

func _draw_highlights():
	for t in move_tiles:
		var r = Rect2(_grid_to_screen(t.x, t.y), Vector2(TILE, TILE))
		draw_rect(r, C_MOVE)
	for t in attack_tiles:
		var r = Rect2(_grid_to_screen(t.x, t.y), Vector2(TILE, TILE))
		draw_rect(r, C_ATTACK)

func _draw_bases():
	# Player base
	var ps = _grid_to_screen(PLAYER_BASE.x, PLAYER_BASE.y)
	draw_rect(Rect2(ps + Vector2(6,6), Vector2(TILE-12, TILE-12)), C_BASE_P)
	draw_string(ThemeDB.fallback_font, ps + Vector2(8, 38), "BASE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	draw_string(ThemeDB.fallback_font, ps + Vector2(8, 54), "%d HP" % player_base_hp, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

	# Enemy base
	var es = _grid_to_screen(ENEMY_BASE.x, ENEMY_BASE.y)
	draw_rect(Rect2(es + Vector2(6,6), Vector2(TILE-12, TILE-12)), C_BASE_E)
	draw_string(ThemeDB.fallback_font, es + Vector2(8, 38), "BASE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	draw_string(ThemeDB.fallback_font, es + Vector2(8, 54), "%d HP" % enemy_base_hp, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

func _draw_units():
	for u in units:
		var s = _grid_to_screen(u.gx, u.gy)
		var center = s + Vector2(TILE * 0.5, TILE * 0.5)
		var col: Color
		var is_sel = (u == selected)

		if u.team == "player":
			col = C_SOLDIER if u.type == "soldier" else C_ARCHER
		else:
			col = C_E_SOLDIER if u.type == "soldier" else C_E_ARCHER

		if u.moved and u.attacked:
			col = col.darkened(0.45)

		# Body
		if u.type == "soldier":
			draw_rect(Rect2(s + Vector2(10, 10), Vector2(TILE-20, TILE-20)), col)
		else:
			draw_circle(center, (TILE-20) * 0.5, col)

		# Selection ring
		if is_sel:
			draw_arc(center, (TILE-8)*0.5, 0, TAU, 32, C_SELECT, 3.0)

		# HP bar
		var bar_w = TILE - 12
		var hp_frac = float(u.hp) / float(u.max_hp)
		draw_rect(Rect2(s + Vector2(6, TILE-10), Vector2(bar_w, 5)), Color.BLACK)
		draw_rect(Rect2(s + Vector2(6, TILE-10), Vector2(bar_w * hp_frac, 5)),
			Color.GREEN if hp_frac > 0.5 else Color.YELLOW if hp_frac > 0.25 else Color.RED)

		# Label
		var lbl = "S" if u.type == "soldier" else "A"
		draw_string(ThemeDB.fallback_font, s + Vector2(6, 22), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)

func _draw_game_over():
	var rect = Rect2(OFFSET_X + 80, OFFSET_Y + 80, COLS * TILE - 160, ROWS * TILE - 160)
	draw_rect(rect, Color(0, 0, 0, 0.75))
	draw_string(ThemeDB.fallback_font,
		Vector2(OFFSET_X + 160, OFFSET_Y + 220),
		game_over_msg,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
