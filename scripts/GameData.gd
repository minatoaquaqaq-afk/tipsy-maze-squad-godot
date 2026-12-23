extends Node

# 游戏全局数据与模板库（手绘本 + 酒神棋盘世界观）
const TILE_SIZE := 320.0
const WALL_THICK := 22.0
const DOOR_WIDTH := 108.0

const DIRS := {
	"N": {"dx": 0, "dy": -1, "opp": "S", "label": "北"},
	"E": {"dx": 1, "dy": 0, "opp": "W", "label": "东"},
	"S": {"dx": 0, "dy": 1, "opp": "N", "label": "南"},
	"W": {"dx": -1, "dy": 0, "opp": "E", "label": "西"}
}
const DIR_KEYS := ["N", "E", "S", "W"]

# 米哈游/绝区零风格高对比色板 (参考 KawaYiLab/zui)
const COL_PRIMARY := Color("#008BFF")
const COL_ACCENT := Color("#FFEA00")
const COL_WARNING := Color("#FFC300")
const COL_DANGER := Color("#FF5522")
const COL_ETHER := Color("#FE427E") # 酒神绯露专属高亮粉
const COL_ICE := Color("#2EB6FF")
const COL_HEAL := Color("#00CC0D")
const COL_PANEL_BG := Color(0.08, 0.10, 0.14, 0.92)

# 地块模板（基准入口为 W）
const TILE_TEMPLATES := {
	"start": {
		"name": "酒馆杯垫 · 起点",
		"tag": "安全区",
		"tag_type": "safe",
		"doors": ["N", "E", "S", "W"],
		"desc": "绯露随手垫在桌上的软木杯垫，四通八达，适合先练练手脚。",
		"cost": "无风险，可随时折返。",
		"mech": ""
	},
	"abyss_hall": {
		"name": "断崖酒廊",
		"tag": "地形杀神卡",
		"tag_type": "trap",
		"doors": ["W", "E"],
		"desc": "两侧是深不见底的桌沿深渊！绕到怪侧面松手，盾卫一撞直接掉下去！",
		"cost": "小心自己人别站得太靠边。",
		"mech": "abyss"
	},
	"barrel_room": {
		"name": "烈酒炸药库",
		"tag": "爆破破甲",
		"tag_type": "trap",
		"doors": ["W", "E", "N"],
		"desc": "摆满易燃烈酒桶。把怪引到桶边松手，射手自动一箭引爆破甲！",
		"cost": "爆炸范围不分敌我，记得及时拉开。",
		"mech": "barrel"
	},
	"drawbridge": {
		"name": "木勺吊桥",
		"tag": "断后神卡",
		"tag_type": "safe",
		"doors": ["W", "E"],
		"desc": "全员过桥后吊桥自动升起，把追兵彻底关在桥对面！",
		"cost": "失去原路返回的通道，暂时拿不到追兵掉落。",
		"mech": "drawbridge"
	},
	"rockfall": {
		"name": "冰块落石廊",
		"tag": "眩晕反打",
		"tag_type": "trap",
		"doors": ["W", "E"],
		"desc": "尽头踏板会震落绯露杯里的巨大冰块！砸晕中央敌人 3 秒并破甲。",
		"cost": "仅能触发一次，别自己站在红圈里。",
		"mech": "rockfall"
	},
	"lair": {
		"name": "铁角牛兽栏",
		"tag": "强敌/宝箱",
		"tag_type": "trap",
		"doors": ["W", "E"],
		"desc": "铁角兽正面重甲硬如铁！必须撞墙、吃落石或炸桶破防才能打动。",
		"cost": "击败后开启宝箱，必得强力装备或全队强化。",
		"mech": "chest",
		"enemy": "ironhorn"
	},
	"crossroad": {
		"name": "四向棋盘格",
		"tag": "多出口",
		"tag_type": "safe",
		"doors": ["W", "N", "E", "S"],
		"desc": "宽敞的岔路口，方便拉扯走位或寻找新的战术地形。",
		"cost": "追兵也能大摇大摆跟进来。",
		"mech": ""
	},
	"apothecary": {
		"name": "微醺药师密室",
		"tag": "死路/回血",
		"tag_type": "deadend",
		"doors": ["W"],
		"desc": "尽头的醒酒药池立刻治愈伤势最重的队员（恢复 65% 生命）。",
		"cost": "单门死路！怪物追进来只能从原门杀出。",
		"mech": "heal_pool"
	},
	"camp": {
		"name": "醒酒篝火角",
		"tag": "休整/补人",
		"tag_type": "safe",
		"doors": ["W", "N"],
		"desc": "脱战状态下进入可全队回血 40%；若小队不满 4 人可招募新伙伴【钩爪斥候】！",
		"cost": "被追击时篝火不会生效。",
		"mech": "camp"
	},
	"altar": {
		"name": "酒神祭坛",
		"tag": "死路/遗物",
		"tag_type": "deadend",
		"doors": ["W"],
		"desc": "献祭全队当前 15% 生命，换取遗物【归队铜铃】（移速+18%，救援速度翻倍）。",
		"cost": "死路房间，注意别在残血时硬闯。",
		"mech": "altar"
	},
	"loop": {
		"name": "回环捷径",
		"tag": "捷径",
		"tag_type": "safe",
		"doors": ["W", "S"],
		"desc": "转角走廊，开口对准旧门时直接打通捷径。",
		"cost": "怪物也会顺着捷径抄近道。",
		"mech": ""
	},
	"seal_hall": {
		"name": "守印杯座大厅",
		"tag": "核心Boss",
		"tag_type": "goal",
		"doors": ["W", "E", "N"],
		"desc": "重甲精英【酒窖守卫】镇守此地！正面免疫大部分伤害，善用场地炸药桶与撞墙破防！",
		"cost": "击败它才能拿到打开出口的【酒神印记】。",
		"mech": "boss_arena",
		"enemy": "seal_boss"
	},
	"exit_gate": {
		"name": "逃生木门",
		"tag": "通关终点",
		"tag_type": "goal",
		"doors": ["W"],
		"desc": "持印即可推开的大门！所有可行动队员进入门前光圈即逃出棋盘。",
		"cost": "若有队友倒地，你是立刻撤离还是回头抢救？",
		"mech": "exit_gate"
	}
}

# 女巨人「绯露」微醺台词库（二次元酒鬼女神风格）
const GIANTESS_LINES := {
	"start": [
		"「唔……这桌棋盘怎么自己动起来了？拖动小棋子走两步我看看~」",
		"「松手的时候他们会自己打架哦？真可爱，来，陪我下完这局~」"
	],
	"first_enemy": [
		"「哇哦，这只铁角牛正面硬邦邦的，硬砍可砍不动——绕到它侧面撞进坑里试试？」"
	],
	"door_hint": [
		"「前面没路啦？顶住黄色门框选一块新地拼上去吧，别碰洒我的酒哦~」"
	],
	"gaze_warn": [
		"「嗝~ 你们走得太慢了啦，我往前面加点小佐料助助兴！」",
		"「哎呀，这步棋有点无聊呢……看我随手丢两块冰块下去！」"
	],
	"gaze_hit_hand": [
		"「痛痛痛！！哪个小混蛋用炸药炸我手指？！……算了，这枚铜铃赏你们了！」"
	],
	"victory": [
		"「居然真让你们逃出酒桌了……不错嘛，下次微醺的时候再来陪我玩呀~」"
	]
}

static func rotate_dir(dir: String, steps_cw: int) -> String:
	var idx: int = DIR_KEYS.find(dir)
	return DIR_KEYS[(idx + steps_cw) % 4]

static func get_rotated_doors(template_doors: Array, enter_from_dir: String) -> Array:
	var target_idx: int = DIR_KEYS.find(enter_from_dir)
	var steps_cw: int = (target_idx - 3 + 4) % 4
	var out := []
	for d in template_doors:
		out.append(rotate_dir(d, steps_cw))
	return out
