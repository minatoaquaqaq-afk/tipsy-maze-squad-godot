extends Node3D
class_name World25D

const GD := preload("res://scripts/GameData.gd")
const S3D := 1.0 / 64.0 # 320px tile -> 5.0m in 3D

var cam3d: Camera3D
var sun: DirectionalLight3D
var env_node: WorldEnvironment

var tiles_root: Node3D
var actors_root: Node3D
var vfx_root: Node3D
var ghost_root: Node3D

var mat_table: StandardMaterial3D
var mat_floor: StandardMaterial3D
var mat_wall: StandardMaterial3D
var mat_slab_side: StandardMaterial3D

var tile_nodes := {} # key -> Node3D
var last_ghost_key := ""
var actor_pool := {} # id -> Sprite3D

func setup(tex_table: Texture2D, tex_floor: Texture2D, tex_wall: Texture2D) -> void:
	# 1. Environment & Atmospheric Fog (Ashlands / M88 mood)
	env_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0D0B0E")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#463E42")
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.15
	env.fog_enabled = true
	env.fog_light_color = Color("#161216")
	env.fog_density = 0.012
	env_node.environment = env
	add_child(env_node)

	# 2. Directional Light (Top-Left 45 deg casting real 2.5D shadows)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_color = Color("#FFE4C4")
	sun.light_energy = 1.65
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	add_child(sun)

	# 3. 2.5D Oblique Camera3D
	cam3d = Camera3D.new()
	cam3d.fov = 38.0
	cam3d.position = Vector3(2.5, 9.2, 10.0)
	cam3d.rotation_degrees = Vector3(-48.0, 0.0, 0.0)
	cam3d.current = true
	add_child(cam3d)

	# 4. Materials
	mat_table = StandardMaterial3D.new()
	mat_table.albedo_texture = tex_table
	mat_table.albedo_color = Color(0.42, 0.36, 0.34, 1.0)
	mat_table.uv1_scale = Vector3(16, 16, 1)
	mat_table.roughness = 0.88

	mat_floor = StandardMaterial3D.new()
	mat_floor.albedo_texture = tex_floor
	mat_floor.albedo_color = Color(0.88, 0.85, 0.82, 1.0)
	mat_floor.uv1_triplanar = true
	mat_floor.uv1_scale = Vector3(0.38, 0.38, 0.38)
	mat_floor.roughness = 0.86

	mat_wall = StandardMaterial3D.new()
	mat_wall.albedo_texture = tex_wall
	mat_wall.albedo_color = Color(0.82, 0.78, 0.75, 1.0)
	mat_wall.uv1_triplanar = true
	mat_wall.uv1_scale = Vector3(0.45, 0.45, 0.45)
	mat_wall.roughness = 0.82

	mat_slab_side = StandardMaterial3D.new()
	mat_slab_side.albedo_color = Color("#241F1E")
	mat_slab_side.roughness = 0.9

	# 5. Tavern Tabletop Plane (sunk beneath dungeon slabs)
	var tbl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(140.0, 140.0)
	tbl.mesh = pm
	tbl.material_override = mat_table
	tbl.position = Vector3(0.0, -0.45, 0.0)
	add_child(tbl)

	tiles_root = Node3D.new(); add_child(tiles_root)
	ghost_root = Node3D.new(); add_child(ghost_root)
	actors_root = Node3D.new(); add_child(actors_root)
	vfx_root = Node3D.new(); add_child(vfx_root)

func clear_world() -> void:
	for k in tile_nodes.keys():
		if is_instance_valid(tile_nodes[k]):
			tile_nodes[k].queue_free()
	tile_nodes.clear()
	for c in ghost_root.get_children(): c.queue_free()
	for c in actors_root.get_children(): c.queue_free()
	for c in vfx_root.get_children(): c.queue_free()
	actor_pool.clear()
	last_ghost_key = ""

func mark_tile_dirty(k: String) -> void:
	if tile_nodes.has(k):
		if is_instance_valid(tile_nodes[k]):
			tile_nodes[k].queue_free()
		tile_nodes.erase(k)

func sync_tiles(tiles: Dictionary, tex_props: Dictionary) -> void:
	for k in tiles.keys():
		if not tile_nodes.has(k):
			var node := _build_tile_3d(tiles[k], tex_props, false)
			tiles_root.add_child(node)
			tile_nodes[k] = node

func sync_ghost(draft_active: bool, pending: Dictionary, tpl_id: String, tex_props: Dictionary) -> void:
	var gkey := "%s_%s_%s" % [str(draft_active), str(pending.get("key", "")), tpl_id]
	if gkey == last_ghost_key:
		return
	last_ghost_key = gkey
	for c in ghost_root.get_children(): c.queue_free()
	if not draft_active or tpl_id == "" or not pending.has("nx"):
		return
	var tpl: Dictionary = GD.TILE_TEMPLATES[tpl_id]
	var ghost := {
		"gx": pending.nx, "gy": pending.ny, "tpl_id": tpl_id, "name": tpl.name,
		"doors": GD.get_rotated_doors(tpl.doors, GD.DIRS[pending.dir].opp),
		"blocked": [], "enter_from": GD.DIRS[pending.dir].opp,
		"mech": tpl.mech, "mech_used": false
	}
	var node := _build_tile_3d(ghost, tex_props, true)
	ghost_root.add_child(node)

func _build_tile_3d(t: Dictionary, tex_props: Dictionary, is_ghost: bool) -> Node3D:
	var root := Node3D.new()
	var ts := GD.TILE_SIZE * S3D # 5.0
	var cx: float = (float(t.gx) + 0.5) * ts
	var cz: float = (float(t.gy) + 0.5) * ts
	root.position = Vector3(cx, 0.0, cz)

	var alpha := 0.45 if is_ghost else 1.0
	var slab_mat := mat_floor.duplicate()
	if is_ghost:
		slab_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		slab_mat.albedo_color = Color(0.25, 0.72, 1.0, 0.45)
	elif t.tpl_id == "start":
		slab_mat.albedo_color = Color(1.0, 0.94, 0.86, 1.0)
	elif t.tpl_id == "seal_hall":
		slab_mat.albedo_color = Color(0.92, 0.76, 0.84, 1.0)
	elif t.tpl_id == "apothecary":
		slab_mat.albedo_color = Color(0.78, 0.96, 0.86, 1.0)

	# Floor slab (if abyss, leave top & bottom 1.0m open chasm!)
	if t.mech == "abyss":
		var mid := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(ts, 0.40, ts - 2.0)
		mid.mesh = bm
		mid.material_override = slab_mat
		mid.position = Vector3(0.0, -0.20, 0.0)
		root.add_child(mid)
	else:
		var slab := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(ts, 0.40, ts)
		slab.mesh = bm
		slab.material_override = slab_mat
		slab.position = Vector3(0.0, -0.20, 0.0)
		root.add_child(slab)

	# 2.5D Stone Walls with Real Height & Doorways
	var wt := GD.WALL_THICK * S3D # ~0.34
	var wh := 0.82
	var dw := GD.DOOR_WIDTH * S3D # ~1.68
	var seg_len := (ts - dw) * 0.5
	var wmat := mat_wall.duplicate()
	if is_ghost:
		wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wmat.albedo_color = Color(0.35, 0.8, 1.0, 0.45)

	for dir in GD.DIR_KEYS:
		var open: bool = (dir in t.doors) and not (dir in t.blocked)
		var is_ns: bool = (dir == "N" or dir == "S")
		var sign_v: float = -1.0 if (dir == "N" or dir == "W") else 1.0
		var offset_main: float = sign_v * (ts * 0.5 - wt * 0.5)
		if open:
			for s in [-1.0, 1.0]:
				var wseg := MeshInstance3D.new()
				var wm := BoxMesh.new()
				wm.size = Vector3(seg_len, wh, wt) if is_ns else Vector3(wt, wh, seg_len)
				wseg.mesh = wm
				wseg.material_override = wmat
				var side_off: float = float(s) * (dw * 0.5 + seg_len * 0.5)
				wseg.position = Vector3(side_off, wh * 0.5, offset_main) if is_ns else Vector3(offset_main, wh * 0.5, side_off)
				root.add_child(wseg)

				# 门洞两侧加高石柱 + 顶部火把点缀
				var pil := MeshInstance3D.new()
				var pm := BoxMesh.new(); pm.size = Vector3(wt * 1.35, wh + 0.22, wt * 1.35)
				pil.mesh = pm; pil.material_override = wmat
				var p_off: float = float(s) * (dw * 0.5 + wt * 0.5)
				pil.position = Vector3(p_off, (wh + 0.22) * 0.5, offset_main) if is_ns else Vector3(offset_main, (wh + 0.22) * 0.5, p_off)
				root.add_child(pil)
		else:
			var wfull := MeshInstance3D.new()
			var wm := BoxMesh.new()
			wm.size = Vector3(ts, wh, wt) if is_ns else Vector3(wt, wh, ts)
			wfull.mesh = wm
			wfull.material_override = wmat
			wfull.position = Vector3(0.0, wh * 0.5, offset_main) if is_ns else Vector3(offset_main, wh * 0.5, 0.0)
			root.add_child(wfull)

	# 房间四角石墩柱，增强 2.5D 地牢建筑感
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cpil := MeshInstance3D.new()
			var cm := BoxMesh.new(); cm.size = Vector3(wt * 1.4, wh + 0.28, wt * 1.4)
			cpil.mesh = cm; cpil.material_override = wmat
			cpil.position = Vector3(float(sx) * (ts * 0.5 - wt * 0.5), (wh + 0.28) * 0.5, float(sz) * (ts * 0.5 - wt * 0.5))
			root.add_child(cpil)

	# Center landmark props (Sprite3D tilted toward camera + warm PointLight3D for campfires)
	var prop_tex: Texture2D = null
	var psize := 1.4
	if t.tpl_id == "start" and tex_props.get("rug"):
		var rug := MeshInstance3D.new()
		var rm := PlaneMesh.new(); rm.size = Vector2(2.4, 1.8)
		rug.mesh = rm; rug.position = Vector3(0.0, 0.01, 0.0)
		var rmat := StandardMaterial3D.new()
		rmat.albedo_texture = tex_props["rug"]
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rug.material_override = rmat
		root.add_child(rug)
	elif t.mech == "camp":
		prop_tex = tex_props.get("campfire")
		var pl := OmniLight3D.new()
		pl.light_color = Color("#FF7A2F"); pl.light_energy = 2.2; pl.omni_range = 4.5
		pl.position = Vector3(0.0, 0.8, 0.0)
		root.add_child(pl)
	elif t.mech == "chest" and not t.mech_used:
		prop_tex = tex_props.get("chest")
	elif t.mech == "drawbridge":
		prop_tex = tex_props.get("bridge"); psize = 2.1
	elif t.mech == "exit_gate":
		prop_tex = tex_props.get("door_open"); psize = 1.8

	if prop_tex:
		var sp := _make_sprite3d(prop_tex, psize, alpha)
		sp.position = Vector3(0.0, psize * 0.42, 0.0)
		root.add_child(sp)

	return root

func _make_sprite3d(tex: Texture2D, world_size: float, alpha: float = 1.0) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.texture = tex
	sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sp.shaded = false
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var px_sz := float(maxi(tex.get_width(), 64))
	sp.pixel_size = world_size / px_sz
	sp.modulate = Color(0.92, 0.90, 0.88, alpha)
	return sp

func sync_actors(squad: Array, enemies: Array, barrels: Array, projectiles: Array, hazard_zones: Array,
		tex_chars: Dictionary, hero_anims: Dictionary, tex_props: Dictionary, tex_items: Dictionary,
		moving_now: bool, flip_x: bool, t_now: float, cam_pos_2d: Vector2) -> void:
	# Smooth 2.5D Camera3D tracking
	var target_x := cam_pos_2d.x * S3D
	var target_z := cam_pos_2d.y * S3D
	cam3d.position = Vector3(target_x, 9.0, target_z + 8.6)
	cam3d.look_at(Vector3(target_x, 0.2, target_z), Vector3.UP)

	# Rebuild dynamic actors cleanly each frame (small entity count ~25)
	for c in actors_root.get_children(): c.queue_free()
	for c in vfx_root.get_children(): c.queue_free()

	# 1. 烈酒火区（深色焦炭底座 + 3D 跳动火焰 + 暖橙点光源，告别抽象纯色圆片）
	for hz in hazard_zones:
		var r3 := float(hz.radius) * S3D
		var base_disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r3; cm.bottom_radius = r3 * 1.05; cm.height = 0.03
		base_disc.mesh = cm
		var hm := StandardMaterial3D.new()
		hm.albedo_color = Color(0.18, 0.06, 0.04, 0.82)
		hm.emission_enabled = true; hm.emission = Color("#7C2D12"); hm.emission_energy_multiplier = 0.8
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		base_disc.material_override = hm
		base_disc.position = Vector3(hz.x * S3D, 0.02, hz.y * S3D)
		vfx_root.add_child(base_disc)

		var ftex: Texture2D = tex_props.get("campfire")
		if ftex:
			for fi in range(3):
				var ang := float(fi) * 2.1 + t_now * 2.5
				var sp := _make_sprite3d(ftex, 0.65, 0.9)
				sp.position = Vector3(hz.x * S3D + cos(ang) * r3 * 0.42, 0.30, hz.y * S3D + sin(ang) * r3 * 0.42)
				vfx_root.add_child(sp)

	# 2. Explosive Barrels
	for b in barrels:
		if not b.alive: continue
		var btex: Texture2D = tex_props.get("barrel")
		if btex:
			var sp := _make_sprite3d(btex, 0.95)
			sp.position = Vector3(b.x * S3D, 0.45, b.y * S3D)
			actors_root.add_child(sp)

	# 3. Enemies + 3D floor charge arrow
	for e in enemies:
		if not e.alive: continue
		if e.state == "windup":
			var dir2 := (e.charge_dir as Vector2).normalized()
			var arrow := MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(0.45, 0.04, 2.8)
			arrow.mesh = am
			var amat := StandardMaterial3D.new()
			amat.albedo_color = Color(1.0, 0.32, 0.10, 0.72)
			amat.emission_enabled = true; amat.emission = Color("#FF5522"); amat.emission_energy_multiplier = 2.0
			amat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			arrow.material_override = amat
			var mid2 := Vector2(e.x, e.y) + dir2 * 90.0
			arrow.position = Vector3(mid2.x * S3D, 0.05, mid2.y * S3D)
			arrow.rotation.y = -atan2(dir2.x, dir2.y)
			vfx_root.add_child(arrow)

		var etex: Texture2D = tex_props.get("dragon")
		var e_key: String = "ironhorn"
		if e.type == "hound":
			e_key = "hound"; if tex_props.get("hound"): etex = tex_props["hound"]
		elif e.type == "crossbow":
			e_key = "crossbow"; if tex_props.get("crossbow"): etex = tex_props["crossbow"]
		if hero_anims.has(e_key):
			var ad: Dictionary = hero_anims[e_key]
			if e.stun_timer > 0.0 and ad.has("hurt_0"): etex = ad["hurt_0"]
			elif (e.state == "windup" or e.state == "charge") and ad.has("skill_0"): etex = ad["skill_0"]
			elif e.state == "chase" and ad.has("walk_0") and ad.has("walk_1"):
				etex = ad["walk_0"] if (int(t_now * 6.0) % 2 == 0) else ad["walk_1"]
		if etex:
			var esz := 1.45 if e.type == "seal_boss" else 1.25
			var sp := _make_sprite3d(etex, esz)
			sp.flip_h = (e.charge_dir as Vector2).x < -0.1
			if e.hit_flash > 0.0: sp.modulate = Color(2.4, 2.4, 2.4, 1.0)
			sp.position = Vector3(e.x * S3D, esz * 0.46, e.y * S3D)
			actors_root.add_child(sp)

	# 4. Squad Heroes (2.5D Sprite3D billboards with true frame-by-frame animations & cast shadows)
	for h in squad:
		if h.state == "dead": continue
		var st_name: String = "death" if h.state == "downed" else str(h.get("anim_state", "idle"))
		var tex: Texture2D = tex_chars.get(h.role)
		if hero_anims.has(h.role):
			var ha: Dictionary = hero_anims[h.role]
			if (st_name == "hurt" or st_name == "death") and ha.has("hurt_0"): tex = ha["hurt_0"]
			elif st_name == "skill" and ha.has("skill_0"): tex = ha["skill_0"]
			elif moving_now and ha.has("walk_0") and ha.has("walk_1"):
				tex = ha["walk_0"] if (int(t_now * 7.5) % 2 == 0) else ha["walk_1"]
		if tex:
			var sp := _make_sprite3d(tex, 1.12)
			sp.flip_h = flip_x
			var bob := absf(sin(t_now * 14.0 + h.x * 0.1)) * 0.12 if (moving_now and h.state == "alive") else 0.0
			if h.state == "downed":
				sp.modulate = Color(0.55, 0.55, 0.55, 0.85)
				sp.rotation_degrees.z = 70.0
			elif h.hit_flash > 0.0:
				sp.modulate = Color(2.4, 2.4, 2.4, 1.0)
			sp.position = Vector3(h.x * S3D, 0.50 + bob, h.y * S3D)
			actors_root.add_child(sp)

	# 5. Projectiles
	var atex: Texture2D = tex_items.get("arrow")
	for p in projectiles:
		if atex:
			var sp := _make_sprite3d(atex, 0.45)
			sp.position = Vector3(p.x * S3D, 0.45, p.y * S3D)
			actors_root.add_child(sp)
