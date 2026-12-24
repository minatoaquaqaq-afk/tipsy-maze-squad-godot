extends Node2D

const GD := preload("res://scripts/GameData.gd")
const AudioMgr := preload("res://scripts/AudioManager.gd")

# ==================== 资源缓存 ====================
var tex_chars := {}
var tex_props := {}
var tex_items := {}
var tex_giantess := {}
var tex_wood_bg: Texture2D
var tex_paper_bg: Texture2D
var tex_terrain_atlas: Texture2D
var giantess_avatar_rect: TextureRect
var audio_mgr: AudioMgr

# ==================== 游戏状态 ====================
var tiles := {} # "gx,gy" -> Dictionary
var enemies := []
var projectiles := []
var barrels := [] # 炸药桶对象
var hazard_zones := [] # 女巨人投下的火区/酒池
var effects := [] # 飘字与粒子圈
var squad := []

var explored_count := 0
var has_seal := false
var relics := []
var current_preset := "full_run"
var game_over := false
var victory := false

# 时间流速与子弹时间
var time_scale := 1.0
var draft_active := false
var pending_draft := {}
var hovered_card_tpl := ""
var saved_drafts := {}

# 女巨人「绯露」桌面导演状态
var giantess_gaze := 0.0 # 0..100
var giantess_hand := {"active": false, "x": 0.0, "y": 0.0, "timer": 0.0, "phase": "warn", "stunned": false}
var giantess_bubble_text := ""
var giantess_bubble_timer := 0.0
var tutorial_flags := {"moved": false, "first_enemy": false, "first_door": false}

# 输入与摇杆
var ptr := {"active": false, "start": Vector2.ZERO, "cur": Vector2.ZERO, "dir": Vector2.ZERO}
var door_charge := {"key": "", "timer": 0.0, "cooldown_key": ""}

# 相机与震动
var cam: Camera2D
var shake_amt := 0.0

# UI 节点
var hud_layer: CanvasLayer
var squad_hbox: HBoxContainer
var goal_label: Label
var gaze_bar: ProgressBar
var giantess_panel: PanelContainer
var giantess_label: Label
var draft_bar: PanelContainer
var draft_cards_hbox: HBoxContainer
var draft_hint_label: Label
var result_panel: PanelContainer
var result_title: Label
var result_desc: Label

func _ready() -> void:
	randomize()
	_load_textures()
	audio_mgr = AudioMgr.new()
	add_child(audio_mgr)

	cam = Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 7.0
	add_child(cam)

	_build_ui()
	start_game("full_run")

func _load_textures() -> void:
	tex_chars["tank"] = _safe_load("res://assets/sprites/chars/green_character.png")
	tex_chars["archer"] = _safe_load("res://assets/sprites/chars/yellow_character.png")
	tex_chars["healer"] = _safe_load("res://assets/sprites/chars/purple_character.png")
	tex_chars["scout"] = _safe_load("res://assets/sprites/chars/red_character.png")

	tex_props["dragon"] = _safe_load("res://assets/sprites/props/dragon.png")
	tex_props["barrel"] = _safe_load("res://assets/sprites/props/barrel.png")
	tex_props["chest"] = _safe_load("res://assets/sprites/props/chest.png")
	tex_props["campfire"] = _safe_load("res://assets/sprites/props/campfire.png")
	tex_props["bridge"] = _safe_load("res://assets/sprites/props/bridge.png")
	tex_props["door_closed"] = _safe_load("res://assets/sprites/props/door_closed.png")
	tex_props["door_open"] = _safe_load("res://assets/sprites/props/door_open.png")

	tex_items["hammer"] = _safe_load("res://assets/sprites/items/weapon_hammer.png")
	tex_items["shield"] = _safe_load("res://assets/sprites/items/shield_curved.png")
	tex_items["bow"] = _safe_load("res://assets/sprites/items/weapon_bow.png")
	# 预加载手绘绘本 UI 边框、木桌羊皮纸背景、地砖与二次元女巨人立绘
	tex_props["ui_panel"] = _safe_load("res://assets/ui/panel-001.png")
	tex_props["crate"] = _safe_load("res://assets/sprites/props/crate.png")
	tex_items["dagger"] = _safe_load("res://assets/sprites/items/weapon_dagger.png")
	tex_wood_bg = _safe_load("res://assets/ui/wood_background.png")
	tex_paper_bg = _safe_load("res://assets/ui/paper_background.png")
	tex_terrain_atlas = _safe_load("res://assets/sprites/tiles/terrain_atlas.png")
	tex_giantess["laughing"] = _safe_load("res://assets/ui/giantess/eileen_laughing.png")
	tex_giantess["proud"] = _safe_load("res://assets/ui/giantess/eileen_proud.png")
	tex_giantess["excited"] = _safe_load("res://assets/ui/giantess/eileen_excited.png")
	tex_giantess["annoyed"] = _safe_load("res://assets/ui/giantess/eileen_annoyed.png")
	tex_giantess["surprised"] = _safe_load("res://assets/ui/giantess/eileen_surprised.png")

	# LPC 动画角色精灵表（取正面/行走帧切割绘制，告别纯色圆球）
	tex_chars["lpc_tank"] = _safe_load("res://assets/sprites/lpc/lpc_greg/walk.png")
	tex_chars["lpc_archer"] = _safe_load("res://assets/sprites/lpc/lpc_sara/walk.png")
	tex_chars["lpc_healer"] = _safe_load("res://assets/sprites/lpc/lpc_shelby/walk.png")

func _safe_load(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return null

# ==================== 构建绝区零/二次元风格矢量 UI ====================
func _build_ui() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root)

	# 顶部栏
	var top_hbox := HBoxContainer.new()
	top_hbox.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_hbox.offset_left = 14
	top_hbox.offset_top = 12
	top_hbox.offset_right = -14
	top_hbox.offset_bottom = 104
	top_hbox.add_theme_constant_override("separation", 12)
	top_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_hbox)

	# 小队状态卡片容器
	squad_hbox = HBoxContainer.new()
	squad_hbox.add_theme_constant_override("separation", 8)
	top_hbox.add_child(squad_hbox)

	# 目标与女巨人注视条（绝区零撞色徽章风）
	var goal_panel := _make_panel(GD.COL_ACCENT, Color(0.10, 0.12, 0.18, 0.95))
	goal_panel.custom_minimum_size = Vector2(250, 0)
	top_hbox.add_child(goal_panel)
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 4)
	goal_panel.add_child(gv)
	goal_label = Label.new()
	goal_label.add_theme_font_size_override("font_size", 14)
	goal_label.add_theme_color_override("font_color", GD.COL_ACCENT)
	gv.add_child(goal_label)

	var gaze_lbl := Label.new()
	gaze_lbl.text = "🍷 酒神「绯露」兴致槽（满格加料）"
	gaze_lbl.add_theme_font_size_override("font_size", 11)
	gaze_lbl.add_theme_color_override("font_color", GD.COL_ETHER)
	gv.add_child(gaze_lbl)

	gaze_bar = _make_bar(GD.COL_ETHER)
	gaze_bar.max_value = 100
	gaze_bar.custom_minimum_size = Vector2(220, 12)
	gv.add_child(gaze_bar)

	# 右上角快速测试预设按钮
	var preset_panel := _make_panel(Color("#38BDF8"), Color(0.09, 0.11, 0.17, 0.92))
	preset_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(preset_panel)
	var pv := HBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_END
	pv.add_theme_constant_override("separation", 8)
	preset_panel.add_child(pv)

	var btn_full := _make_zui_button("完整一局(起点)", GD.COL_ICE)
	btn_full.pressed.connect(func(): start_game("full_run"))
	pv.add_child(btn_full)

	var btn_eureka := _make_zui_button("地形杀(深渊+炸桶)", GD.COL_ACCENT)
	btn_eureka.pressed.connect(func(): start_game("eureka_test"))
	pv.add_child(btn_eureka)

	var btn_boss := _make_zui_button("守印Boss直面战", GD.COL_ETHER)
	btn_boss.pressed.connect(func(): start_game("boss_test"))
	pv.add_child(btn_boss)

	# 女巨人「绯露」二次元立绘 + 对话框（右侧常驻半身立绘，酒诡微醺风）
	giantess_avatar_rect = TextureRect.new()
	giantess_avatar_rect.texture = tex_giantess.get("laughing")
	giantess_avatar_rect.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	giantess_avatar_rect.offset_left = -250
	giantess_avatar_rect.offset_right = -16
	giantess_avatar_rect.offset_top = 108
	giantess_avatar_rect.offset_bottom = 358
	giantess_avatar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	giantess_avatar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	giantess_avatar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(giantess_avatar_rect)

	giantess_panel = _make_panel(GD.COL_ETHER, Color(0.18, 0.08, 0.16, 0.94))
	giantess_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	giantess_panel.offset_left = 180
	giantess_panel.offset_right = -258
	giantess_panel.offset_top = 114
	giantess_panel.offset_bottom = 172
	giantess_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(giantess_panel)

	giantess_label = Label.new()
	giantess_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	giantess_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	giantess_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	giantess_label.add_theme_font_size_override("font_size", 15)
	giantess_label.add_theme_color_override("font_color", Color("#FFF1F2"))
	giantess_panel.add_child(giantess_label)

	# 底部流畅选牌栏（不挡屏幕中央，悬停即原位虚影预览）
	draft_bar = _make_panel(GD.COL_ACCENT, Color(0.10, 0.11, 0.16, 0.96))
	draft_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	draft_bar.offset_left = 70
	draft_bar.offset_right = -70
	draft_bar.offset_top = -235
	draft_bar.offset_bottom = -14
	draft_bar.visible = false
	root.add_child(draft_bar)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	draft_bar.add_child(dv)

	var dhead := HBoxContainer.new()
	dv.add_child(dhead)
	draft_hint_label = Label.new()
	draft_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	draft_hint_label.add_theme_font_size_override("font_size", 16)
	draft_hint_label.add_theme_color_override("font_color", GD.COL_ACCENT)
	dhead.add_child(draft_hint_label)

	var cancel_btn := _make_zui_button("收起 / 改走别处", Color("#94A3B8"))
	cancel_btn.pressed.connect(_cancel_draft)
	dhead.add_child(cancel_btn)

	draft_cards_hbox = HBoxContainer.new()
	draft_cards_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	draft_cards_hbox.add_theme_constant_override("separation", 14)
	dv.add_child(draft_cards_hbox)

	# 胜负结算面板
	result_panel = _make_panel(GD.COL_ACCENT, Color(0.09, 0.11, 0.16, 0.97))
	result_panel.set_anchors_preset(Control.PRESET_CENTER)
	result_panel.offset_left = -220
	result_panel.offset_right = 220
	result_panel.offset_top = -115
	result_panel.offset_bottom = 115
	result_panel.visible = false
	root.add_child(result_panel)

	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.add_theme_constant_override("separation", 14)
	result_panel.add_child(rv)
	result_title = Label.new()
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_title.add_theme_font_size_override("font_size", 24)
	rv.add_child(result_title)
	result_desc = Label.new()
	result_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	rv.add_child(result_desc)
	var retry_btn := _make_zui_button("再来一局", GD.COL_ACCENT)
	retry_btn.pressed.connect(func(): start_game(current_preset))
	rv.add_child(retry_btn)

func _make_panel(border_col: Color, bg_col: Color = GD.COL_PANEL_BG) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(3)
	sb.corner_radius_top_left = 12
	sb.corner_radius_bottom_right = 12
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	return p

func _make_bar(fill_col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#1E293B")
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar

func _make_zui_button(txt: String, accent_col: Color) -> Button:
	var btn := Button.new()
	btn.text = txt
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color("#1E293B")
	norm.border_color = accent_col
	norm.set_border_width_all(2)
	norm.corner_radius_top_left = 10
	norm.corner_radius_bottom_right = 10
	norm.set_content_margin_all(8)
	var hov := norm.duplicate()
	hov.bg_color = accent_col.darkened(0.65)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_font_size_override("font_size", 12)
	return btn

# ==================== 开局与预设 ====================
func start_game(preset: String) -> void:
	current_preset = preset
	tiles.clear()
	enemies.clear()
	projectiles.clear()
	barrels.clear()
	hazard_zones.clear()
	effects.clear()
	saved_drafts.clear()
	relics.clear()

	explored_count = 0
	has_seal = false
	game_over = false
	victory = false
	draft_active = false
	time_scale = 1.0
	giantess_gaze = 0.0
	giantess_hand.active = false
	draft_bar.visible = false
	result_panel.visible = false

	squad = [
		_make_hero("tank", "盾卫", "tank", 240, 18, 62, 165, Color("#3B82F6")),
		_make_hero("archer", "射手", "archer", 120, 22, 195, 175, Color("#F59E0B")),
		_make_hero("healer", "药师", "healer", 115, 28, 160, 170, Color("#22C55E"))
	]

	if preset == "eureka_test":
		# 直接开局在断崖酒廊+铁角兽，体验绕侧撞崖 & 炸药桶破防
		_place_tile(0, 0, "start", "")
		_place_tile(1, 0, "abyss_hall", "W")
		_place_tile(2, 0, "barrel_room", "W")
		var beast := _make_enemy("ironhorn", 1, 0)
		enemies.append(beast)
		_set_squad_pos(Vector2(1 * GD.TILE_SIZE + 80, GD.TILE_SIZE * 0.5))
		_say_giantess(GD.GIANTESS_LINES["first_enemy"][0], 6.0)
	elif preset == "boss_test":
		_place_tile(0, 0, "start", "")
		_place_tile(1, 0, "seal_hall", "W")
		_set_squad_pos(Vector2(1 * GD.TILE_SIZE + 64, GD.TILE_SIZE * 0.5))
		_say_giantess("「这只酒窖守卫正面全甲免疫哦，快找炸药桶或者撞墙破防！」", 6.0)
	else:
		_place_tile(0, 0, "start", "")
		_set_squad_pos(Vector2(GD.TILE_SIZE * 0.5, GD.TILE_SIZE * 0.5))
		_say_giantess(GD.GIANTESS_LINES["start"][0], 5.0)

	cam.position = Vector2(squad[0].x, squad[0].y)
	_refresh_hud()

func _make_hero(id: String, hname: String, role: String, hp: float, atk: float, rng: float, spd: float, col: Color) -> Dictionary:
	return {
		"id": id, "name": hname, "role": role,
		"max_hp": hp, "hp": hp, "atk": atk, "range": rng, "speed": spd, "color": col,
		"x": 0.0, "y": 0.0,
		"cd": 0.0, "max_cd": 0.9 if role == "tank" else (0.75 if role == "archer" else 1.7),
		"knock_cd": 0.0, # 盾卫重盾猛击冷却
		"state": "alive", "down_timer": 0.0, "rescue_prog": 0.0, "revived": false,
		"has_hammer": false, "hit_flash": 0.0
	}

func _make_enemy(etype: String, gx: int, gy: int) -> Dictionary:
	var cx := gx * GD.TILE_SIZE + GD.TILE_SIZE * 0.5
	var cy := gy * GD.TILE_SIZE + GD.TILE_SIZE * 0.5
	var is_boss := (etype == "seal_boss")
	return {
		"type": etype,
		"name": "酒窖守卫" if is_boss else "铁角牛",
		"home_gx": gx, "home_gy": gy,
		"x": cx, "y": cy, "vx": 0.0, "vy": 0.0,
		"max_hp": 540.0 if is_boss else 280.0,
		"hp": 540.0 if is_boss else 280.0,
		"atk": 38.0 if is_boss else 30.0,
		"speed": 96.0 if is_boss else 128.0,
		"radius": 28.0 if is_boss else 24.0,
		"chase_tiles": 1 if is_boss else 2,
		"armored": true, # 正面重甲，破防前减伤 80%
		"broken_timer": 0.0,
		"stun_timer": 0.0,
		"state": "idle", # idle | chase | windup | charge | stunned | return
		"state_timer": 0.0,
		"charge_dir": Vector2.RIGHT,
		"atk_cd": 0.0, "hit_flash": 0.0, "alive": true
	}

func _set_squad_pos(c: Vector2) -> void:
	var offs := [Vector2(18, 0), Vector2(-14, -18), Vector2(-16, 18), Vector2(-24, 0)]
	for i in range(squad.size()):
		squad[i].x = c.x + offs[i].x
		squad[i].y = c.y + offs[i].y

func _key(gx: int, gy: int) -> String:
	return "%d,%d" % [gx, gy]

func _place_tile(gx: int, gy: int, tpl_id: String, enter_from: String) -> Dictionary:
	var tpl: Dictionary = GD.TILE_TEMPLATES[tpl_id]
	var doors: Array = tpl["doors"].duplicate() if enter_from == "" else GD.get_rotated_doors(tpl["doors"], enter_from)
	var tile := {
		"gx": gx, "gy": gy, "tpl_id": tpl_id, "name": tpl["name"],
		"doors": doors, "blocked": [], "enter_from": enter_from,
		"mech": tpl["mech"], "mech_used": false, "mech_phase": "ready", "mech_timer": 0.0
	}
	tiles[_key(gx, gy)] = tile

	var cx := gx * GD.TILE_SIZE + GD.TILE_SIZE * 0.5
	var cy := gy * GD.TILE_SIZE + GD.TILE_SIZE * 0.5
	if tpl.has("enemy"):
		enemies.append(_make_enemy(tpl["enemy"], gx, gy))
	if tpl["mech"] == "barrel" or tpl["mech"] == "boss_arena":
		barrels.append({"x": cx - 72, "y": cy - 68, "alive": true})
		barrels.append({"x": cx + 72, "y": cy + 68, "alive": true})
	return tile

# ==================== 输入控制（单手拖动） ====================
func _unhandled_input(event: InputEvent) -> void:
	if game_over:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not draft_active:
			ptr.active = true
			ptr.start = event.position
			ptr.cur = event.position
		elif not event.pressed:
			ptr.active = false
			ptr.dir = Vector2.ZERO
	elif event is InputEventMouseMotion and ptr.active:
		ptr.cur = event.position
	elif event is InputEventScreenTouch:
		if event.pressed and not draft_active:
			ptr.active = true
			ptr.start = event.position
			ptr.cur = event.position
		elif not event.pressed:
			ptr.active = false
			ptr.dir = Vector2.ZERO
	elif event is InputEventScreenDrag and ptr.active:
		ptr.cur = event.position

# ==================== 主更新循环 ====================
func _process(delta: float) -> void:
	if giantess_bubble_timer > 0.0:
		giantess_bubble_timer -= delta
		giantess_panel.visible = true
	else:
		giantess_panel.visible = false

	if game_over:
		queue_redraw()
		return

	# 子弹时间控制：选牌时降为 0.05x（保留微弱动态），否则平时 1.0x（危险蓄力时 0.45x）
	var target_ts := 0.05 if draft_active else 1.0
	if not draft_active:
		for e in enemies:
			if e.alive and e.state == "windup":
				target_ts = 0.45
				break
	time_scale = lerpf(time_scale, target_ts, 12.0 * delta)
	var dt := minf(0.05, delta) * time_scale

	_update_squad(dt)
	if not draft_active:
		_check_doors(dt)
		_update_mechanisms(dt)
		_update_enemies(dt)
		_update_giantess(dt)
		_update_projectiles(dt)

	_update_effects(delta)
	shake_amt = maxf(0.0, shake_amt - 28.0 * delta)
	_update_camera(delta)
	_refresh_hud()
	queue_redraw()

func _update_squad(dt: float) -> void:
	var alive := _alive_heroes()
	if alive.is_empty():
		_end_game(false, "小队全员倒下……绯露叹了口气把棋盘收了起来。")
		return

	var is_moving := false
	var move_vec := Vector2.ZERO
	if ptr.active and not draft_active:
		var raw: Vector2 = ptr.cur - ptr.start
		if raw.length() > 10.0:
			is_moving = true
			var power := clampf((raw.length() - 10.0) / 52.0, 0.25, 1.0)
			move_vec = raw.normalized() * power
			if not tutorial_flags.moved:
				tutorial_flags.moved = true
				_say_giantess(GD.GIANTESS_LINES["door_hint"][0], 4.5)
	ptr.dir = move_vec

	var speed_mult := 1.18 if ("bell" in relics) else 1.0
	var center := Vector2.ZERO
	for h in alive:
		center += Vector2(h.x, h.y)
	center /= float(alive.size())

	for h in alive:
		h.hit_flash = maxf(0.0, h.hit_flash - dt)
		h.knock_cd = maxf(0.0, h.knock_cd - dt)
		if is_moving:
			# 阵型朝向锁定：盾卫永远顶在前进方向前面，射手/药师在后方
			var form := Vector2.ZERO
			if h.role == "tank":
				form = move_vec * 24.0
			elif h.role == "archer":
				form = Vector2(-move_vec.x * 16.0 - move_vec.y * 20.0, -move_vec.y * 16.0 + move_vec.x * 20.0)
			elif h.role == "healer":
				form = Vector2(-move_vec.x * 20.0 + move_vec.y * 20.0, -move_vec.y * 20.0 - move_vec.x * 20.0)
			else:
				form = -move_vec * 24.0

			var pull := (center + form - Vector2(h.x, h.y)) * 2.6
			h.x += (move_vec.x * h.speed * speed_mult + pull.x * 0.35) * dt
			h.y += (move_vec.y * h.speed * speed_mult + pull.y * 0.35) * dt
		else:
			# 松手：轻微散开 + 触发英雄空间能力
			for other in alive:
				if other == h: continue
				var diff := Vector2(h.x - other.x, h.y - other.y)
				var d := diff.length()
				if d < 28.0 and d > 0.1:
					h.x += (diff.x / d) * 65.0 * dt
					h.y += (diff.y / d) * 65.0 * dt
			_hero_act(h, center, dt)

		_resolve_walls(h, 14.0, true)

	# 倒地救援
	for h in squad:
		if h.state != "downed": continue
		var near := false
		for a in alive:
			if Vector2(a.x - h.x, a.y - h.y).length() <= 46.0:
				near = true; break
		if near:
			h.rescue_prog += dt * (2.0 if ("bell" in relics) else 1.0)
			if h.rescue_prog >= 1.0:
				h.state = "alive"
				h.hp = roundf(h.max_hp * 0.35)
				h.rescue_prog = 0.0
				audio_mgr.play_sfx_keyword("click")
				_spawn_effect(h.x, h.y, GD.COL_HEAL, "拉起!")
		else:
			h.rescue_prog = maxf(0.0, h.rescue_prog - dt * 0.5)
			h.down_timer -= dt
			if h.down_timer <= 0.0:
				h.state = "dead"
				_say_giantess("「哎呀……这颗小棋子碎掉了呢。」", 3.5)

func _hero_act(h: Dictionary, squad_center: Vector2, dt: float) -> void:
	h.cd = maxf(0.0, h.cd - dt)
	if h.role == "healer":
		if h.cd > 0.0: return
		var worst: Dictionary = {}
		var worst_pct := 1.0
		for m in _alive_heroes():
			var pct: float = m.hp / m.max_hp
			if pct < worst_pct:
				worst_pct = pct; worst = m
		if not worst.is_empty() and Vector2(worst.x - h.x, worst.y - h.y).length() <= h.range:
			worst.hp = minf(worst.max_hp, worst.hp + h.atk)
			h.cd = h.max_cd
			_spawn_effect(worst.x, worst.y, GD.COL_HEAL, "+%d" % int(h.atk))
		return

	# 射手优先打怪物身边的炸药桶！（《陷阵之志》智能机关优先）
	if h.role == "archer" and h.cd <= 0.0:
		for b in barrels:
			if not b.alive: continue
			var bpos := Vector2(b.x, b.y)
			if bpos.distance_to(Vector2(h.x, h.y)) <= h.range:
				var enemy_near := false
				for e in enemies:
					if e.alive and Vector2(e.x, e.y).distance_to(bpos) <= 95.0:
						enemy_near = true; break
				if enemy_near or (giantess_hand.active and Vector2(giantess_hand.x, giantess_hand.y).distance_to(bpos) <= 95.0):
					projectiles.append({"x": h.x, "y": h.y, "target_barrel": b, "dmg": h.atk, "speed": 460.0})
					h.cd = h.max_cd
					audio_mgr.play_sfx_keyword("click")
					return

	var target: Dictionary = {}
	var best_d := 99999.0
	for e in enemies:
		if not e.alive: continue
		var d := Vector2(e.x - h.x, e.y - h.y).length()
		if d < best_d:
			best_d = d; target = e
	if target.is_empty() or best_d > h.range: return

	if h.role == "tank":
		# 重盾猛击：松手时若冷却就绪，沿“小队中心 -> 怪物”几何方向撞飞敌人！
		if h.knock_cd <= 0.0:
			h.knock_cd = 2.4
			var push_dir := Vector2(target.x - squad_center.x, target.y - squad_center.y).normalized()
			if push_dir.length() < 0.1: push_dir = Vector2.RIGHT
			target.vx += push_dir.x * 560.0
			target.vy += push_dir.y * 560.0
			shake_amt = 6.0
			audio_mgr.play_sfx_keyword("place")
			_spawn_effect(target.x, target.y - 20, GD.COL_ACCENT, "重盾撞飞!")
			_damage_enemy(target, h.atk * (2.5 if target.stun_timer > 0.0 else 1.2))
			h.cd = h.max_cd
		elif h.cd <= 0.0:
			_damage_enemy(target, h.atk)
			h.cd = h.max_cd
	elif h.role == "archer" and h.cd <= 0.0:
		projectiles.append({"x": h.x, "y": h.y, "target_enemy": target, "dmg": h.atk, "speed": 450.0})
		h.cd = h.max_cd
	elif h.role == "scout" and h.cd <= 0.0:
		# 斥候：拉扯眩晕敌人或高暴击
		_damage_enemy(target, h.atk * 1.4)
		h.cd = h.max_cd

func _damage_enemy(e: Dictionary, raw_dmg: float) -> void:
	if not e.alive: return
	var dmg := raw_dmg
	if e.armored and e.broken_timer <= 0.0:
		dmg = maxf(2.0, raw_dmg * 0.2) # 正面重甲极硬，鼓励撞墙/炸桶/落崖破防！
		_spawn_effect(e.x, e.y - 12, Color("#94A3B8"), "重甲 -%d" % int(dmg))
	else:
		_spawn_effect(e.x, e.y - 12, GD.COL_DANGER, "-%d" % int(dmg))

	e.hp -= dmg
	e.hit_flash = 0.12
	if e.hp <= 0.0:
		e.hp = 0.0
		e.alive = false
		_spawn_effect(e.x, e.y, GD.COL_ACCENT, "击倒!")
		if e.type == "seal_boss":
			has_seal = true
			_say_giantess("「居然打赢了守卫？！好吧，出口石门就在前面了~」", 5.0)

func _break_armor(e: Dictionary, reason: String) -> void:
	e.broken_timer = 4.0
	e.stun_timer = maxf(e.stun_timer, 2.2)
	e.state = "stunned"
	shake_amt = 9.0
	_spawn_effect(e.x, e.y - 26, GD.COL_ACCENT, "%s 破防!" % reason)

func _damage_hero(h: Dictionary, dmg: float) -> void:
	if h.state != "alive": return
	h.hp -= dmg
	h.hit_flash = 0.14
	_spawn_effect(h.x, h.y - 12, GD.COL_DANGER, "-%d" % int(dmg))
	if h.hp <= 0.0:
		h.hp = 0.0
		if h.revived:
			h.state = "dead"
		else:
			h.state = "downed"
			h.down_timer = 5.0
			h.rescue_prog = 0.0
			h.revived = true

# ==================== 怪物 AI 与《陷阵之志》式撞墙/坠崖/互伤 ====================
func _update_enemies(dt: float) -> void:
	var alive := _alive_heroes()
	for e in enemies:
		if not e.alive: continue
		e.hit_flash = maxf(0.0, e.hit_flash - dt)
		e.atk_cd = maxf(0.0, e.atk_cd - dt)
		e.broken_timer = maxf(0.0, e.broken_timer - dt)

		# 物理击退速度衰减 & 撞墙/坠崖检测
		if Vector2(e.vx, e.vy).length() > 25.0:
			e.x += e.vx * dt
			e.y += e.vy * dt
			e.vx *= pow(0.08, dt)
			e.vy *= pow(0.08, dt)
			if _check_abyss_fall(e):
				continue
			if _resolve_walls(e, e.radius, false):
				_break_armor(e, "撞墙")
				_damage_enemy(e, 65.0)
				e.vx = 0.0; e.vy = 0.0
			continue

		if e.stun_timer > 0.0:
			e.stun_timer -= dt
			if e.stun_timer <= 0.0: e.state = "chase"
			continue

		# 寻敌（检查连通距离）
		var target: Dictionary = {}
		var min_d := 99999.0
		for h in alive:
			var ht := _tile_at_pos(h.x, h.y)
			if ht.is_empty(): continue
			if _tile_dist(e.home_gx, e.home_gy, ht.gx, ht.gy) <= e.chase_tiles:
				var d := Vector2(h.x - e.x, h.y - e.y).length()
				if d < min_d: min_d = d; target = h

		var home_pos := Vector2(e.home_gx * GD.TILE_SIZE + GD.TILE_SIZE * 0.5, e.home_gy * GD.TILE_SIZE + GD.TILE_SIZE * 0.5)
		if target.is_empty():
			if Vector2(e.x - home_pos.x, e.y - home_pos.y).length() > 12.0:
				var ang := home_pos - Vector2(e.x, e.y)
				e.x += ang.normalized().x * e.speed * dt
				e.y += ang.normalized().y * e.speed * dt
				e.hp = minf(e.max_hp, e.hp + 30.0 * dt)
			else:
				e.state = "idle"; e.hp = e.max_hp
			continue

		if e.state == "idle" or e.state == "return":
			e.state = "chase"

		if e.state == "chase":
			if min_d < 190.0 and min_d > 50.0 and e.atk_cd <= 0.0:
				e.state = "windup"
				e.state_timer = 1.65
				e.charge_dir = Vector2(target.x - e.x, target.y - e.y).normalized()
			else:
				var dir := Vector2(target.x - e.x, target.y - e.y).normalized()
				e.x += dir.x * e.speed * dt
				e.y += dir.y * e.speed * dt
				if min_d < e.radius + 16.0 and e.atk_cd <= 0.0:
					_damage_hero(target, e.atk)
					e.atk_cd = 1.3
		elif e.state == "windup":
			e.state_timer -= dt
			if e.state_timer <= 0.0:
				e.state = "charge"
				e.state_timer = 0.48
		elif e.state == "charge":
			e.state_timer -= dt
			e.x += e.charge_dir.x * 380.0 * dt
			e.y += e.charge_dir.y * 380.0 * dt
			if _check_abyss_fall(e): continue
			if _resolve_walls(e, e.radius, false):
				_break_armor(e, "自撞墙")
				e.state_timer = 0.0
				continue
			# 友军伤害 & 撞击小队
			for other in enemies:
				if other != e and other.alive and Vector2(other.x - e.x, other.y - e.y).length() < e.radius + other.radius:
					_break_armor(other, "友军误伤")
					_damage_enemy(other, 90.0)
			for h in alive:
				if Vector2(h.x - e.x, h.y - e.y).length() < e.radius + 14.0 and e.atk_cd <= 0.0:
					_damage_hero(h, e.atk * 1.4)
					e.atk_cd = 0.9
			if e.state_timer <= 0.0:
				e.state = "chase"; e.atk_cd = 1.8

		# 踩中女巨人火区持续破防灼烧
		for hz in hazard_zones:
			if Vector2(e.x - hz.x, e.y - hz.y).length() <= hz.radius:
				e.broken_timer = maxf(e.broken_timer, 1.0)
				e.hp -= 26.0 * dt
				if e.hp <= 0.0: _damage_enemy(e, 10.0)

		_resolve_walls(e, e.radius, false)

func _check_abyss_fall(e: Dictionary) -> bool:
	var t := _tile_at_pos(e.x, e.y)
	if t.is_empty() or t.mech != "abyss": return false
	var ly: float = e.y - t.gy * GD.TILE_SIZE
	if ly < 68.0 or ly > GD.TILE_SIZE - 68.0:
		if e.type == "seal_boss":
			e.y = t.gy * GD.TILE_SIZE + GD.TILE_SIZE * 0.5
			_break_armor(e, "坠崖重创")
			_damage_enemy(e, 180.0)
		else:
			e.alive = false
			shake_amt = 10.0
			_spawn_effect(e.x, e.y, GD.COL_ACCENT, "坠崖秒杀!")
			_say_giantess("「哇哈哈！直接掉下桌子了！漂亮！」", 3.5)
		return true
	return false

# ==================== 炸药桶、落石、吊桥等机关 ====================
func _explode_barrel(b: Dictionary) -> void:
	if not b.alive: return
	b.alive = false
	shake_amt = 12.0
	audio_mgr.play_sfx_keyword("place")
	_spawn_effect(b.x, b.y, GD.COL_DANGER, "BOOM!")
	for e in enemies:
		if e.alive and Vector2(e.x - b.x, e.y - b.y).length() <= 110.0:
			_break_armor(e, "爆破")
			_damage_enemy(e, 140.0)
	if giantess_hand.active and Vector2(giantess_hand.x - b.x, giantess_hand.y - b.y).length() <= 110.0:
		giantess_hand.active = false
		if not ("bell" in relics): relics.append("bell")
		_say_giantess(GD.GIANTESS_LINES["gaze_hit_hand"][0], 5.5)

func _update_mechanisms(dt: float) -> void:
	var alive := _alive_heroes()
	for k in tiles.keys():
		var t: Dictionary = tiles[k]
		var cx: float = t.gx * GD.TILE_SIZE + GD.TILE_SIZE * 0.5
		var cy: float = t.gy * GD.TILE_SIZE + GD.TILE_SIZE * 0.5

		if t.mech == "drawbridge" and not t.mech_used:
			var enter_dir: String = t.enter_from
			var all_ok := true
			for h in alive:
				var ht := _tile_at_pos(h.x, h.y)
				if ht.is_empty(): all_ok = false; break
				if ht.gx == t.gx and ht.gy == t.gy:
					var lx: float = h.x - t.gx * GD.TILE_SIZE
					var ly: float = h.y - t.gy * GD.TILE_SIZE
					if enter_dir == "W" and lx <= GD.TILE_SIZE * 0.65: all_ok = false
					if enter_dir == "E" and lx >= GD.TILE_SIZE * 0.35: all_ok = false
					if enter_dir == "N" and ly <= GD.TILE_SIZE * 0.65: all_ok = false
					if enter_dir == "S" and ly >= GD.TILE_SIZE * 0.35: all_ok = false
			if all_ok:
				t.mech_used = true
				t.blocked.append(enter_dir)
				_spawn_effect(cx, cy, GD.COL_ICE, "吊桥升起!")
				audio_mgr.play_sfx_keyword("book")

		elif t.mech == "rockfall" and not t.mech_used:
			var opp: String = GD.DIRS[t.enter_from].opp
			var pad := Vector2(cx + GD.DIRS[opp].dx * GD.TILE_SIZE * 0.3, cy + GD.DIRS[opp].dy * GD.TILE_SIZE * 0.3)
			if t.mech_phase == "ready":
				for h in alive:
					if Vector2(h.x - pad.x, h.y - pad.y).length() < 30.0:
						t.mech_phase = "triggered"; t.mech_timer = 1.0; break
			elif t.mech_phase == "triggered":
				t.mech_timer -= dt
				if t.mech_timer <= 0.0:
					t.mech_used = true; t.mech_phase = "done"
					shake_amt = 12.0
					_spawn_effect(cx, cy, GD.COL_ICE, "巨型冰块砸落!")
					for e in enemies:
						if e.alive and Vector2(e.x - cx, e.y - cy).length() <= 90.0:
							_break_armor(e, "冰块砸晕")
							e.stun_timer = 3.2
							_damage_enemy(e, 140.0)

		elif t.mech == "heal_pool" and not t.mech_used:
			for h in alive:
				if Vector2(h.x - cx, h.y - cy).length() < 38.0:
					t.mech_used = true
					var worst: Dictionary = alive[0]
					for m in alive:
						if m.hp / m.max_hp < worst.hp / worst.max_hp: worst = m
					worst.hp = minf(worst.max_hp, worst.hp + worst.max_hp * 0.65)
					_spawn_effect(worst.x, worst.y, GD.COL_HEAL, "醒酒回血!")
					break

		elif t.mech == "camp" and not t.mech_used:
			for h in alive:
				if Vector2(h.x - cx, h.y - cy).length() < 40.0:
					t.mech_used = true
					for m in alive: m.hp = minf(m.max_hp, m.hp + m.max_hp * 0.4)
					if squad.size() < 4:
						var sc := _make_hero("scout", "斥候", "scout", 130, 26, 75, 180, Color("#EF4444"))
						sc.x = cx; sc.y = cy
						squad.append(sc)
						_spawn_effect(cx, cy, GD.COL_ACCENT, "新伙伴【斥候】加入!")
					break

		elif t.mech == "altar" and not t.mech_used:
			for h in alive:
				if Vector2(h.x - cx, h.y - cy).length() < 38.0:
					t.mech_used = true
					for m in alive: m.hp = maxf(1.0, m.hp * 0.85)
					if not ("bell" in relics): relics.append("bell")
					_spawn_effect(cx, cy, GD.COL_ICE, "获得【归队铜铃】!")
					break

		elif t.mech == "chest" and not t.mech_used:
			var guard_alive := false
			for e in enemies:
				if e.alive and e.home_gx == t.gx and e.home_gy == t.gy: guard_alive = true
			if not guard_alive:
				for h in alive:
					if Vector2(h.x - cx, h.y - cy).length() < 42.0:
						t.mech_used = true
						for m in squad: m.atk += 8.0
						_spawn_effect(cx, cy, GD.COL_ACCENT, "全队攻击+8!")
						break

		elif t.mech == "exit_gate" and has_seal:
			var all_in := true
			for h in alive:
				if Vector2(h.x - cx, h.y - cy).length() > 54.0: all_in = false; break
			if all_in:
				_end_game(true, GD.GIANTESS_LINES["victory"][0])

# ==================== 女巨人「绯露」桌面干预 ====================
func _update_giantess(dt: float) -> void:
	giantess_gaze = minf(100.0, giantess_gaze + 1.8 * dt)
	if giantess_gaze >= 100.0 and not giantess_hand.active:
		giantess_gaze = 0.0
		var h: Dictionary = _alive_heroes()[0]
		giantess_hand = {"active": true, "x": h.x + randf_range(-40, 40), "y": h.y + randf_range(-40, 40), "timer": 3.0, "phase": "warn"}
		_say_giantess(GD.GIANTESS_LINES["gaze_warn"][randi() % GD.GIANTESS_LINES["gaze_warn"].size()], 4.0)

	if giantess_hand.active:
		giantess_hand.timer -= dt
		if giantess_hand.timer <= 0.0:
			giantess_hand.active = false
			shake_amt = 10.0
			hazard_zones.append({"x": giantess_hand.x, "y": giantess_hand.y, "radius": 52.0, "life": 14.0})
			_spawn_effect(giantess_hand.x, giantess_hand.y, GD.COL_ETHER, "烈酒火区!")
			for h in _alive_heroes():
				if Vector2(h.x - giantess_hand.x, h.y - giantess_hand.y).length() < 54.0:
					_damage_hero(h, 24.0)

	for i in range(hazard_zones.size() - 1, -1, -1):
		hazard_zones[i].life -= dt
		if hazard_zones[i].life <= 0.0: hazard_zones.remove_at(i)

# ==================== 门框触发与流畅底部原位预览 ====================
func _check_doors(dt: float) -> void:
	var alive := _alive_heroes()
	var trig_key := ""
	var trig_info := {}
	for h in alive:
		var gx := int(floor(h.x / GD.TILE_SIZE))
		var gy := int(floor(h.y / GD.TILE_SIZE))
		var t: Dictionary = tiles.get(_key(gx, gy), {})
		if t.is_empty(): continue
		var lx: float = h.x - gx * GD.TILE_SIZE
		var ly: float = h.y - gy * GD.TILE_SIZE
		for dir in t.doors:
			if dir in t.blocked: continue
			var nx: int = gx + GD.DIRS[dir].dx
			var ny: int = gy + GD.DIRS[dir].dy
			if tiles.has(_key(nx, ny)): continue
			var hit := false
			if dir == "N" and ly < GD.WALL_THICK + 24 and absf(lx - GD.TILE_SIZE * 0.5) < GD.DOOR_WIDTH * 0.5: hit = true
			if dir == "S" and ly > GD.TILE_SIZE - GD.WALL_THICK - 24 and absf(lx - GD.TILE_SIZE * 0.5) < GD.DOOR_WIDTH * 0.5: hit = true
			if dir == "W" and lx < GD.WALL_THICK + 24 and absf(ly - GD.TILE_SIZE * 0.5) < GD.DOOR_WIDTH * 0.5: hit = true
			if dir == "E" and lx > GD.TILE_SIZE - GD.WALL_THICK - 24 and absf(ly - GD.TILE_SIZE * 0.5) < GD.DOOR_WIDTH * 0.5: hit = true
			if hit:
				trig_key = "%d,%d,%s" % [gx, gy, dir]
				trig_info = {"gx": gx, "gy": gy, "dir": dir, "nx": nx, "ny": ny}
				break
		if trig_key != "": break

	if door_charge.cooldown_key != "" and trig_key != door_charge.cooldown_key:
		door_charge.cooldown_key = ""

	if trig_key != "" and trig_key != door_charge.cooldown_key and ptr.dir.length() > 0.05:
		if door_charge.key != trig_key:
			door_charge.key = trig_key; door_charge.timer = 0.0
		door_charge.timer += dt
		if door_charge.timer >= 0.22:
			door_charge.timer = 0.0; door_charge.key = ""
			_open_draft(trig_info.gx, trig_info.gy, trig_info.dir, trig_info.nx, trig_info.ny, trig_key)
	else:
		door_charge.key = ""; door_charge.timer = 0.0

func _open_draft(gx: int, gy: int, dir: String, nx: int, ny: int, dkey: String) -> void:
	draft_active = true
	ptr.active = false
	ptr.dir = Vector2.ZERO
	audio_mgr.play_sfx_keyword("bookOpen")

	if not saved_drafts.has(dkey):
		var pool := ["abyss_hall", "barrel_room", "drawbridge", "rockfall", "lair", "crossroad", "apothecary", "camp", "altar", "loop"]
		pool.shuffle()
		var picks := []
		if has_seal and not _has_tile("exit_gate"):
			picks.append("exit_gate")
		elif explored_count >= 3 and not _has_tile("seal_hall"):
			picks.append("seal_hall")
		for p in pool:
			if picks.size() >= 3: break
			if not (p in picks): picks.append(p)
		saved_drafts[dkey] = picks

	pending_draft = {"gx": gx, "gy": gy, "dir": dir, "nx": nx, "ny": ny, "key": dkey}
	draft_hint_label.text = "向%s开路 · 悬停卡牌可在棋盘原位预览地形" % GD.DIRS[dir].label

	for c in draft_cards_hbox.get_children(): c.queue_free()
	for tpl_id in saved_drafts[dkey]:
		var tpl: Dictionary = GD.TILE_TEMPLATES[tpl_id]
		var card := Button.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.text = "【%s】(%s)\n%s\n代价：%s" % [tpl.name, tpl.tag, tpl.desc, tpl.cost]
		card.mouse_entered.connect(func(): hovered_card_tpl = tpl_id)
		card.pressed.connect(func(): _confirm_draft(tpl_id))
		draft_cards_hbox.add_child(card)
	hovered_card_tpl = saved_drafts[dkey][0]
	draft_bar.visible = true

func _confirm_draft(tpl_id: String) -> void:
	var enter_from: String = GD.DIRS[pending_draft.dir].opp
	_place_tile(pending_draft.nx, pending_draft.ny, tpl_id, enter_from)
	saved_drafts.erase(pending_draft.key)
	explored_count += 1
	giantess_gaze = minf(100.0, giantess_gaze + 25.0)
	for h in _alive_heroes():
		h.x += GD.DIRS[pending_draft.dir].dx * 30.0
		h.y += GD.DIRS[pending_draft.dir].dy * 30.0
	draft_active = false
	draft_bar.visible = false
	hovered_card_tpl = ""
	audio_mgr.play_sfx_keyword("place")

func _cancel_draft() -> void:
	door_charge.cooldown_key = pending_draft.key
	draft_active = false
	draft_bar.visible = false
	hovered_card_tpl = ""

# ==================== 辅助与寻路 ====================
func _update_projectiles(dt: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var p: Dictionary = projectiles[i]
		var tgt: Dictionary = p.get("target_barrel", p.get("target_enemy", {}))
		if tgt.is_empty() or not tgt.alive:
			projectiles.remove_at(i); continue
		var diff := Vector2(tgt.x - p.x, tgt.y - p.y)
		if diff.length() < 18.0:
			if p.has("target_barrel"): _explode_barrel(tgt)
			else: _damage_enemy(tgt, p.dmg)
			projectiles.remove_at(i)
		else:
			var step: Vector2 = diff.normalized() * p.speed * dt
			p.x += step.x; p.y += step.y

func _update_effects(delta: float) -> void:
	for i in range(effects.size() - 1, -1, -1):
		effects[i].y -= 28.0 * delta
		effects[i].life -= delta
		if effects[i].life <= 0.0: effects.remove_at(i)

func _spawn_effect(x: float, y: float, col: Color, txt: String) -> void:
	effects.append({"x": x, "y": y, "color": col, "text": txt, "life": 0.95})

func _say_giantess(txt: String, dur: float) -> void:
	giantess_bubble_text = txt
	giantess_bubble_timer = dur
	giantess_label.text = "🍷 酒神「绯露」： " + txt
	if giantess_avatar_rect:
		var keys := ["laughing", "proud", "excited", "annoyed", "surprised"]
		var pick: String = keys[randi() % keys.size()]
		if tex_giantess.get(pick):
			giantess_avatar_rect.texture = tex_giantess[pick]

func _alive_heroes() -> Array:
	var out := []
	for h in squad:
		if h.state == "alive": out.append(h)
	return out

func _has_tile(tpl_id: String) -> bool:
	for k in tiles.keys():
		if tiles[k].tpl_id == tpl_id: return true
	return false

func _tile_at_pos(x: float, y: float) -> Dictionary:
	return tiles.get(_key(int(floor(x / GD.TILE_SIZE)), int(floor(y / GD.TILE_SIZE))), {})

func _is_connected(gx1: int, gy1: int, dir: String) -> bool:
	var t1: Dictionary = tiles.get(_key(gx1, gy1), {})
	if t1.is_empty() or not (dir in t1.doors) or (dir in t1.blocked): return false
	var d: Dictionary = GD.DIRS[dir]
	var t2: Dictionary = tiles.get(_key(gx1 + d.dx, gy1 + d.dy), {})
	if t2.is_empty() or not (d.opp in t2.doors) or (d.opp in t2.blocked): return false
	return true

func _tile_dist(gx1: int, gy1: int, gx2: int, gy2: int) -> int:
	if gx1 == gx2 and gy1 == gy2: return 0
	var vis := {_key(gx1, gy1): true}
	var q := [{"gx": gx1, "gy": gy1, "d": 0}]
	while not q.is_empty():
		var cur: Dictionary = q.pop_front()
		for dir in GD.DIR_KEYS:
			if not _is_connected(cur.gx, cur.gy, dir): continue
			var nx: int = cur.gx + GD.DIRS[dir].dx
			var ny: int = cur.gy + GD.DIRS[dir].dy
			if nx == gx2 and ny == gy2: return cur.d + 1
			var nk := _key(nx, ny)
			if not vis.has(nk):
				vis[nk] = true; q.append({"gx": nx, "gy": ny, "d": cur.d + 1})
	return 999

func _resolve_walls(ent: Dictionary, r: float, is_hero: bool) -> bool:
	var gx := int(floor(ent.x / GD.TILE_SIZE))
	var gy := int(floor(ent.y / GD.TILE_SIZE))
	var t: Dictionary = tiles.get(_key(gx, gy), {})
	if t.is_empty(): return false
	var lx: float = ent.x - gx * GD.TILE_SIZE
	var ly: float = ent.y - gy * GD.TILE_SIZE
	var min_p := GD.WALL_THICK + r
	var max_p := GD.TILE_SIZE - GD.WALL_THICK - r
	var in_x := absf(lx - GD.TILE_SIZE * 0.5) < GD.DOOR_WIDTH * 0.5 - r * 0.4
	var in_y := absf(ly - GD.TILE_SIZE * 0.5) < GD.DOOR_WIDTH * 0.5 - r * 0.4
	var hit_wall := false
	if lx < min_p and not (in_y and _is_connected(gx, gy, "W")): ent.x = gx * GD.TILE_SIZE + min_p; hit_wall = true
	if lx > max_p and not (in_y and _is_connected(gx, gy, "E")): ent.x = gx * GD.TILE_SIZE + max_p; hit_wall = true
	if ly < min_p and not (in_x and _is_connected(gx, gy, "N")): ent.y = gy * GD.TILE_SIZE + min_p; hit_wall = true
	if ly > max_p and not (in_x and _is_connected(gx, gy, "S")): ent.y = gy * GD.TILE_SIZE + max_p; hit_wall = true
	return hit_wall

func _update_camera(delta: float) -> void:
	var alive := _alive_heroes()
	if alive.is_empty(): return
	var avg := Vector2.ZERO
	for h in alive: avg += Vector2(h.x, h.y)
	avg /= float(alive.size())
	cam.position = avg + Vector2(randf_range(-shake_amt, shake_amt), randf_range(-shake_amt, shake_amt))

func _refresh_hud() -> void:
	for c in squad_hbox.get_children(): c.queue_free()
	for h in squad:
		var p := _make_panel(h.color if h.state == "alive" else Color("#64748B"), Color(0.09, 0.11, 0.17, 0.94))
		p.custom_minimum_size = Vector2(126, 0)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		p.add_child(hb)

		# 角色手绘头像缩略图
		var avatar := TextureRect.new()
		avatar.texture = tex_chars.get(h.role)
		avatar.custom_minimum_size = Vector2(28, 28)
		avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(avatar)

		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(v)
		var l := Label.new()
		l.text = "%s %s" % [h.name, "阵亡" if h.state == "dead" else ("倒地%.1fs" % h.down_timer if h.state == "downed" else "%d/%d" % [int(h.hp), int(h.max_hp)])]
		l.add_theme_font_size_override("font_size", 11)
		v.add_child(l)
		var bar := _make_bar(h.color if h.state == "alive" else Color("#EF4444"))
		bar.max_value = h.max_hp; bar.value = h.hp
		bar.custom_minimum_size = Vector2(76, 8)
		v.add_child(bar)
		squad_hbox.add_child(p)

	goal_label.text = "已开新地: %d/4  |  %s" % [explored_count, "已持守印 ✓" if has_seal else "未取守印"]
	gaze_bar.value = giantess_gaze

func _end_game(win: bool, msg: String) -> void:
	game_over = true; victory = win
	result_title.text = "🎉 逃出酒神棋盘！" if win else "💀 小队覆没"
	result_title.add_theme_color_override("font_color", GD.COL_HEAL if win else GD.COL_DANGER)
	result_desc.text = msg
	result_panel.visible = true

# ==================== 2.5D 手绘 + 矢量 HUD 渲染 ====================
func _draw() -> void:
	# 1. 绘制酒馆木桌桌面大背景（替代纯黑底色）
	if tex_wood_bg:
		var cam_p := cam.position if cam else Vector2.ZERO
		var bg_rect := Rect2(cam_p.x - 1400, cam_p.y - 900, 2800, 1800)
		draw_texture_rect(tex_wood_bg, bg_rect, true, Color(0.55, 0.45, 0.38, 1.0))

	for k in tiles.keys():
		_draw_tile(tiles[k], 1.0)

	# 选牌时在棋盘原位绘制虚影预览！
	if draft_active and hovered_card_tpl != "":
		var ghost := {
			"gx": pending_draft.nx, "gy": pending_draft.ny,
			"tpl_id": hovered_card_tpl, "name": GD.TILE_TEMPLATES[hovered_card_tpl].name,
			"doors": GD.get_rotated_doors(GD.TILE_TEMPLATES[hovered_card_tpl].doors, GD.DIRS[pending_draft.dir].opp),
			"blocked": [], "enter_from": GD.DIRS[pending_draft.dir].opp,
			"mech": GD.TILE_TEMPLATES[hovered_card_tpl].mech, "mech_used": false, "mech_phase": "ready"
		}
		_draw_tile(ghost, 0.48)

	# 女巨人火区 & 警告手影
	for hz in hazard_zones:
		draw_circle(Vector2(hz.x, hz.y), hz.radius, Color(1.0, 0.33, 0.13, 0.32))
		draw_arc(Vector2(hz.x, hz.y), hz.radius, 0, TAU, 32, GD.COL_DANGER, 2.5)
	if giantess_hand.active:
		draw_circle(Vector2(giantess_hand.x, giantess_hand.y), 54.0, Color(0.99, 0.26, 0.49, 0.25))
		draw_arc(Vector2(giantess_hand.x, giantess_hand.y), 54.0 * (giantess_hand.timer / 3.0), 0, TAU, 32, GD.COL_ETHER, 3.5)

	# 炸药桶
	for b in barrels:
		if not b.alive: continue
		if tex_props.get("barrel"):
			draw_texture_rect(tex_props["barrel"], Rect2(b.x - 22, b.y - 22, 44, 44), false)
		else:
			draw_circle(Vector2(b.x, b.y), 16.0, GD.COL_DANGER)

	# 门框充能环
	if door_charge.key != "":
		var sp: PackedStringArray = door_charge.key.split(",")
		var gx := int(sp[0]); var gy := int(sp[1]); var dir: String = sp[2]
		var dp := Vector2(gx * GD.TILE_SIZE + GD.TILE_SIZE * 0.5 + GD.DIRS[dir].dx * (GD.TILE_SIZE * 0.5 - 14),
						  gy * GD.TILE_SIZE + GD.TILE_SIZE * 0.5 + GD.DIRS[dir].dy * (GD.TILE_SIZE * 0.5 - 14))
		draw_arc(dp, 24.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(door_charge.timer / 0.22, 0.0, 1.0), 24, GD.COL_ACCENT, 4.0)

	# 怪物 + 明牌冲锋箭头 + 破防状态
	for e in enemies:
		if not e.alive: continue
		if e.state == "windup":
			var p1 := Vector2(e.x, e.y)
			var p2: Vector2 = p1 + e.charge_dir * 185.0
			draw_line(p1, p2, Color(1.0, 0.25, 0.15, 0.72), 20.0)
		draw_circle(Vector2(e.x, e.y + 16), e.radius * 0.85, Color(0, 0, 0, 0.4))
		if tex_props.get("dragon"):
			var mod := Color.WHITE if e.hit_flash <= 0.0 else Color(2, 2, 2, 1)
			draw_texture_rect(tex_props["dragon"], Rect2(e.x - 30, e.y - 30, 60, 60), false, mod)
		else:
			draw_circle(Vector2(e.x, e.y), e.radius, GD.COL_DANGER)
		# 血条与破防标
		var bw := 58.0
		draw_rect(Rect2(e.x - bw * 0.5, e.y - 42, bw, 6), Color("#1E293B"))
		draw_rect(Rect2(e.x - bw * 0.5, e.y - 42, bw * (e.hp / e.max_hp), 6), GD.COL_DANGER if e.broken_timer <= 0.0 else GD.COL_ACCENT)
		var st := "破防!" if e.broken_timer > 0.0 else ("重甲" if e.armored else "")
		draw_string(ThemeDB.fallback_font, Vector2(e.x - 18, e.y - 46), st, HORIZONTAL_ALIGNMENT_CENTER, -1, 11, GD.COL_ACCENT)

	# 小队成员（优先使用 LPC 动画精灵切片 + 手绘武器道具）
	for h in squad:
		if h.state == "dead": continue
		draw_circle(Vector2(h.x, h.y + 18), 18.0, Color(0, 0, 0, 0.4))
		var lpc_tex: Texture2D = tex_chars.get("lpc_" + h.role)
		var mod := Color(0.5, 0.5, 0.5) if h.state == "downed" else Color.WHITE
		if lpc_tex:
			# LPC walk.png 标准为 9 列 x 4 行 (每格 64x64)，第 2 行(y=128)是朝下正面
			var frame_idx := int(Time.get_ticks_msec() / 140) % 8 if ptr.dir.length() > 0.05 else 0
			var src := Rect2(frame_idx * 64, 128, 64, 64)
			draw_texture_rect_region(lpc_tex, Rect2(h.x - 28, h.y - 34, 56, 56), src, mod)
		else:
			var t: Texture2D = tex_chars.get(h.role)
			if t:
				draw_texture_rect(t, Rect2(h.x - 23, h.y - 23, 46, 46), false, mod)
			else:
				draw_circle(Vector2(h.x, h.y), 14.0, h.color)
		# 绘制手绘武器小图标，增强职业辨识度
		var wtex: Texture2D = tex_items.get("shield" if h.role == "tank" else ("bow" if h.role == "archer" else ("staff" if h.role == "healer" else "dagger")))
		if wtex and h.state == "alive":
			draw_texture_rect(wtex, Rect2(h.x + 12, h.y - 10, 22, 22), false)
		if h.state == "downed":
			draw_arc(Vector2(h.x, h.y), 44.0, 0, TAU, 32, GD.COL_DANGER, 2.5)
			if h.rescue_prog > 0.0:
				draw_arc(Vector2(h.x, h.y), 38.0, -PI * 0.5, -PI * 0.5 + TAU * h.rescue_prog, 24, GD.COL_HEAL, 4.0)

	# 投射物与飘字
	for p in projectiles:
		draw_circle(Vector2(p.x, p.y), 5.0, GD.COL_ACCENT)
	for ef in effects:
		var c: Color = ef.color; c.a = clampf(ef.life, 0.0, 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(ef.x - 24, ef.y), ef.text, HORIZONTAL_ALIGNMENT_CENTER, -1, 13, c)

func _draw_tile(t: Dictionary, alpha: float) -> void:
	var x: float = t.gx * GD.TILE_SIZE
	var y: float = t.gy * GD.TILE_SIZE
	var cx: float = x + GD.TILE_SIZE * 0.5
	var cy: float = y + GD.TILE_SIZE * 0.5
	# 羊皮纸/绘本棋盘地板贴图 + 区域色调区分
	var tint := Color(0.95, 0.90, 0.82, alpha)
	if t.tpl_id == "start": tint = Color(1.0, 0.94, 0.84, alpha)
	elif t.tpl_id == "abyss_hall": tint = Color(0.72, 0.78, 0.88, alpha)
	elif t.tpl_id == "apothecary": tint = Color(0.76, 0.94, 0.84, alpha)
	elif t.tpl_id == "seal_hall": tint = Color(0.86, 0.72, 0.95, alpha)
	if tex_paper_bg:
		draw_texture_rect(tex_paper_bg, Rect2(x, y, GD.TILE_SIZE, GD.TILE_SIZE), false, tint)
	else:
		draw_rect(Rect2(x, y, GD.TILE_SIZE, GD.TILE_SIZE), Color("#2B2623", alpha))

	# 棋盘格线框
	var grid_col := Color(0.25, 0.18, 0.12, 0.22 * alpha)
	for i in range(1, 4):
		draw_line(Vector2(x + i * (GD.TILE_SIZE * 0.25), y), Vector2(x + i * (GD.TILE_SIZE * 0.25), y + GD.TILE_SIZE), grid_col, 1.5)
		draw_line(Vector2(x, y + i * (GD.TILE_SIZE * 0.25)), Vector2(x + GD.TILE_SIZE, y + i * (GD.TILE_SIZE * 0.25)), grid_col, 1.5)

	# 断崖深渊视觉
	if t.mech == "abyss":
		draw_rect(Rect2(x, y, GD.TILE_SIZE, 64), Color(0.03, 0.04, 0.06, 0.92 * alpha))
		draw_rect(Rect2(x, y + GD.TILE_SIZE - 64, GD.TILE_SIZE, 64), Color(0.03, 0.04, 0.06, 0.92 * alpha))

	# 特殊地标手绘道具贴图（篝火、宝箱、吊桥、逃生木门）
	if t.mech == "camp" and tex_props.get("campfire"):
		draw_texture_rect(tex_props["campfire"], Rect2(cx - 28, cy - 28, 56, 56), false, Color(1, 1, 1, alpha))
	elif t.mech == "chest" and not t.mech_used and tex_props.get("chest"):
		draw_texture_rect(tex_props["chest"], Rect2(cx - 24, cy - 24, 48, 48), false, Color(1, 1, 1, alpha))
	elif t.mech == "drawbridge" and tex_props.get("bridge"):
		draw_texture_rect(tex_props["bridge"], Rect2(cx - 64, cy - 44, 128, 88), false, Color(1, 1, 1, 0.85 * alpha))
	elif t.mech == "exit_gate" and tex_props.get("door_open"):
		draw_texture_rect(tex_props["door_open"], Rect2(cx - 32, cy - 32, 64, 64), false, Color(1, 1, 1, alpha))
	elif t.mech == "heal_pool":
		draw_circle(Vector2(cx, cy), 36.0, Color(0.13, 0.77, 0.36, 0.32 * alpha))
		draw_arc(Vector2(cx, cy), 36.0, 0, TAU, 28, Color("#4ADE80", alpha), 3.0)

	# 2.5D 手绘石墙（带顶面高光厚度）
	var half := GD.TILE_SIZE * 0.5
	var hd := GD.DOOR_WIDTH * 0.5
	var wcol := Color("#57534E", alpha)
	var wtop := Color("#78716C", alpha)
	for dir in GD.DIR_KEYS:
		var open: bool = (dir in t.doors) and not (dir in t.blocked)
		if dir == "N":
			if open:
				draw_rect(Rect2(x, y, half - hd, GD.WALL_THICK), wcol)
				draw_rect(Rect2(x, y, half - hd, 7), wtop)
				draw_rect(Rect2(x + half + hd, y, half - hd, GD.WALL_THICK), wcol)
				draw_rect(Rect2(x + half + hd, y, half - hd, 7), wtop)
				_draw_open_hint(t, "N", Rect2(x + half - hd, y, GD.DOOR_WIDTH, GD.WALL_THICK), alpha)
			else:
				draw_rect(Rect2(x, y, GD.TILE_SIZE, GD.WALL_THICK), wcol)
				draw_rect(Rect2(x, y, GD.TILE_SIZE, 7), wtop)
		elif dir == "S":
			if open:
				draw_rect(Rect2(x, y + GD.TILE_SIZE - GD.WALL_THICK, half - hd, GD.WALL_THICK), wcol)
				draw_rect(Rect2(x + half + hd, y + GD.TILE_SIZE - GD.WALL_THICK, half - hd, GD.WALL_THICK), wcol)
				_draw_open_hint(t, "S", Rect2(x + half - hd, y + GD.TILE_SIZE - GD.WALL_THICK, GD.DOOR_WIDTH, GD.WALL_THICK), alpha)
			else: draw_rect(Rect2(x, y + GD.TILE_SIZE - GD.WALL_THICK, GD.TILE_SIZE, GD.WALL_THICK), wcol)
		elif dir == "W":
			if open:
				draw_rect(Rect2(x, y, GD.WALL_THICK, half - hd), wcol)
				draw_rect(Rect2(x, y + half + hd, GD.WALL_THICK, half - hd), wcol)
				_draw_open_hint(t, "W", Rect2(x, y + half - hd, GD.WALL_THICK, GD.DOOR_WIDTH), alpha)
			else: draw_rect(Rect2(x, y, GD.WALL_THICK, GD.TILE_SIZE), wcol)
		elif dir == "E":
			if open:
				draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y, GD.WALL_THICK, half - hd), wcol)
				draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y + half + hd, GD.WALL_THICK, half - hd), wcol)
				_draw_open_hint(t, "E", Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y + half - hd, GD.WALL_THICK, GD.DOOR_WIDTH), alpha)
			else: draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y, GD.WALL_THICK, GD.TILE_SIZE), wcol)

	draw_string(ThemeDB.fallback_font, Vector2(x + 28, y + 42), t.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.98, 0.92, 0.80, 0.55 * alpha))

func _draw_open_hint(t: Dictionary, dir: String, r: Rect2, alpha: float) -> void:
	var nx: int = t.gx + GD.DIRS[dir].dx
	var ny: int = t.gy + GD.DIRS[dir].dy
	if not tiles.has(_key(nx, ny)):
		draw_rect(r, Color(GD.COL_ACCENT.r, GD.COL_ACCENT.g, GD.COL_ACCENT.b, 0.45 * alpha))
