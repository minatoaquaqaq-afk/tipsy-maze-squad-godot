extends Node2D

const GD := preload("res://scripts/GameData.gd")
const AudioMgr := preload("res://scripts/AudioManager.gd")
const World3DClass := preload("res://scripts/World25D.gd")

# ==================== 资源缓存 ====================
var tex_chars := {}
var hero_anims := {} # role -> {walk:[], skill:[], hurt:[], death:[]}
var tex_portraits := {}
var tex_props := {}
var tex_items := {}
var tex_giantess := {}
var tex_wood_bg: Texture2D
var tex_paper_bg: Texture2D
var tex_ui_bg: Texture2D
var tex_terrain_atlas: Texture2D
var frames_giantess_hand: Array = []
var frames_giantess_foot: Array = []
var giantess_anim_fx := {"active": false, "kind": "hand", "x": 0.0, "y": 0.0, "timer": 0.0, "dur": 1.35}
var giantess_avatar_rect: TextureRect
var audio_mgr: AudioMgr
var world3d: World3DClass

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

	world3d = World3DClass.new()
	add_child(world3d)
	world3d.setup(tex_wood_bg, tex_paper_bg, tex_props.get("wall_h"))

	_build_ui()
	start_game("full_run")

func _load_textures() -> void:
	tex_chars["tank"] = _safe_load("res://assets/sprites/chars/hero_tank.png")
	tex_chars["archer"] = _safe_load("res://assets/sprites/chars/hero_archer.png")
	tex_chars["healer"] = _safe_load("res://assets/sprites/chars/hero_healer.png")
	tex_chars["scout"] = _safe_load("res://assets/sprites/chars/hero_scout.png")

	tex_portraits["tank"] = _safe_load("res://assets/ui/portrait_tank.png")
	tex_portraits["archer"] = _safe_load("res://assets/ui/portrait_archer.png")
	tex_portraits["healer"] = _safe_load("res://assets/ui/portrait_healer.png")
	tex_portraits["scout"] = _safe_load("res://assets/ui/portrait_scout.png")
	tex_ui_bg = _safe_load("res://assets/ui/ui_panel_9slice.png")
	tex_props["ui_card"] = _safe_load("res://assets/ui/ui_card_9slice.png")
	tex_props["wall_h"] = _safe_load("res://assets/sprites/props/wall_stone_h.png")
	tex_props["rug"] = _safe_load("res://assets/sprites/props/prop_rug.png")

	tex_props["dragon"] = _safe_load("res://assets/sprites/props/enemy_ironhorn.png")
	tex_props["hound"] = _safe_load("res://assets/sprites/props/enemy_hound.png")
	tex_props["crossbow"] = _safe_load("res://assets/sprites/props/enemy_crossbow.png")
	tex_props["barrel"] = _safe_load("res://assets/sprites/props/barrel.png")
	tex_props["chest"] = _safe_load("res://assets/sprites/props/chest.png")
	tex_props["campfire"] = _safe_load("res://assets/sprites/props/campfire.png")
	tex_props["bridge"] = _safe_load("res://assets/sprites/props/bridge.png")
	tex_props["door_closed"] = _safe_load("res://assets/sprites/props/door_closed.png")
	tex_props["door_open"] = _safe_load("res://assets/sprites/props/door_open.png")

	tex_items["hammer"] = _safe_load("res://assets/sprites/items/weapon_hammer.png")
	tex_items["shield"] = _safe_load("res://assets/sprites/items/shield_curved.png")
	tex_items["bow"] = _safe_load("res://assets/sprites/items/weapon_bow.png")
	tex_items["arrow"] = _safe_load("res://assets/sprites/items/weapon_arrow.png")
	tex_props["ui_panel"] = _safe_load("res://assets/ui/panel-001.png")
	tex_props["crate"] = _safe_load("res://assets/sprites/props/crate.png")
	tex_items["dagger"] = _safe_load("res://assets/sprites/items/weapon_dagger.png")
	tex_wood_bg = _safe_load("res://assets/sprites/props/table_bg.png")
	tex_paper_bg = _safe_load("res://assets/sprites/props/floor_stone.png")
	tex_terrain_atlas = _safe_load("res://assets/sprites/tiles/terrain_atlas.png")
	var feilu_tex := _safe_load("res://assets/ui/feilu_portrait.png")
	for k in ["laughing", "proud", "excited", "annoyed", "surprised"]:
		tex_giantess[k] = feilu_tex

	frames_giantess_hand.clear()
	frames_giantess_foot.clear()
	for i in range(18):
		var hf := _safe_load("res://assets/vfx/giantess_hand/frame_%02d.png" % i)
		if hf: frames_giantess_hand.append(hf)
		var ff := _safe_load("res://assets/vfx/giantess_foot/frame_%02d.png" % i)
		if ff: frames_giantess_foot.append(ff)

	# 4 名英雄 + 怪物同人设 2x2 精灵表动作帧加载（walk_0/1, skill_0, hurt_0）
	for unit_key in ["tank", "archer", "healer", "scout", "ironhorn", "hound"]:
		hero_anims[unit_key] = {}
		for lbl in ["walk_0", "walk_1", "skill_0", "hurt_0"]:
			var ft := _safe_load("res://assets/sprites/chars/anims/%s/%s.png" % [unit_key, lbl])
			if ft: hero_anims[unit_key][lbl] = ft

func _safe_load(path: String) -> Texture2D:
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img and not img.is_empty():
			return ImageTexture.create_from_image(img)
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	return null

# ==================== Steam PC 端 UE 规范 HUD ====================
func _build_ui() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root)

	# 1. 左上角：紧凑小队状态簇（不超过屏幕 32% 宽度，留出中心 75% 视野）
	squad_hbox = HBoxContainer.new()
	squad_hbox.set_anchors_preset(Control.PRESET_TOP_LEFT)
	squad_hbox.offset_left = 18
	squad_hbox.offset_top = 16
	squad_hbox.offset_right = 520
	squad_hbox.offset_bottom = 78
	squad_hbox.add_theme_constant_override("separation", 8)
	squad_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(squad_hbox)

	# 2. 顶部居中：单行极简进度胶囊（探索 + 守印 + 绯露兴致槽）
	var goal_panel := _make_panel(GD.COL_ACCENT, Color(0.08, 0.07, 0.10, 0.92))
	goal_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	goal_panel.offset_left = -195
	goal_panel.offset_right = 195
	goal_panel.offset_top = 16
	goal_panel.offset_bottom = 66
	goal_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(goal_panel)

	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 4)
	goal_panel.add_child(gv)
	goal_label = Label.new()
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal_label.add_theme_font_size_override("font_size", 13)
	goal_label.add_theme_color_override("font_color", GD.COL_ACCENT)
	gv.add_child(goal_label)

	var gaze_hb := HBoxContainer.new()
	gaze_hb.add_theme_constant_override("separation", 8)
	gv.add_child(gaze_hb)
	var gaze_lbl := Label.new()
	gaze_lbl.text = "🍷 绯露兴致"
	gaze_lbl.add_theme_font_size_override("font_size", 11)
	gaze_lbl.add_theme_color_override("font_color", GD.COL_ETHER)
	gaze_hb.add_child(gaze_lbl)

	gaze_bar = _make_bar(GD.COL_ETHER)
	gaze_bar.max_value = 100
	gaze_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gaze_bar.custom_minimum_size = Vector2(210, 10)
	gaze_hb.add_child(gaze_bar)

	# 3. 右上角：紧凑型绯露徽章 + 可折叠测试菜单（不占战斗视野）
	var top_right := VBoxContainer.new()
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.offset_left = -220
	top_right.offset_right = -18
	top_right.offset_top = 16
	top_right.offset_bottom = 260
	top_right.add_theme_constant_override("separation", 6)
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_right)

	var tr_head := HBoxContainer.new()
	tr_head.alignment = BoxContainer.ALIGNMENT_END
	tr_head.add_theme_constant_override("separation", 8)
	top_right.add_child(tr_head)

	var debug_menu := VBoxContainer.new()
	debug_menu.visible = false
	debug_menu.add_theme_constant_override("separation", 4)

	var btn_gear := _make_zui_button("⚙ 快捷测试", Color("#94A3B8"))
	btn_gear.pressed.connect(func(): debug_menu.visible = not debug_menu.visible)
	tr_head.add_child(btn_gear)

	giantess_avatar_rect = TextureRect.new()
	giantess_avatar_rect.texture = tex_giantess.get("laughing")
	giantess_avatar_rect.custom_minimum_size = Vector2(72, 72)
	giantess_avatar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	giantess_avatar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	giantess_avatar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_head.add_child(giantess_avatar_rect)

	top_right.add_child(debug_menu)
	var btn_full := _make_zui_button("完整一局(起点)", GD.COL_ICE)
	btn_full.pressed.connect(func(): debug_menu.visible = false; start_game("full_run"))
	debug_menu.add_child(btn_full)
	var btn_eureka := _make_zui_button("地形杀(深渊+炸桶)", GD.COL_ACCENT)
	btn_eureka.pressed.connect(func(): debug_menu.visible = false; start_game("eureka_test"))
	debug_menu.add_child(btn_eureka)
	var btn_boss := _make_zui_button("守印Boss直面战", GD.COL_ETHER)
	btn_boss.pressed.connect(func(): debug_menu.visible = false; start_game("boss_test"))
	debug_menu.add_child(btn_boss)

	# 女巨人轻量化气泡（紧贴右上角徽章左侧，不挡中央迷宫）
	giantess_panel = _make_panel(GD.COL_ETHER, Color(0.14, 0.07, 0.13, 0.94))
	giantess_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	giantess_panel.offset_left = -520
	giantess_panel.offset_right = -110
	giantess_panel.offset_top = 78
	giantess_panel.offset_bottom = 128
	giantess_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(giantess_panel)

	giantess_label = Label.new()
	giantess_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	giantess_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	giantess_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	giantess_label.add_theme_font_size_override("font_size", 13)
	giantess_label.add_theme_color_override("font_color", Color("#FFF1F2"))
	giantess_panel.add_child(giantess_label)

	# 4. 底部常态操作提示条（Steam PC 玩家直觉指引）
	var tip_lbl := Label.new()
	tip_lbl.text = "左键拖动：移动小队  |  松手：自动触发空间技  |  顶住黄门：三选一拼图（支持快捷键 1 / 2 / 3 · 右键收起）"
	tip_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	tip_lbl.offset_top = -30
	tip_lbl.offset_bottom = -8
	tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_lbl.add_theme_font_size_override("font_size", 11)
	tip_lbl.add_theme_color_override("font_color", Color(0.85, 0.80, 0.72, 0.68))
	tip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tip_lbl)

	# 底部流畅选牌栏（紧凑居中 + 清晰暗金边框 + 不裁切任何按钮）
	draft_bar = _make_panel(GD.COL_ACCENT, Color(0.08, 0.07, 0.10, 0.96))
	draft_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	draft_bar.offset_left = -460
	draft_bar.offset_right = 460
	draft_bar.offset_top = -188
	draft_bar.offset_bottom = -36
	draft_bar.visible = false
	root.add_child(draft_bar)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	draft_bar.add_child(dv)

	var dhead := HBoxContainer.new()
	dhead.add_theme_constant_override("separation", 10)
	dv.add_child(dhead)
	draft_hint_label = Label.new()
	draft_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	draft_hint_label.add_theme_font_size_override("font_size", 14)
	draft_hint_label.add_theme_color_override("font_color", GD.COL_ACCENT)
	dhead.add_child(draft_hint_label)

	var cancel_btn := _make_zui_button("收起 [ESC / 右键]", Color("#94A3B8"))
	cancel_btn.custom_minimum_size = Vector2(130, 28)
	cancel_btn.pressed.connect(_cancel_draft)
	dhead.add_child(cancel_btn)

	draft_cards_hbox = HBoxContainer.new()
	draft_cards_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	draft_cards_hbox.add_theme_constant_override("separation", 12)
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
	if tex_ui_bg:
		var sbt := StyleBoxTexture.new()
		sbt.texture = tex_ui_bg
		sbt.texture_margin_left = 36
		sbt.texture_margin_top = 36
		sbt.texture_margin_right = 36
		sbt.texture_margin_bottom = 36
		sbt.modulate_color = border_col.lerp(Color.WHITE, 0.72) if border_col != GD.COL_PANEL_BG else Color.WHITE
		sbt.set_content_margin_all(12)
		p.add_theme_stylebox_override("panel", sbt)
		return p
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.10, 0.94) if bg_col == GD.COL_PANEL_BG else bg_col
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.corner_radius_top_left = 10
	sb.corner_radius_bottom_right = 10
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 8
	sb.set_content_margin_all(8)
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
	if world3d: world3d.clear_world()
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
		"has_hammer": false, "hit_flash": 0.0,
		"anim_state": "idle", "anim_timer": 0.0
	}

func _make_enemy(etype: String, gx: int, gy: int) -> Dictionary:
	var cx := gx * GD.TILE_SIZE + GD.TILE_SIZE * 0.5
	var cy := gy * GD.TILE_SIZE + GD.TILE_SIZE * 0.5
	var is_boss := (etype == "seal_boss")
	var is_hound := (etype == "hound")
	var is_crossbow := (etype == "crossbow")
	return {
		"type": etype,
		"name": "酒窖守卫" if is_boss else ("微醺猎犬" if is_hound else ("酒窖弩手" if is_crossbow else "铁角牛")),
		"home_gx": gx, "home_gy": gy,
		"x": cx + (randf_range(-36, 36) if is_hound else 0.0),
		"y": cy + (randf_range(-36, 36) if is_hound else 0.0),
		"vx": 0.0, "vy": 0.0,
		"max_hp": 580.0 if is_boss else (95.0 if is_hound else (140.0 if is_crossbow else 300.0)),
		"hp": 580.0 if is_boss else (95.0 if is_hound else (140.0 if is_crossbow else 300.0)),
		"atk": 40.0 if is_boss else (18.0 if is_hound else (28.0 if is_crossbow else 30.0)),
		"speed": 96.0 if is_boss else (178.0 if is_hound else (75.0 if is_crossbow else 128.0)),
		"radius": 28.0 if is_boss else (16.0 if is_hound else (20.0 if is_crossbow else 24.0)),
		"chase_tiles": 2 if is_boss else (4 if is_hound else (2 if is_crossbow else 2)),
		"armored": (not is_hound and not is_crossbow), # 仅重甲牛与Boss正面减伤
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
		if tpl["enemy"] == "seal_boss":
			enemies.append(_make_enemy("crossbow", gx, gy))
			var h1 := _make_enemy("hound", gx, gy)
			h1.x += 45.0
			enemies.append(h1)
	elif tpl_id in ["crossroad", "barrel_room", "rockfall"]:
		if randf() < 0.65:
			for _hi in range(2):
				enemies.append(_make_enemy("hound", gx, gy))
		else:
			enemies.append(_make_enemy("crossbow", gx, gy))
	if tpl["mech"] == "barrel" or tpl["mech"] == "boss_arena":
		barrels.append({"x": cx - 72, "y": cy - 68, "alive": true})
		barrels.append({"x": cx + 72, "y": cy + 68, "alive": true})
	return tile

# ==================== 输入控制（单手拖动 + Steam 快捷键 1/2/3 & 右键/ESC 取消） ====================
func _unhandled_input(event: InputEvent) -> void:
	if game_over:
		return
	if draft_active:
		if event is InputEventKey and event.pressed and not event.echo:
			var dkey: String = str(pending_draft.get("key", ""))
			var picks: Array = saved_drafts.get(dkey, [])
			if event.keycode == KEY_1 and picks.size() >= 1:
				_confirm_draft(picks[0]); return
			elif event.keycode == KEY_2 and picks.size() >= 2:
				_confirm_draft(picks[1]); return
			elif event.keycode == KEY_3 and picks.size() >= 3:
				_confirm_draft(picks[2]); return
			elif event.keycode == KEY_ESCAPE:
				_cancel_draft(); return
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_cancel_draft(); return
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
	if world3d:
		world3d.sync_tiles(tiles, tex_props)
		world3d.sync_ghost(draft_active, pending_draft, hovered_card_tpl, tex_props)
		var t_now := Time.get_ticks_msec() * 0.001
		var moving_now: bool = bool(ptr.active) and (ptr.dir as Vector2).length() > 0.05
		var flip_x: bool = moving_now and (ptr.dir as Vector2).x < -0.1
		world3d.sync_actors(squad, enemies, barrels, projectiles, hazard_zones,
			tex_chars, hero_anims, tex_props, tex_items, moving_now, flip_x, t_now, cam.position)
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
		h.anim_timer = maxf(0.0, float(h.get("anim_timer", 0.0)) - dt)
		if float(h.anim_timer) <= 0.0:
			h.anim_state = "walk" if is_moving else "idle"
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
		if not worst.is_empty() and worst_pct < 0.88 and Vector2(worst.x - h.x, worst.y - h.y).length() <= h.range:
			worst.hp = minf(worst.max_hp, worst.hp + h.atk)
			h.cd = h.max_cd
			h.anim_state = "skill"; h.anim_timer = 0.55
			_spawn_effect(worst.x, worst.y, GD.COL_HEAL, "+%d" % int(h.atk))
			return
		# 队友血量健康时：药师朝正在蓄力/靠近的怪物投掷【滑溜油瓶】，引诱敌方蓄力失控或滑入深渊！
		for e in enemies:
			if e.alive and Vector2(e.x - h.x, e.y - h.y).length() <= h.range:
				h.cd = 4.2
				h.anim_state = "skill"; h.anim_timer = 0.55
				hazard_zones.append({"x": e.x, "y": e.y, "radius": 46.0, "life": 6.5, "oil": true})
				_spawn_effect(e.x, e.y - 16, GD.COL_ACCENT, "滑溜油瓶!")
				return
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
					h.anim_state = "skill"; h.anim_timer = 0.55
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
		# 平衡调整：重盾猛击冷却拉长至 5.5s 且仅在侧翼/背后角度才能打出强力击退（正面硬顶重甲怪不再无限盾反！）
		if h.knock_cd <= 0.0:
			var push_dir := Vector2(target.x - squad_center.x, target.y - squad_center.y).normalized()
			if push_dir.length() < 0.1: push_dir = Vector2.RIGHT
			var enemy_facing: Vector2 = (target.charge_dir as Vector2).normalized()
			var is_flank: bool = push_dir.dot(enemy_facing) > -0.45 # 绕侧或背后
			if not target.armored or target.broken_timer > 0.0 or is_flank:
				h.knock_cd = 5.5
				target.vx += push_dir.x * 520.0
				target.vy += push_dir.y * 520.0
				shake_amt = 6.0
				audio_mgr.play_sfx_keyword("place")
				_spawn_effect(target.x, target.y - 20, GD.COL_ACCENT, "绕侧重盾撞飞!")
				_damage_enemy(target, h.atk * (2.5 if target.stun_timer > 0.0 else 1.0))
				h.cd = h.max_cd
				h.anim_state = "skill"; h.anim_timer = 0.6
			elif h.cd <= 0.0:
				_spawn_effect(target.x, target.y - 20, Color("#94A3B8"), "正面被弹开! 需绕侧或炸桶!")
				_damage_enemy(target, h.atk * 0.4)
				h.cd = h.max_cd
		elif h.cd <= 0.0:
			_damage_enemy(target, h.atk)
			h.cd = h.max_cd
			h.anim_state = "skill"; h.anim_timer = 0.45
	elif h.role == "archer" and h.cd <= 0.0:
		projectiles.append({"x": h.x, "y": h.y, "target_enemy": target, "dmg": h.atk, "speed": 450.0})
		h.cd = h.max_cd
		h.anim_state = "skill"; h.anim_timer = 0.5
	elif h.role == "scout" and h.cd <= 0.0:
		# 斥候【隔空钩爪】：若与敌人之间隔着深渊或火区，松手直接把敌人拽进陷阱！
		var ht := _tile_at_pos(h.x, h.y)
		var et := _tile_at_pos(target.x, target.y)
		var can_hook_abyss: bool = (not ht.is_empty() and ht.mech == "abyss") or (not et.is_empty() and et.mech == "abyss")
		if h.knock_cd <= 0.0 and (can_hook_abyss or not hazard_zones.is_empty()):
			h.knock_cd = 4.5
			var pull_dir := Vector2(h.x - target.x, h.y - target.y).normalized()
			target.vx += pull_dir.x * 500.0
			target.vy += pull_dir.y * 500.0
			_spawn_effect(target.x, target.y - 22, GD.COL_ETHER, "钩爪拖拽!")
		_damage_enemy(target, h.atk * 1.4)
		h.cd = h.max_cd
		h.anim_state = "skill"; h.anim_timer = 0.5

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
	h.anim_state = "hurt"; h.anim_timer = 0.42
	_spawn_effect(h.x, h.y - 12, GD.COL_DANGER, "-%d" % int(dmg))
	if h.hp <= 0.0:
		h.hp = 0.0
		if h.revived:
			h.state = "dead"
			h.anim_state = "death"; h.anim_timer = 0.8
		else:
			h.state = "downed"
			h.anim_state = "death"; h.anim_timer = 0.8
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
			var is_ranged: bool = (e.type == "crossbow")
			var is_hound: bool = (e.type == "hound")
			if is_ranged and min_d < 260.0 and e.atk_cd <= 0.0:
				e.state = "windup"
				e.state_timer = 1.85
				e.charge_dir = Vector2(target.x - e.x, target.y - e.y).normalized()
			elif not is_ranged and not is_hound and min_d < 190.0 and min_d > 50.0 and e.atk_cd <= 0.0:
				e.state = "windup"
				e.state_timer = 1.65
				e.charge_dir = Vector2(target.x - e.x, target.y - e.y).normalized()
			else:
				var dir := Vector2(target.x - e.x, target.y - e.y).normalized()
				var spd: float = e.speed * (-0.5 if (is_ranged and min_d < 110.0) else 1.0)
				e.x += dir.x * spd * dt
				e.y += dir.y * spd * dt
				if min_d < e.radius + 16.0 and e.atk_cd <= 0.0:
					_damage_hero(target, e.atk)
					e.atk_cd = 0.85 if is_hound else 1.3
		elif e.state == "windup":
			e.state_timer -= dt
			if e.state_timer <= 0.0:
				if e.type == "crossbow":
					var shot_end: Vector2 = Vector2(e.x, e.y) + (e.charge_dir as Vector2) * 280.0
					_spawn_effect(e.x, e.y - 16, GD.COL_ETHER, "穿刺冷箭!")
					for h in alive:
						var hp := Vector2(h.x, h.y)
						var dist_seg := Geometry2D.get_closest_point_to_segment(hp, Vector2(e.x, e.y), shot_end).distance_to(hp)
						if dist_seg < 22.0:
							_damage_hero(h, e.atk)
					for other in enemies:
						if other != e and other.alive:
							var op := Vector2(other.x, other.y)
							if Geometry2D.get_closest_point_to_segment(op, Vector2(e.x, e.y), shot_end).distance_to(op) < other.radius + 8.0:
								_break_armor(other, "冷箭穿甲")
								_damage_enemy(other, 75.0)
					e.state = "chase"
					e.atk_cd = 2.2
				else:
					e.state = "charge"
					e.state_timer = 0.48
		elif e.state == "charge":
			e.state_timer -= dt
			e.x += e.charge_dir.x * 380.0 * dt
			e.y += e.charge_dir.y * 380.0 * dt
			if _check_abyss_fall(e): continue
			if _resolve_walls(e, e.radius, false):
				# 削弱无脑自撞墙：自己冲锋撞墙不再直接破防大残，而是震落碎石反伤附近英雄！逼玩家主动用盾卫撞飞、炸桶、落石或猎犬/弩手配合
				e.state_timer = 0.0
				e.state = "chase"
				e.atk_cd = 1.4
				shake_amt = 8.0
				_spawn_effect(e.x, e.y - 24, Color("#94A3B8"), "重甲弹墙!")
				for h in alive:
					if Vector2(h.x - e.x, h.y - e.y).length() < 68.0:
						_damage_hero(h, 14.0)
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

		# 踩中女巨人火区持续破防灼烧；踩中滑溜油瓶冲锋速度翻倍失控
		for hz in hazard_zones:
			if Vector2(e.x - hz.x, e.y - hz.y).length() <= hz.radius:
				if bool(hz.get("oil", false)):
					if e.state == "charge":
						e.x += e.charge_dir.x * 260.0 * dt
						e.y += e.charge_dir.y * 260.0 * dt
				else:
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
			var all_ok := not alive.is_empty()
			var on_bridge := 0
			for h in alive:
				var ht := _tile_at_pos(h.x, h.y)
				if ht.is_empty(): all_ok = false; break
				if ht.gx == t.gx and ht.gy == t.gy:
					on_bridge += 1
					var lx: float = h.x - t.gx * GD.TILE_SIZE
					var ly: float = h.y - t.gy * GD.TILE_SIZE
					if enter_dir == "W" and lx <= GD.TILE_SIZE * 0.65: all_ok = false
					if enter_dir == "E" and lx >= GD.TILE_SIZE * 0.35: all_ok = false
					if enter_dir == "N" and ly <= GD.TILE_SIZE * 0.65: all_ok = false
					if enter_dir == "S" and ly >= GD.TILE_SIZE * 0.35: all_ok = false
				else:
					all_ok = false
					break
			if all_ok and on_bridge == alive.size():
				t.mech_used = true
				t.blocked.append(enter_dir)
				if world3d: world3d.mark_tile_dirty(k)
				_spawn_effect(cx, cy, GD.COL_ICE, "吊桥升起! 追兵被截断!")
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
		var action_kind := "foot" if (randi() % 2 == 0) else "hand"
		giantess_hand = {"active": true, "kind": action_kind, "x": h.x + randf_range(-40, 40), "y": h.y + randf_range(-40, 40), "timer": 3.0, "phase": "warn"}
		_say_giantess(GD.GIANTESS_LINES["gaze_warn"][randi() % GD.GIANTESS_LINES["gaze_warn"].size()], 4.0)

	if giantess_hand.active:
		giantess_hand.timer -= dt
		if giantess_hand.timer <= 0.0:
			var kind: String = str(giantess_hand.get("kind", "hand"))
			var gx: float = float(giantess_hand.x)
			var gy: float = float(giantess_hand.y)
			giantess_hand.active = false
			giantess_anim_fx = {"active": true, "kind": kind, "x": gx, "y": gy, "timer": 0.0, "dur": 1.35}
			shake_amt = 12.0 if kind == "foot" else 8.0
			audio_mgr.play_sfx_keyword("place")
			if kind == "foot":
				# 赤足踩踏：踩出石裂余烬陷阱 + 范围破防冲击
				hazard_zones.append({"x": gx, "y": gy, "radius": 62.0, "life": 16.0})
				_spawn_effect(gx, gy, GD.COL_ETHER, "绯露踩出陷阱!")
				for e in enemies:
					if e.alive and Vector2(e.x - gx, e.y - gy).length() < 80.0:
						_break_armor(e, "巨足震裂")
						_damage_enemy(e, 95.0)
				for h in _alive_heroes():
					if Vector2(h.x - gx, h.y - gy).length() < 62.0:
						_damage_hero(h, 26.0)
			else:
				# 纤手撒机关：洒下火酒区域 + 额外炸药桶
				hazard_zones.append({"x": gx, "y": gy, "radius": 52.0, "life": 14.0})
				barrels.append({"x": gx + randf_range(-28, 28), "y": gy + randf_range(-28, 28), "alive": true})
				_spawn_effect(gx, gy, GD.COL_ETHER, "绯露撒下火酒与炸桶!")
				for h in _alive_heroes():
					if Vector2(h.x - gx, h.y - gy).length() < 54.0:
						_damage_hero(h, 18.0)

	if giantess_anim_fx.active:
		giantess_anim_fx.timer = float(giantess_anim_fx.timer) + dt
		if float(giantess_anim_fx.timer) >= float(giantess_anim_fx.dur):
			giantess_anim_fx.active = false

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
	var idx_i := 0
	for tpl_id in saved_drafts[dkey]:
		idx_i += 1
		var tpl: Dictionary = GD.TILE_TEMPLATES[tpl_id]
		var tag_t: String = str(tpl.tag_type)
		var accent: Color = GD.COL_HEAL if tag_t == "safe" else (GD.COL_ETHER if tag_t == "deadend" else (GD.COL_ACCENT if tag_t == "goal" else Color("#EA580C")))

		var card := Button.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(260, 108)
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.text = "[%d] %s  ·  %s\n%s\n代价：%s" % [idx_i, tpl.name, tpl.tag, tpl.desc, tpl.cost]
		card.add_theme_font_size_override("font_size", 12)
		card.add_theme_color_override("font_color", Color("#F5EFE6"))
		card.add_theme_color_override("font_hover_color", Color("#FFFFFF"))

		var card_tex: Texture2D = tex_props.get("ui_card")
		if card_tex:
			var norm_t := StyleBoxTexture.new()
			norm_t.texture = card_tex
			norm_t.texture_margin_left = 28; norm_t.texture_margin_top = 28
			norm_t.texture_margin_right = 28; norm_t.texture_margin_bottom = 28
			norm_t.modulate_color = accent.lerp(Color(0.85, 0.85, 0.88), 0.7)
			norm_t.set_content_margin_all(14)
			var hov_t := norm_t.duplicate()
			hov_t.modulate_color = accent.lerp(Color.WHITE, 0.5)
			card.add_theme_stylebox_override("normal", norm_t)
			card.add_theme_stylebox_override("hover", hov_t)
			card.add_theme_stylebox_override("pressed", hov_t)
		else:
			var norm := StyleBoxFlat.new()
			norm.bg_color = Color(0.11, 0.10, 0.14, 0.96)
			norm.border_color = accent.darkened(0.25)
			norm.set_border_width_all(2)
			norm.corner_radius_top_left = 8
			norm.corner_radius_bottom_right = 8
			norm.set_content_margin_all(10)
			var hov := norm.duplicate()
			hov.bg_color = Color(0.18, 0.15, 0.22, 0.98)
			hov.border_color = accent
			hov.set_border_width_all(3)
			card.add_theme_stylebox_override("normal", norm)
			card.add_theme_stylebox_override("hover", hov)
			card.add_theme_stylebox_override("pressed", hov)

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

		# M88 角色半身立绘头像
		var avatar := TextureRect.new()
		avatar.texture = tex_portraits.get(h.role, tex_chars.get(h.role))
		avatar.custom_minimum_size = Vector2(36, 36)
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

# ==================== 2.5D 透视由 World25D 渲染；2D 层投影世界空间图标/血条/门框指示/飘字 ====================
func _draw() -> void:
	if world3d and world3d.cam3d:
		var cam3d := world3d.cam3d
		var scr_off := cam.position - get_viewport_rect().size * 0.5

		# 1. 房间名称与未探索门框高亮图标
		for k in tiles.keys():
			var t: Dictionary = tiles[k]
			var cx: float = float(t.gx) * GD.TILE_SIZE + GD.TILE_SIZE * 0.5
			var cy: float = float(t.gy) * GD.TILE_SIZE + GD.TILE_SIZE * 0.5
			var rw := Vector3(cx * world3d.S3D, 0.15, (cy - GD.TILE_SIZE * 0.36) * world3d.S3D)
			if not cam3d.is_position_behind(rw):
				var rp := scr_off + cam3d.unproject_position(rw)
				draw_string(ThemeDB.fallback_font, rp - Vector2(40, 0), str(t.name), HORIZONTAL_ALIGNMENT_CENTER, 80, 11, Color(0.95, 0.88, 0.72, 0.65))

			for dir in t.doors:
				if dir in t.blocked: continue
				var nx: int = t.gx + GD.DIRS[dir].dx
				var ny: int = t.gy + GD.DIRS[dir].dy
				if tiles.has(_key(nx, ny)): continue
				var dx: float = cx + float(GD.DIRS[dir].dx) * (GD.TILE_SIZE * 0.45)
				var dy: float = cy + float(GD.DIRS[dir].dy) * (GD.TILE_SIZE * 0.45)
				var dw := Vector3(dx * world3d.S3D, 0.45, dy * world3d.S3D)
				if not cam3d.is_position_behind(dw):
					var dp := scr_off + cam3d.unproject_position(dw)
					draw_circle(dp, 14.0, Color(0.96, 0.68, 0.10, 0.25))
					draw_arc(dp, 14.0, 0, TAU, 20, GD.COL_ACCENT, 2.0)
					draw_string(ThemeDB.fallback_font, dp + Vector2(-18, 4), "开路", HORIZONTAL_ALIGNMENT_CENTER, 36, 10, GD.COL_ACCENT)

		# 2. 顶门充能进度环
		if door_charge.key != "":
			var sp: PackedStringArray = str(door_charge.key).split(",")
			var gx := int(sp[0]); var gy := int(sp[1]); var dir: String = sp[2]
			var dx: float = gx * GD.TILE_SIZE + GD.TILE_SIZE * 0.5 + GD.DIRS[dir].dx * (GD.TILE_SIZE * 0.45)
			var dy: float = gy * GD.TILE_SIZE + GD.TILE_SIZE * 0.5 + GD.DIRS[dir].dy * (GD.TILE_SIZE * 0.45)
			var cw := Vector3(dx * world3d.S3D, 0.55, dy * world3d.S3D)
			if not cam3d.is_position_behind(cw):
				var cp := scr_off + cam3d.unproject_position(cw)
				draw_arc(cp, 22.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(float(door_charge.timer) / 0.22, 0.0, 1.0), 24, GD.COL_ACCENT, 4.0)

		# 3. 怪物头顶血条与重甲/破防状态图标
		for e in enemies:
			if not e.alive: continue
			var ew := Vector3(float(e.x) * world3d.S3D, 1.25, float(e.y) * world3d.S3D)
			if not cam3d.is_position_behind(ew):
				var ep := scr_off + cam3d.unproject_position(ew)
				var bw := 56.0
				draw_rect(Rect2(ep.x - bw * 0.5, ep.y, bw, 7), Color(0.06, 0.06, 0.08, 0.9))
				draw_rect(Rect2(ep.x - bw * 0.5 + 1, ep.y + 1, (bw - 2) * (e.hp / e.max_hp), 5), GD.COL_ACCENT if e.broken_timer > 0.0 else Color("#EA580C"))
				var st := "💥 破防!" if e.broken_timer > 0.0 else ("🛡 重甲" if e.armored else "")
				if st != "":
					draw_string(ThemeDB.fallback_font, ep + Vector2(-28, -5), st, HORIZONTAL_ALIGNMENT_CENTER, 56, 11, GD.COL_ACCENT if e.broken_timer > 0.0 else Color("#CBD5E1"))

		# 4. 倒地队员救援进度环
		for h in squad:
			if h.state == "downed":
				var hw := Vector3(float(h.x) * world3d.S3D, 0.6, float(h.y) * world3d.S3D)
				if not cam3d.is_position_behind(hw):
					var hp := scr_off + cam3d.unproject_position(hw)
					draw_arc(hp, 24.0, 0, TAU, 24, GD.COL_DANGER, 2.5)
					if float(h.rescue_prog) > 0.0:
						draw_arc(hp, 20.0, -PI * 0.5, -PI * 0.5 + TAU * float(h.rescue_prog), 20, GD.COL_HEAL, 4.0)
					draw_string(ThemeDB.fallback_font, hp + Vector2(-24, -28), "救援 %.1fs" % float(h.down_timer), HORIZONTAL_ALIGNMENT_CENTER, 48, 11, GD.COL_DANGER)

		# 5. 女巨人「绯露」预警圈 & 烈酒火区标识
		if giantess_hand.active:
			var gw := Vector3(float(giantess_hand.x) * world3d.S3D, 0.25, float(giantess_hand.y) * world3d.S3D)
			if not cam3d.is_position_behind(gw):
				var gp := scr_off + cam3d.unproject_position(gw)
				draw_arc(gp, 38.0 * (float(giantess_hand.timer) / 3.0), 0, TAU, 24, GD.COL_ETHER, 3.0)
				draw_string(ThemeDB.fallback_font, gp + Vector2(-36, -6), "🍷 绯露即将干预!", HORIZONTAL_ALIGNMENT_CENTER, 72, 11, GD.COL_ETHER)
		for hz in hazard_zones:
			var hzw := Vector3(float(hz.x) * world3d.S3D, 0.4, float(hz.y) * world3d.S3D)
			if not cam3d.is_position_behind(hzw):
				var hzp := scr_off + cam3d.unproject_position(hzw)
				draw_string(ThemeDB.fallback_font, hzp + Vector2(-28, 0), "🔥 烈酒火区", HORIZONTAL_ALIGNMENT_CENTER, 56, 11, Color("#FDBA74"))

		# 6. 女巨人「绯露」一镜到底全景互动演出
		if giantess_anim_fx.active:
			var arr: Array = frames_giantess_foot if str(giantess_anim_fx.kind) == "foot" else frames_giantess_hand
			if not arr.is_empty():
				var prog := clampf(float(giantess_anim_fx.timer) / float(giantess_anim_fx.dur), 0.0, 0.999)
				var fade := sin(prog * PI)
				var idx := int(prog * float(arr.size()))
				var ftex: Texture2D = arr[idx]
				if ftex:
					var cam_p := cam.position if cam else Vector2.ZERO
					var fw := 1280.0; var fh := 720.0
					draw_rect(Rect2(cam_p.x - fw * 0.5, cam_p.y - fh * 0.5, fw, fh), Color(0.03, 0.02, 0.04, 0.45 * fade))
					draw_texture_rect(ftex, Rect2(cam_p.x - fw * 0.5, cam_p.y - fh * 0.5, fw, fh), false, Color(1, 1, 1, 0.65 * fade))

		# 7. 飘字反投影
		for ef in effects:
			var wpos := Vector3(float(ef.x) * world3d.S3D, 0.9, float(ef.y) * world3d.S3D)
			if not cam3d.is_position_behind(wpos):
				var spos: Vector2 = cam3d.unproject_position(wpos)
				var c: Color = ef.color; c.a = clampf(ef.life, 0.0, 1.0)
				draw_string(ThemeDB.fallback_font, scr_off + spos, ef.text, HORIZONTAL_ALIGNMENT_CENTER, -1, 14, c)
		return
	# 1. 绘制焦黑酒馆木桌桌面大背景（替代纯黑底色）
	if tex_wood_bg:
		var cam_p := cam.position if cam else Vector2.ZERO
		var sx := floorf((cam_p.x - 1400.0) / 512.0) * 512.0
		var sy := floorf((cam_p.y - 900.0) / 512.0) * 512.0
		for ix in range(7):
			for iy in range(5):
				draw_texture_rect(tex_wood_bg, Rect2(sx + ix * 512.0, sy + iy * 512.0, 512.0, 512.0), false, Color(0.55, 0.48, 0.44, 1.0))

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

	# 炸药桶（带地面接触阴影）
	for b in barrels:
		if not b.alive: continue
		draw_circle(Vector2(b.x, b.y + 16), 18.0, Color(0, 0, 0, 0.48))
		if tex_props.get("barrel"):
			draw_texture_rect(tex_props["barrel"], Rect2(b.x - 24, b.y - 26, 48, 48), false)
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
			draw_line(p1, p2, Color(0.95, 0.35, 0.12, 0.65), 20.0)
			draw_line(p1, p2, Color(1.0, 0.85, 0.25, 0.90), 3.0)
		draw_circle(Vector2(e.x, e.y + 20), e.radius * 0.95, Color(0, 0, 0, 0.50))
		var etex: Texture2D = tex_props.get("dragon")
		var e_key: String = "ironhorn"
		if e.type == "hound":
			e_key = "hound"
			if tex_props.get("hound"): etex = tex_props["hound"]
		elif e.type == "crossbow":
			e_key = "crossbow"
			if tex_props.get("crossbow"): etex = tex_props["crossbow"]
		if hero_anims.has(e_key):
			var anim_d: Dictionary = hero_anims[e_key]
			if e.stun_timer > 0.0 and anim_d.has("hurt_0"):
				etex = anim_d["hurt_0"]
			elif (e.state == "windup" or e.state == "charge") and anim_d.has("skill_0"):
				etex = anim_d["skill_0"]
			elif e.state == "chase" and anim_d.has("walk_0") and anim_d.has("walk_1"):
				etex = anim_d["walk_0"] if (int(Time.get_ticks_msec() / 180) % 2 == 0) else anim_d["walk_1"]
		if etex:
			var mod := Color.WHITE if e.hit_flash <= 0.0 else Color(2.4, 2.4, 2.4, 1.0)
			var esz := 82.0 if e.type == "seal_boss" else 72.0
			var eflip: bool = (e.charge_dir as Vector2).x < -0.1
			draw_set_transform(Vector2(e.x, e.y), 0.0, Vector2(-1.0 if eflip else 1.0, 1.0))
			draw_texture_rect(etex, Rect2(-esz * 0.5, -esz * 0.55, esz, esz), false, mod)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_circle(Vector2(e.x, e.y), e.radius, GD.COL_DANGER)
		# 血条与破防标
		var bw := 58.0
		draw_rect(Rect2(e.x - bw * 0.5, e.y - 44, bw, 6), Color("#18181B"))
		draw_rect(Rect2(e.x - bw * 0.5, e.y - 44, bw * (e.hp / e.max_hp), 6), Color("#EA580C") if e.broken_timer <= 0.0 else GD.COL_ACCENT)
		var st := "破防!" if e.broken_timer > 0.0 else ("重甲" if e.armored else "")
		draw_string(ThemeDB.fallback_font, Vector2(e.x - 18, e.y - 49), st, HORIZONTAL_ALIGNMENT_CENTER, -1, 11, GD.COL_ACCENT)

	# 小队成员（100% 锁定 M88 原图不换人 + 弹性走路踏步/朝向翻转/释放技能前冲刀光/受击闪白）
	var t_now := Time.get_ticks_msec() * 0.001
	var moving_now: bool = bool(ptr.active) and (ptr.dir as Vector2).length() > 0.05
	var flip_x: bool = moving_now and (ptr.dir as Vector2).x < -0.1
	for h in squad:
		if h.state == "dead": continue
		draw_circle(Vector2(h.x, h.y + 18), 18.0, Color(0, 0, 0, 0.45))
		var st_name: String = "death" if h.state == "downed" else str(h.get("anim_state", "idle"))
		var bob_y: float = absf(sin(t_now * 14.0 + h.x * 0.1)) * -6.0 if (moving_now and h.state == "alive") else 0.0
		var lunge_x: float = (sin(float(h.get("anim_timer", 0.0)) * 18.0) * 8.0) if st_name == "skill" else 0.0
		var rot_angle: float = -1.25 if st_name == "death" else (0.18 if st_name == "hurt" else (sin(t_now * 14.0 + h.x * 0.1) * 0.08 if moving_now else 0.0))

		var t: Texture2D = tex_chars.get(h.role)
		if hero_anims.has(h.role):
			var ha: Dictionary = hero_anims[h.role]
			if (st_name == "hurt" or st_name == "death") and ha.has("hurt_0"):
				t = ha["hurt_0"]
			elif st_name == "skill" and ha.has("skill_0"):
				t = ha["skill_0"]
			elif moving_now and ha.has("walk_0") and ha.has("walk_1"):
				t = ha["walk_0"] if (int(t_now * 7.5) % 2 == 0) else ha["walk_1"]
		if t:
			var sz := 62.0
			var mod := Color(0.55, 0.55, 0.55, 0.88) if h.state == "downed" else (Color(2.4, 2.4, 2.4, 1.0) if h.hit_flash > 0.0 else Color.WHITE)
			draw_set_transform(Vector2(h.x + lunge_x, h.y + bob_y), rot_angle, Vector2(-1.0 if flip_x else 1.0, 1.0))
			draw_texture_rect(t, Rect2(-sz * 0.5, -sz * 0.62, sz, sz), false, mod)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			# 释放技能时绘制高对比刀光/法环特效
			if st_name == "skill":
				var scol := GD.COL_ACCENT if h.role == "tank" else (GD.COL_HEAL if h.role == "healer" else GD.COL_ICE)
				draw_arc(Vector2(h.x, h.y), 32.0, -0.6, 0.8, 12, scol, 3.5)
		else:
			draw_circle(Vector2(h.x, h.y), 14.0, h.color)
		if h.state == "downed":
			draw_arc(Vector2(h.x, h.y), 44.0, 0, TAU, 32, GD.COL_DANGER, 2.5)
			if h.rescue_prog > 0.0:
				draw_arc(Vector2(h.x, h.y), 38.0, -PI * 0.5, -PI * 0.5 + TAU * h.rescue_prog, 24, GD.COL_HEAL, 4.0)

	# 投射物（手绘箭矢或余烬弹丸）与飘字
	var arrow_tex: Texture2D = tex_items.get("arrow")
	for p in projectiles:
		if arrow_tex:
			draw_texture_rect(arrow_tex, Rect2(p.x - 10, p.y - 10, 20, 20), false)
		else:
			draw_circle(Vector2(p.x, p.y), 5.0, GD.COL_ACCENT)

	# 女巨人「绯露」一镜到底全景互动演出（无硬框，与下沉迷宫融合：棋盘上浮现绯露降临挥手撒火酒 / 赤足踩踏）
	if giantess_anim_fx.active:
		var arr: Array = frames_giantess_foot if str(giantess_anim_fx.kind) == "foot" else frames_giantess_hand
		if not arr.is_empty():
			var prog := clampf(float(giantess_anim_fx.timer) / float(giantess_anim_fx.dur), 0.0, 0.999)
			var fade := sin(prog * PI)
			var idx := int(prog * float(arr.size()))
			var ftex: Texture2D = arr[idx]
			if ftex:
				var cam_p := cam.position if cam else Vector2.ZERO
				var fw := 1280.0
				var fh := 720.0
				# 先压暗周围桌面，让女巨人与下沉迷宫自然融合
				draw_rect(Rect2(cam_p.x - fw * 0.5, cam_p.y - fh * 0.5, fw, fh), Color(0.03, 0.02, 0.04, 0.45 * fade))
				draw_texture_rect(ftex, Rect2(cam_p.x - fw * 0.5, cam_p.y - fh * 0.5, fw, fh), false, Color(1, 1, 1, 0.62 * fade))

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

	# 特殊地标手绘道具贴图（篝火、宝箱、吊桥、逃生木门，统一带接触阴影）
	if t.mech == "camp" and tex_props.get("campfire"):
		draw_circle(Vector2(cx, cy + 10), 28.0, Color(0.96, 0.45, 0.10, 0.18 * alpha))
		draw_texture_rect(tex_props["campfire"], Rect2(cx - 32, cy - 34, 64, 64), false, Color(1, 1, 1, alpha))
	elif t.mech == "chest" and not t.mech_used and tex_props.get("chest"):
		draw_circle(Vector2(cx, cy + 14), 22.0, Color(0, 0, 0, 0.42 * alpha))
		draw_texture_rect(tex_props["chest"], Rect2(cx - 28, cy - 28, 56, 56), false, Color(1, 1, 1, alpha))
	elif t.mech == "drawbridge" and tex_props.get("bridge"):
		draw_texture_rect(tex_props["bridge"], Rect2(cx - 68, cy - 48, 136, 96), false, Color(1, 1, 1, 0.95 * alpha))
	elif t.mech == "exit_gate" and tex_props.get("door_open"):
		draw_circle(Vector2(cx, cy), 42.0, Color(0.96, 0.72, 0.18, 0.20 * alpha))
		draw_texture_rect(tex_props["door_open"], Rect2(cx - 36, cy - 36, 72, 72), false, Color(1, 1, 1, alpha))
	elif t.mech == "heal_pool":
		draw_circle(Vector2(cx, cy), 36.0, Color(0.13, 0.77, 0.36, 0.32 * alpha))
		draw_arc(Vector2(cx, cy), 36.0, 0, TAU, 28, Color("#4ADE80", alpha), 3.0)

	# 2.5D 纹理化石墙与酒馆地毯装饰（彻底告别纯色矩形）
	if t.tpl_id == "start" and tex_props.get("rug"):
		draw_texture_rect(tex_props["rug"], Rect2(cx - 76, cy - 58, 152, 116), false, Color(1, 1, 1, 0.88 * alpha))

	# 2.5D 粗黑描边纹理石墙
	var half := GD.TILE_SIZE * 0.5
	var hd := GD.DOOR_WIDTH * 0.5
	var wtex: Texture2D = tex_props.get("wall_h")
	var wcol := Color("#3E3835", alpha)
	var wtop := Color("#655C57", alpha)
	var ink := Color(0.06, 0.05, 0.06, alpha)
	for dir in GD.DIR_KEYS:
		var open: bool = (dir in t.doors) and not (dir in t.blocked)
		if dir == "N":
			if open:
				if wtex:
					draw_texture_rect(wtex, Rect2(x, y, half - hd, GD.WALL_THICK + 6), false, Color(1, 1, 1, alpha))
					draw_texture_rect(wtex, Rect2(x + half + hd, y, half - hd, GD.WALL_THICK + 6), false, Color(1, 1, 1, alpha))
				else:
					draw_rect(Rect2(x, y, half - hd, GD.WALL_THICK), wcol)
					draw_rect(Rect2(x + half + hd, y, half - hd, GD.WALL_THICK), wcol)
				_draw_open_hint(t, "N", Rect2(x + half - hd, y, GD.DOOR_WIDTH, GD.WALL_THICK), alpha)
			else:
				if wtex:
					draw_texture_rect(wtex, Rect2(x, y, GD.TILE_SIZE, GD.WALL_THICK + 6), false, Color(1, 1, 1, alpha))
				else:
					draw_rect(Rect2(x, y, GD.TILE_SIZE, GD.WALL_THICK), wcol)
		elif dir == "S":
			if open:
				if wtex:
					draw_texture_rect(wtex, Rect2(x, y + GD.TILE_SIZE - GD.WALL_THICK - 4, half - hd, GD.WALL_THICK + 6), false, Color(0.82, 0.82, 0.85, alpha))
					draw_texture_rect(wtex, Rect2(x + half + hd, y + GD.TILE_SIZE - GD.WALL_THICK - 4, half - hd, GD.WALL_THICK + 6), false, Color(0.82, 0.82, 0.85, alpha))
				else:
					draw_rect(Rect2(x, y + GD.TILE_SIZE - GD.WALL_THICK, half - hd, GD.WALL_THICK), wcol)
					draw_rect(Rect2(x + half + hd, y + GD.TILE_SIZE - GD.WALL_THICK, half - hd, GD.WALL_THICK), wcol)
				_draw_open_hint(t, "S", Rect2(x + half - hd, y + GD.TILE_SIZE - GD.WALL_THICK, GD.DOOR_WIDTH, GD.WALL_THICK), alpha)
			else:
				if wtex:
					draw_texture_rect(wtex, Rect2(x, y + GD.TILE_SIZE - GD.WALL_THICK - 4, GD.TILE_SIZE, GD.WALL_THICK + 6), false, Color(0.82, 0.82, 0.85, alpha))
				else:
					draw_rect(Rect2(x, y + GD.TILE_SIZE - GD.WALL_THICK, GD.TILE_SIZE, GD.WALL_THICK), wcol)
		elif dir == "W":
			if open:
				draw_rect(Rect2(x, y, GD.WALL_THICK, half - hd), wcol)
				draw_rect(Rect2(x, y, 6, half - hd), wtop)
				draw_rect(Rect2(x, y, GD.WALL_THICK, half - hd), ink, false, 2.5)
				draw_rect(Rect2(x, y + half + hd, GD.WALL_THICK, half - hd), wcol)
				draw_rect(Rect2(x, y + half + hd, 6, half - hd), wtop)
				draw_rect(Rect2(x, y + half + hd, GD.WALL_THICK, half - hd), ink, false, 2.5)
				_draw_open_hint(t, "W", Rect2(x, y + half - hd, GD.WALL_THICK, GD.DOOR_WIDTH), alpha)
			else:
				draw_rect(Rect2(x, y, GD.WALL_THICK, GD.TILE_SIZE), wcol)
				draw_rect(Rect2(x, y, 6, GD.TILE_SIZE), wtop)
				draw_rect(Rect2(x, y, GD.WALL_THICK, GD.TILE_SIZE), ink, false, 2.5)
		elif dir == "E":
			if open:
				draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y, GD.WALL_THICK, half - hd), wcol)
				draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y, 6, half - hd), wtop)
				draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y, GD.WALL_THICK, half - hd), ink, false, 2.5)
				draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y + half + hd, GD.WALL_THICK, half - hd), wcol)
				draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y + half + hd, 6, half - hd), wtop)
				draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y + half + hd, GD.WALL_THICK, half - hd), ink, false, 2.5)
				_draw_open_hint(t, "E", Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y + half - hd, GD.WALL_THICK, GD.DOOR_WIDTH), alpha)
			else:
				draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y, GD.WALL_THICK, GD.TILE_SIZE), wcol)
				draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y, 6, GD.TILE_SIZE), wtop)
				draw_rect(Rect2(x + GD.TILE_SIZE - GD.WALL_THICK, y, GD.WALL_THICK, GD.TILE_SIZE), ink, false, 2.5)

	draw_string(ThemeDB.fallback_font, Vector2(x + 28, y + 42), t.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.98, 0.92, 0.80, 0.55 * alpha))

	# 门框提示（暖金火把拱门光效，替代生硬纯黄矩形）
func _draw_open_hint(t: Dictionary, dir: String, r: Rect2, alpha: float) -> void:
	var nx: int = t.gx + GD.DIRS[dir].dx
	var ny: int = t.gy + GD.DIRS[dir].dy
	if not tiles.has(_key(nx, ny)):
		var c := r.get_center()
		draw_rect(r.grow(-2.0), Color(0.96, 0.62, 0.04, 0.22 * alpha))
		draw_circle(c, 16.0, Color(0.98, 0.75, 0.14, 0.26 * alpha))
		draw_arc(c, 10.0, 0, TAU, 16, Color(0.98, 0.80, 0.20, 0.78 * alpha), 2.0)
