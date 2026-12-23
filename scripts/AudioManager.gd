extends Node

# 音频管理器：管理从 GitHub CC0 仓库下载的 BGM 与游戏音效
var bgm_player: AudioStreamPlayer
var sfx_pool: Array[AudioStreamPlayer] = []
var sfx_cache := {}

func _ready() -> void:
	bgm_player = AudioStreamPlayer.new()
	bgm_player.volume_db = -10.0
	add_child(bgm_player)

	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.volume_db = -4.0
		add_child(p)
		sfx_pool.append(p)

	# 预加载下载的 CC0 BGM 与 SFX
	_load_bgm("res://assets/audio/bgm/push_ahead_0.ogg")
	_cache_dir("res://assets/audio/sfx")

func _load_bgm(path: String) -> void:
	if ResourceLoader.exists(path):
		var stream = load(path)
		if stream:
			if stream is AudioStreamOggVorbis:
				stream.loop = true
			bgm_player.stream = stream
			bgm_player.play()

func _cache_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if not dir:
		return
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if not dir.current_is_dir() and (f.ends_with(".ogg") or f.ends_with(".wav")):
			var full := dir_path + "/" + f
			sfx_cache[f] = load(full)
		f = dir.get_next()

func play_sfx_keyword(keyword: String, pitch_rand := 0.08) -> void:
	var candidates := []
	for k in sfx_cache.keys():
		if keyword in k.to_lower():
			candidates.append(sfx_cache[k])
	if candidates.is_empty():
		for k in sfx_cache.keys():
			candidates.append(sfx_cache[k])
			break
	if candidates.is_empty():
		return
	var stream = candidates[randi() % candidates.size()]
	for p in sfx_pool:
		if not p.playing:
			p.stream = stream
			p.pitch_scale = randf_range(1.0 - pitch_rand, 1.0 + pitch_rand)
			p.play()
			return
