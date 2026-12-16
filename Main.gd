extends Node2D
## Sort Rogue v2: puzzle de ordenar con dificultad real.
## - Cada nivel tiene un presupuesto de movimientos calculado con un solver (A*):
##   solución encontrada + un margen pequeño que se reduce con el nivel.
## - Vidas por run: quedarte sin movimientos o atascado cuesta una vida.
## - Mecánicas: colores ocultos (?), tubos con candado y jefes con un solo tubo vacío.
## - Reliquias entre niveles con contrapartidas, tienda con monedas y mejoras permanentes.

const CAP := 4
const SCREEN := Vector2(720, 1280)
const SEG_H := 66.0
const TUBE_W := 104.0
const TUBE_H := 290.0
const SAVE_PATH := "user://sortrogue2.cfg"
const SOLVE_CAP_GEN := 12000
const SOLVE_CAP_HINT := 6000
const PRI := 1000000

# [colores, tubos vacíos, ocultos, candado, margen de movimientos]
const LEVELS := [
	[3, 2, 0, 0, 5],
	[4, 2, 0, 0, 4],
	[4, 2, 1, 0, 4],
	[5, 1, 0, 0, 3],
	[5, 2, 1, 0, 3],
	[6, 2, 0, 1, 3],
	[6, 2, 1, 1, 3],
	[7, 2, 1, 0, 2],
	[7, 2, 1, 1, 2],
	[8, 2, 1, 0, 2],
	[8, 2, 1, 1, 2],
	[7, 1, 1, 0, 2],
]
const RUN_LEN := 12

const SCR_MENU := 0
const SCR_PLAY := 1
const SCR_WIN := 2
const SCR_FAIL := 3
const SCR_CHOOSE := 4
const SCR_OVER := 5

const MENU_PLAY := Rect2(150, 440, 420, 100)
const MENU_DAILY := Rect2(150, 565, 420, 100)
const MENU_UP_HEART := Rect2(110, 730, 500, 84)
const MENU_UP_UNDO := Rect2(110, 834, 500, 84)
const MENU_UP_COINS := Rect2(110, 938, 500, 84)
const BTN_UNDO := Rect2(30, 1196, 200, 64)
const BTN_HINT := Rect2(260, 1196, 200, 64)
const BTN_QUIT := Rect2(490, 1196, 200, 64)
const NEXT_RECT := Rect2(150, 820, 420, 96)
const AD_RECT := Rect2(150, 940, 420, 84)
const FAIL_UNDO := Rect2(130, 640, 460, 90)
const FAIL_AD := Rect2(130, 750, 460, 90)
const FAIL_RETRY := Rect2(130, 860, 460, 90)
const SHOP_HEART := Rect2(40, 960, 310, 84)
const SHOP_UNDO := Rect2(370, 960, 310, 84)
const SHOP_SKIP := Rect2(160, 1070, 400, 80)

const COLORS := [
	Color("#ef476f"), Color("#ffd166"), Color("#06d6a0"), Color("#118ab2"),
	Color("#8338ec"), Color("#fb5607"), Color("#a3e635"), Color("#ff79c6"),
]
const RELICS := {
	"reserva": ["Tubo de reserva", "+1 tubo vacío en cada nivel"],
	"reloj": ["Reloj de arena", "+3 movimientos en cada nivel"],
	"lupa": ["Lupa", "Ves todos los colores ocultos"],
	"ganzua": ["Ganzúa", "Los candados empiezan abiertos"],
	"cadena": ["Reacción en cadena", "Cada tubo completado: +2 movimientos"],
	"codicia": ["Codicia", "Monedas x2, pero -3 movimientos por nivel"],
	"corazon": ["Corazón", "+1 vida ahora"],
	"rebobinar": ["Rebobinar", "+2 cargas de deshacer"],
	"brujula": ["Brújula", "+2 pistas"],
}
const UNIQUE_RELICS := ["reserva", "lupa", "ganzua", "cadena", "codicia"]

var screen := SCR_MENU
var font: Font = ThemeDB.fallback_font

# Run
var run_seed := 0
var run_rng := RandomNumberGenerator.new()
var is_daily := false
var run_level := 1
var hearts := 3
var run_undo := 0
var run_hint := 0
var relics: Dictionary = {}
var run_gain := 0
var run_cleared := 0
var over_win := false
var over_text := ""
var choices: Array = []

# Nivel
var ncol := 3
var tubes: Array = []
var masks: Array = []
var locked_idx := -1
var lock_open := true
var moves_left := 0
var budget := 0
var solver_len := 0
var level_tag := ""
var init_snap: Dictionary = {}
var history: Array = []
var selected := -1
var combo := 0
var combo_bonus := 0
var stars := 0
var base_reward := 0
var ad_used := false
var ad_fail_used := false
var fail_reason := ""
var fail_is_moves := false
var hint_from := -1
var hint_to := -1

# Efectos
var particles: Array = []
var floats: Array = []
var anim: Dictionary = {}
var shake := 0.0
var banner_t := 0.0

# Persistente
var coins := 0
var best_level := 0
var runs_won := 0
var up_heart := 0
var up_undo := 0
var up_coins := 0

var glass_sb: StyleBoxFlat
var fog_sb: StyleBoxFlat
var card_sb: StyleBoxFlat
var seg_sbs: Array = []
var btn_green_sb: StyleBoxFlat
var btn_purple_sb: StyleBoxFlat
var btn_blue_sb: StyleBoxFlat
var btn_dark_sb: StyleBoxFlat
var btn_red_sb: StyleBoxFlat
var player: AudioStreamPlayer
var sounds: Dictionary = {}


func _ready() -> void:
	load_progress()
	glass_sb = make_box(Color(1, 1, 1, 0.07), 38)
	glass_sb.border_color = Color(1, 1, 1, 0.35)
	glass_sb.set_border_width_all(4)
	fog_sb = make_box(Color("#3a3a55"), 14)
	card_sb = make_box(Color("#2d2d4a"), 28)
	card_sb.border_color = Color("#ffd166")
	card_sb.set_border_width_all(3)
	for c in COLORS:
		seg_sbs.append(make_box(c, 14))
	btn_green_sb = make_box(Color("#06d6a0"), 30)
	btn_purple_sb = make_box(Color("#8338ec"), 30)
	btn_blue_sb = make_box(Color("#3a86ff"), 30)
	btn_dark_sb = make_box(Color("#2d2d4a"), 30)
	btn_red_sb = make_box(Color("#c9184a"), 30)
	player = AudioStreamPlayer.new()
	add_child(player)
	sounds = {
		"pick": make_tone(660.0, 760.0, 0.06),
		"pour": make_tone(420.0, 520.0, 0.12),
		"complete": make_tone(880.0, 1320.0, 0.25),
		"win": make_tone(523.0, 1046.0, 0.6),
		"fail": make_tone(300.0, 140.0, 0.45),
		"unlock": make_tone(700.0, 1400.0, 0.3),
	}
	screen = SCR_MENU


func make_box(c: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(radius)
	return sb


# ---------- Persistencia ----------

func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		coins = cfg.get_value("p", "coins", 0)
		best_level = cfg.get_value("p", "best_level", 0)
		runs_won = cfg.get_value("p", "runs_won", 0)
		up_heart = cfg.get_value("p", "up_heart", 0)
		up_undo = cfg.get_value("p", "up_undo", 0)
		up_coins = cfg.get_value("p", "up_coins", 0)


func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("p", "coins", coins)
	cfg.set_value("p", "best_level", best_level)
	cfg.set_value("p", "runs_won", runs_won)
	cfg.set_value("p", "up_heart", up_heart)
	cfg.set_value("p", "up_undo", up_undo)
	cfg.set_value("p", "up_coins", up_coins)
	cfg.save(SAVE_PATH)


# ---------- Audio ----------

func make_tone(f0: float, f1: float, dur: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		phase += TAU * lerpf(f0, f1, t) / rate
		var s := sin(phase) * (1.0 - t) * 0.4
		var v := int(clampf(s, -1.0, 1.0) * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


func play_sfx(sfx_name: String) -> void:
	if player == null or not sounds.has(sfx_name):
		return
	player.stream = sounds[sfx_name]
	player.play()


func buzz(ms: int) -> void:
	Input.vibrate_handheld(ms)


# ---------- Solver (A* ponderado) ----------

static func tube_done(t: Array) -> bool:
	if t.size() != CAP:
		return false
	for x in t:
		if x != t[0]:
			return false
	return true


static func top_run(t: Array) -> int:
	if t.is_empty():
		return 0
	var c = t[t.size() - 1]
	var n := 0
	for i in range(t.size() - 1, -1, -1):
		if t[i] == c:
			n += 1
		else:
			break
	return n


static func state_solved(st: Array) -> bool:
	for t in st:
		if not t.is_empty() and not tube_done(t):
			return false
	return true


static func lock_active(st: Array, lk: int) -> bool:
	if lk < 0:
		return false
	for t in st:
		if tube_done(t):
			return false
	return true


static func heur(st: Array, nc: int) -> int:
	var blocks := 0
	for t in st:
		var prev := -1
		for x in t:
			if x != prev:
				blocks += 1
				prev = x
	return maxi(0, blocks - nc)


static func skey(st: Array, lk: int) -> String:
	var parts := PackedStringArray()
	for t in st:
		var s := ""
		for x in t:
			s += char(65 + x)
		parts.append(s)
	var lock_s := ""
	if lock_active(st, lk):
		lock_s = "#" + parts[lk]
	parts.sort()
	return "|".join(parts) + lock_s


static func hpush(h: Array, v: int) -> void:
	h.append(v)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if h[p] <= h[i]:
			break
		var tmp = h[p]
		h[p] = h[i]
		h[i] = tmp
		i = p


static func hpop(h: Array) -> int:
	var top: int = h[0]
	var last: int = h.pop_back()
	if not h.is_empty():
		h[0] = last
		var i := 0
		var n := h.size()
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < n and h[l] < h[m]:
				m = l
			if r < n and h[r] < h[m]:
				m = r
			if m == i:
				break
			var tmp = h[m]
			h[m] = h[i]
			h[i] = tmp
			i = m
	return top


## Devuelve {"ok": bool, "path": [[from, to], ...]}.
static func solve(start: Array, lk: int, cap_nodes: int, nc: int) -> Dictionary:
	if state_solved(start):
		return {"ok": true, "path": []}
	var states: Array = [start]
	var gs: Array = [0]
	var parents: Array = [-1]
	var mvs: Array = [-1]
	var heap: Array = []
	var seen := {}
	seen[skey(start, lk)] = 0
	hpush(heap, (2 * heur(start, nc)) * PRI + 0)
	var expanded := 0
	while not heap.is_empty() and expanded < cap_nodes:
		var v := hpop(heap)
		var id := v % PRI
		var st: Array = states[id]
		var g: int = gs[id]
		expanded += 1
		var active := lock_active(st, lk)
		var n := st.size()
		for f in n:
			var a: Array = st[f]
			if a.is_empty() or (active and f == lk):
				continue
			var run := top_run(a)
			var c = a[a.size() - 1]
			var uniform := run == a.size()
			if uniform and a.size() == CAP:
				continue
			for t in n:
				if t == f or (active and t == lk):
					continue
				var b: Array = st[t]
				if b.size() >= CAP:
					continue
				if b.is_empty():
					if uniform:
						continue
				elif b[b.size() - 1] != c:
					continue
				var na: Array = a.duplicate()
				var nb: Array = b.duplicate()
				while not na.is_empty() and nb.size() < CAP and na[na.size() - 1] == c:
					nb.append(na.pop_back())
				var ns: Array = st.duplicate()
				ns[f] = na
				ns[t] = nb
				var k := skey(ns, lk)
				if seen.has(k) and seen[k] <= g + 1:
					continue
				seen[k] = g + 1
				var nid := states.size()
				states.append(ns)
				gs.append(g + 1)
				parents.append(id)
				mvs.append(f * 64 + t)
				if state_solved(ns):
					var path: Array = []
					var cur := nid
					while parents[cur] != -1:
						var m: int = mvs[cur]
						path.push_front([m / 64, m % 64])
						cur = parents[cur]
					return {"ok": true, "path": path}
				hpush(heap, (g + 1 + 2 * heur(ns, nc)) * PRI + nid)
	return {"ok": false, "path": []}


# ---------- Run ----------

func start_run(daily: bool) -> void:
	is_daily = daily
	if daily:
		var d: Dictionary = Time.get_date_dict_from_system()
		run_seed = int(d["year"]) * 10000 + int(d["month"]) * 100 + int(d["day"])
	else:
		run_seed = randi() % 1000000
	run_rng.seed = run_seed + 99
	run_level = 1
	hearts = 3 + up_heart
	run_undo = 1 + up_undo
	run_hint = 1
	relics = {}
	run_gain = 0
	run_cleared = 0
	build_level()


func has_relic(id: String) -> bool:
	return relics.get(id, 0) > 0


func is_boss(lv: int) -> bool:
	return lv % 4 == 0


func build_level() -> void:
	var cfg: Array = LEVELS[run_level - 1]
	ncol = cfg[0]
	var empties: int = cfg[1]
	var use_hidden: bool = cfg[2] == 1
	var use_lock: bool = cfg[3] == 1
	var slack: int = cfg[4]
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed * 100 + run_level
	var found := false
	var base: Array = []
	var lk := -1
	while not found:
		for attempt in 12:
			var pool: Array = []
			for c in ncol:
				for i in CAP:
					pool.append(c)
			for i in range(pool.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var tmp = pool[i]
				pool[i] = pool[j]
				pool[j] = tmp
			base = []
			for i in ncol:
				base.append(pool.slice(i * CAP, (i + 1) * CAP))
			for i in empties:
				base.append([])
			lk = rng.randi_range(0, ncol - 1) if use_lock else -1
			if state_solved(base):
				continue
			var res := solve(base, lk, SOLVE_CAP_GEN, ncol)
			if res["ok"]:
				solver_len = res["path"].size()
				found = true
				break
		if not found:
			empties += 1  # Red de seguridad: si no hay tablero resoluble, añade un tubo vacío.
	tubes = base
	locked_idx = lk
	if has_relic("ganzua"):
		locked_idx = -1
	if has_relic("reserva"):
		tubes.append([])
	lock_open = locked_idx < 0
	masks = []
	for t in tubes:
		var hm: Array = []
		for k in t.size():
			hm.append(use_hidden and not has_relic("lupa") and k < mini(2, t.size() - 1))
		masks.append(hm)
	budget = solver_len + slack + 3 * relics.get("reloj", 0) - 3 * relics.get("codicia", 0)
	budget = maxi(budget, solver_len)
	moves_left = budget
	var tags: Array = []
	if is_boss(run_level):
		tags.append("JEFE")
	if use_hidden and not has_relic("lupa"):
		tags.append("colores ocultos")
	if locked_idx >= 0:
		tags.append("candado: se abre al completar un tubo")
	if cfg[1] == 1:
		tags.append("un solo tubo vacío")
	level_tag = " · ".join(tags)
	selected = -1
	combo = 0
	combo_bonus = 0
	history = []
	hint_from = -1
	hint_to = -1
	ad_used = false
	ad_fail_used = false
	anim = {}
	init_snap = snapshot()
	banner_t = 0.0
	screen = SCR_PLAY
	queue_redraw()


func snapshot() -> Dictionary:
	var tc: Array = []
	for t in tubes:
		tc.append(t.duplicate())
	var hc: Array = []
	for h in masks:
		hc.append(h.duplicate())
	return {"tubes": tc, "masks": hc, "moves": moves_left, "lock": lock_open, "combo": combo, "cb": combo_bonus}


func restore(s: Dictionary) -> void:
	tubes = []
	for t in s["tubes"]:
		tubes.append(t.duplicate())
	masks = []
	for h in s["masks"]:
		masks.append(h.duplicate())
	moves_left = s["moves"]
	lock_open = s["lock"]
	combo = s["combo"]
	combo_bonus = s["cb"]
	selected = -1
	hint_from = -1
	hint_to = -1


func is_locked(i: int) -> bool:
	return i == locked_idx and not lock_open


func legal(f: int, t: int) -> bool:
	if f == t or is_locked(f) or is_locked(t):
		return false
	var a: Array = tubes[f]
	var b: Array = tubes[t]
	if a.is_empty() or b.size() >= CAP:
		return false
	if b.is_empty():
		return true
	return b[b.size() - 1] == a[a.size() - 1]


func any_legal() -> bool:
	for f in tubes.size():
		for t in tubes.size():
			if legal(f, t):
				return true
	return false


func level_solved() -> bool:
	return state_solved(tubes)


func add_float(txt: String, p: Vector2, c: Color, size: int = 34) -> void:
	floats.append({"txt": txt, "p": p, "life": 1.2, "c": c, "size": size})


func try_move(from: int, to: int) -> void:
	hint_from = -1
	hint_to = -1
	history.append(snapshot())
	if history.size() > 80:
		history.pop_front()
	var a: Array = tubes[from]
	var b: Array = tubes[to]
	var ha: Array = masks[from]
	var hb: Array = masks[to]
	var c: int = a[a.size() - 1]
	var count := 0
	while not a.is_empty() and b.size() < CAP and a[a.size() - 1] == c:
		b.append(a.pop_back())
		ha.pop_back()
		hb.append(false)
		count += 1
	if not ha.is_empty():
		if ha[ha.size() - 1]:
			ha[ha.size() - 1] = false
			add_float("¡Revelado!", top_point(from), Color("#aaaacc"), 24)
	moves_left -= 1
	anim = {"src": top_point(from), "dst": top_point(to), "color": c, "count": count, "t": 0.0}
	play_sfx("pour")
	buzz(15)
	burst(top_point(to), COLORS[c], 10)
	if tube_done(b):
		combo += 1
		combo_bonus += 5 * combo
		play_sfx("complete")
		buzz(40)
		burst(top_point(to), COLORS[c], 32 + combo * 8)
		shake = 10.0 + float(mini(combo, 5)) * 2.5
		if combo >= 2:
			add_float("¡COMBO x%d!" % combo, Vector2(SCREEN.x / 2.0, 520), Color("#ffd166"), 52)
		if has_relic("cadena"):
			moves_left += 2
			add_float("+2 mov", top_point(to) + Vector2(0, -40), Color("#06d6a0"), 32)
		if not lock_open:
			lock_open = true
			play_sfx("unlock")
			add_float("¡Candado abierto!", top_point(locked_idx), Color("#ffd166"), 30)
	else:
		combo = 0
	if level_solved():
		on_level_won()
	elif moves_left <= 0:
		fail("Te has quedado sin movimientos", true)
	elif not any_legal():
		fail("Atascado: no quedan jugadas", false)


func fail(reason: String, by_moves: bool) -> void:
	fail_reason = reason
	fail_is_moves = by_moves
	screen = SCR_FAIL
	shake = 16.0
	play_sfx("fail")
	buzz(250)


func undo() -> void:
	if run_undo <= 0 or history.is_empty():
		return
	if screen != SCR_PLAY and screen != SCR_FAIL:
		return
	restore(history.pop_back())
	run_undo -= 1
	screen = SCR_PLAY
	play_sfx("pick")


func hint() -> void:
	if screen != SCR_PLAY or run_hint <= 0:
		return
	var lk := locked_idx if not lock_open else -1
	var res := solve(tubes, lk, SOLVE_CAP_HINT, ncol)
	if res["ok"] and not res["path"].is_empty():
		var mv: Array = res["path"][0]
		hint_from = mv[0]
		hint_to = mv[1]
		run_hint -= 1
		var need: int = res["path"].size()
		var col := Color("#06d6a0") if need <= moves_left else Color("#ff9ecd")
		add_float("Faltan unos %d movimientos" % need, Vector2(SCREEN.x / 2.0, 1150), col, 26)
	else:
		add_float("Sin salida desde aquí: deshaz", Vector2(SCREEN.x / 2.0, 1150), Color("#ff9ecd"), 28)
	play_sfx("pick")


func retry_level() -> void:
	hearts -= 1
	if hearts <= 0:
		end_run(false, "Te has quedado sin vidas")
		return
	restore(init_snap)
	history = []
	screen = SCR_PLAY
	add_float("-1 vida", Vector2(SCREEN.x / 2.0, 600), Color("#ef476f"), 48)


## PLACEHOLDER de anuncio recompensado: aquí iría el SDK de anuncios (p. ej. AdMob).
func show_rewarded_ad(on_reward: Callable) -> void:
	on_reward.call()


func _ad_extra_moves() -> void:
	ad_fail_used = true
	moves_left += 5
	screen = SCR_PLAY
	add_float("+5 movimientos", Vector2(SCREEN.x / 2.0, 600), Color("#06d6a0"), 44)


func _ad_double() -> void:
	ad_used = true
	coins += base_reward
	run_gain += base_reward
	burst(Vector2(SCREEN.x / 2.0, 800.0), Color("#ffd166"), 40)
	save_progress()


func on_level_won() -> void:
	screen = SCR_WIN
	var extra := budget - solver_len
	if moves_left >= extra:
		stars = 3
	elif moves_left * 2 >= extra:
		stars = 2
	else:
		stars = 1
	var mult := 1.0
	if is_boss(run_level):
		mult *= 2.0
	if has_relic("codicia"):
		mult *= 2.0
	if up_coins > 0:
		mult *= 1.1
	base_reward = int(round((8.0 + stars * 6.0 + combo_bonus + moves_left * 2.0) * mult))
	coins += base_reward
	run_gain += base_reward
	run_cleared += 1
	best_level = maxi(best_level, run_level)
	shake = 14.0
	banner_t = 0.0
	play_sfx("win")
	buzz(120)
	for i in 3:
		burst(Vector2(randf_range(160.0, 560.0), randf_range(300.0, 600.0)), COLORS[randi() % COLORS.size()], 40)
	save_progress()


func go_next() -> void:
	if run_level >= RUN_LEN:
		end_run(true, "¡Run completada!")
		return
	var pool: Array = []
	for id in RELICS.keys():
		if id in UNIQUE_RELICS and has_relic(id):
			continue
		if id == "reloj" and relics.get("reloj", 0) >= 2:
			continue
		pool.append(id)
	for i in range(pool.size() - 1, 0, -1):
		var j := run_rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	choices = pool.slice(0, 3)
	screen = SCR_CHOOSE


func pick_relic(idx: int) -> void:
	var id: String = choices[idx]
	relics[id] = relics.get(id, 0) + 1
	match id:
		"corazon":
			hearts += 1
		"rebobinar":
			run_undo += 2
		"brujula":
			run_hint += 2
	play_sfx("complete")
	advance()


func advance() -> void:
	run_level += 1
	build_level()


func shop_buy(kind: String) -> void:
	if kind == "heart" and coins >= 40:
		coins -= 40
		hearts += 1
	elif kind == "undo" and coins >= 25:
		coins -= 25
		run_undo += 1
	else:
		add_float("No tienes monedas", Vector2(SCREEN.x / 2.0, 940), Color("#ff9ecd"), 28)
		return
	play_sfx("pick")
	save_progress()


func end_run(win: bool, text: String) -> void:
	over_win = win
	over_text = text
	if win:
		runs_won += 1
		coins += 50
		run_gain += 50
	screen = SCR_OVER
	save_progress()


func buy_meta(kind: String) -> void:
	var cost := 0
	if kind == "heart" and up_heart == 0:
		cost = 150
	elif kind == "undo" and up_undo == 0:
		cost = 60
	elif kind == "coins" and up_coins == 0:
		cost = 120
	if cost == 0 or coins < cost:
		return
	coins -= cost
	match kind:
		"heart":
			up_heart = 1
		"undo":
			up_undo = 1
		"coins":
			up_coins = 1
	play_sfx("complete")
	save_progress()


# ---------- Geometría e input ----------

func tube_base_rect(i: int) -> Rect2:
	var n := tubes.size()
	var cols := 4 if n <= 12 else 5
	cols = mini(n, cols)
	var step := 160.0 if cols <= 4 else 136.0
	var col := i % cols
	var row := i / cols
	var x0 := (SCREEN.x - cols * step) / 2.0 + col * step + (step - TUBE_W) / 2.0
	var y0 := 215.0 + row * 325.0
	return Rect2(x0, y0, TUBE_W, TUBE_H)


func top_point(i: int) -> Vector2:
	var r := tube_base_rect(i)
	return Vector2(r.get_center().x, r.position.y + 10.0)


func tube_at(pos: Vector2) -> int:
	for i in tubes.size():
		if tube_base_rect(i).grow(18).has_point(pos):
			return i
	return -1


func card_rect(i: int) -> Rect2:
	return Rect2(60, 300 + i * 210, 600, 185)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var pos: Vector2 = event.position
	match screen:
		SCR_MENU:
			if MENU_PLAY.has_point(pos):
				start_run(false)
			elif MENU_DAILY.has_point(pos):
				start_run(true)
			elif MENU_UP_HEART.has_point(pos):
				buy_meta("heart")
			elif MENU_UP_UNDO.has_point(pos):
				buy_meta("undo")
			elif MENU_UP_COINS.has_point(pos):
				buy_meta("coins")
		SCR_PLAY:
			if BTN_UNDO.has_point(pos):
				undo()
			elif BTN_HINT.has_point(pos):
				hint()
			elif BTN_QUIT.has_point(pos):
				end_run(false, "Has abandonado la run")
			else:
				handle_tube_tap(pos)
		SCR_WIN:
			if NEXT_RECT.has_point(pos):
				go_next()
			elif AD_RECT.has_point(pos) and not ad_used:
				show_rewarded_ad(_ad_double)
		SCR_FAIL:
			if FAIL_UNDO.has_point(pos) and run_undo > 0 and not history.is_empty():
				undo()
			elif FAIL_AD.has_point(pos) and fail_is_moves and not ad_fail_used:
				show_rewarded_ad(_ad_extra_moves)
			elif FAIL_RETRY.has_point(pos):
				retry_level()
		SCR_CHOOSE:
			for i in choices.size():
				if card_rect(i).has_point(pos):
					pick_relic(i)
					return
			if SHOP_HEART.has_point(pos):
				shop_buy("heart")
			elif SHOP_UNDO.has_point(pos):
				shop_buy("undo")
			elif SHOP_SKIP.has_point(pos):
				coins += 15
				run_gain += 15
				save_progress()
				advance()
		SCR_OVER:
			if NEXT_RECT.has_point(pos):
				screen = SCR_MENU


func handle_tube_tap(pos: Vector2) -> void:
	var idx := tube_at(pos)
	if idx == -1:
		selected = -1
		return
	if is_locked(idx):
		shake = 5.0
		add_float("Bloqueado", top_point(idx), Color("#ff9ecd"), 26)
		buzz(30)
		selected = -1
		return
	if selected == -1:
		if not tubes[idx].is_empty():
			selected = idx
			play_sfx("pick")
			buzz(10)
	elif selected == idx:
		selected = -1
	elif legal(selected, idx):
		try_move(selected, idx)
		selected = -1
	else:
		selected = idx if not tubes[idx].is_empty() else -1
		if selected != -1:
			play_sfx("pick")


# ---------- Efectos ----------

func burst(at: Vector2, col: Color, n: int) -> void:
	if particles.size() > 450:
		return
	for i in n:
		var ang := randf() * TAU
		var spd := randf_range(180.0, 650.0)
		particles.append({"p": at, "v": Vector2(cos(ang), sin(ang)) * spd, "c": col,
			"life": randf_range(0.5, 1.0), "r": randf_range(5.0, 11.0)})


func _process(delta: float) -> void:
	for p in particles:
		p.v.y += 900.0 * delta
		p.p += p.v * delta
		p.life -= delta
	particles = particles.filter(func(p): return p.life > 0.0)
	for f in floats:
		f.p.y -= 60.0 * delta
		f.life -= delta
	floats = floats.filter(func(f): return f.life > 0.0)
	shake = maxf(0.0, shake - 40.0 * delta)
	banner_t += delta
	if not anim.is_empty():
		anim.t += delta / 0.26
		if anim.t >= 1.0:
			anim = {}
	queue_redraw()


# ---------- Dibujo ----------

func draw_button(r: Rect2, sb: StyleBoxFlat, label: String, size: int, col: Color) -> void:
	draw_style_box(sb, r)
	draw_string(font, r.position + Vector2(0, r.size.y * 0.5 + size * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, size, col)


func text_c(y: float, txt: String, size: int, col: Color) -> void:
	draw_string(font, Vector2(0, y), txt, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, size, col)


func _draw() -> void:
	var off := Vector2.ZERO
	if shake > 0.0:
		off = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
	draw_set_transform(off)
	var bg := Color("#1b1b2f")
	if screen == SCR_PLAY and is_boss(run_level):
		bg = Color("#2a1630")
	draw_rect(Rect2(Vector2(-40, -40), SCREEN + Vector2(80, 80)), bg)
	match screen:
		SCR_MENU:
			_draw_menu()
		SCR_PLAY:
			_draw_play()
		SCR_WIN:
			_draw_play()
			_draw_win()
		SCR_FAIL:
			_draw_play()
			_draw_fail()
		SCR_CHOOSE:
			_draw_choose()
		SCR_OVER:
			_draw_over()
	for p in particles:
		draw_circle(p.p, p.r * p.life, p.c)
	for f in floats:
		var c: Color = f.c
		c.a = clampf(f.life, 0.0, 1.0)
		text_c(f.p.y, f.txt, f.size, c)
	draw_set_transform(Vector2.ZERO)


func _draw_menu() -> void:
	text_c(220, "SORT ROGUE", 80, Color.WHITE)
	text_c(285, "Monedas %d  ·  Mejor nivel %d/%d  ·  Runs ganadas %d" % [coins, best_level, RUN_LEN, runs_won], 24, Color("#ffd166"))
	text_c(340, "12 niveles · 3 jefes · movimientos contados · vidas limitadas", 22, Color("#aaaacc"))
	text_c(380, "Si te quedas sin movimientos o te atascas, pierdes una vida.", 22, Color("#aaaacc"))
	draw_button(MENU_PLAY, btn_green_sb, "Jugar run", 40, Color("#10101e"))
	draw_button(MENU_DAILY, btn_purple_sb, "Reto diario", 38, Color.WHITE)
	text_c(712, "Mejoras permanentes", 26, Color.WHITE)
	draw_button(MENU_UP_HEART, btn_dark_sb, "Vida inicial +1: comprada" if up_heart > 0 else "Vida inicial +1  (150)", 28, Color.WHITE)
	draw_button(MENU_UP_UNDO, btn_dark_sb, "Deshacer inicial +1: comprado" if up_undo > 0 else "Deshacer inicial +1  (60)", 28, Color.WHITE)
	draw_button(MENU_UP_COINS, btn_dark_sb, "+10% monedas: comprado" if up_coins > 0 else "+10% monedas  (120)", 28, Color.WHITE)


func _draw_play() -> void:
	var title := "Nivel %d/%d" % [run_level, RUN_LEN]
	if is_boss(run_level):
		title += "  JEFE"
	draw_string(font, Vector2(30, 70), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("#ff79c6") if is_boss(run_level) else Color.WHITE)
	draw_string(font, Vector2(30, 115), "Vidas %d   Monedas %d" % [hearts, coins], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("#ffd166"))
	var mcol := Color.WHITE
	if moves_left <= 3:
		mcol = Color("#ef476f").lerp(Color.WHITE, 0.5 + 0.5 * sin(banner_t * 10.0))
	draw_string(font, Vector2(470, 62), "MOVIMIENTOS", HORIZONTAL_ALIGNMENT_CENTER, 230, 20, Color("#aaaacc"))
	draw_string(font, Vector2(470, 118), str(moves_left), HORIZONTAL_ALIGNMENT_CENTER, 230, 58, mcol)
	if level_tag != "":
		text_c(160, level_tag, 22, Color("#ff9ecd"))
	if not relics.is_empty():
		var names: Array = []
		for id in relics.keys():
			names.append(RELICS[id][0] + ("" if relics[id] == 1 else " x%d" % relics[id]))
		text_c(190, ", ".join(names), 18, Color("#8a8ab0"))

	for i in tubes.size():
		var r := tube_base_rect(i)
		if i == selected:
			r.position.y -= 28.0
		if i == hint_from or i == hint_to:
			var hc := Color("#ffd166")
			hc.a = 0.5 + 0.5 * sin(banner_t * 8.0)
			draw_rect(tube_base_rect(i).grow(14), hc, false, 5.0)
		draw_style_box(glass_sb, r.grow(8))
		var t: Array = tubes[i]
		for k in t.size():
			var seg_y := r.end.y - 10.0 - (k + 1) * SEG_H + 4.0
			var sr := Rect2(r.position.x + 9.0, seg_y, r.size.x - 18.0, SEG_H - 8.0)
			if masks[i][k]:
				draw_style_box(fog_sb, sr)
				draw_string(font, sr.position + Vector2(0, sr.size.y * 0.72), "?", HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 36, Color("#8a8ab0"))
			else:
				draw_style_box(seg_sbs[t[k]], sr)
		if tube_done(t):
			draw_rect(r.grow(10), Color(1, 1, 1, 0.25 + 0.15 * sin(banner_t * 6.0)), false, 3.0)
		if is_locked(i):
			draw_rect(r.grow(8), Color(0, 0, 0, 0.55))
			var c := r.get_center()
			draw_arc(c + Vector2(0, -14), 18.0, PI, TAU, 16, Color("#ffd166"), 6.0)
			draw_rect(Rect2(c.x - 26, c.y - 14, 52, 42), Color("#ffd166"))
			draw_circle(c + Vector2(0, 6), 6.0, Color("#2a1630"))

	if not anim.is_empty():
		var t: float = anim.t
		var e := t * t * (3.0 - 2.0 * t)
		var p: Vector2 = anim.src.lerp(anim.dst, e)
		p.y -= sin(t * PI) * 140.0
		var h: float = 14.0 * float(anim["count"])
		draw_style_box(seg_sbs[anim.color], Rect2(p.x - 34, p.y - h, 68, h))

	draw_button(BTN_UNDO, btn_dark_sb, "Deshacer (%d)" % run_undo, 26, Color.WHITE)
	draw_button(BTN_HINT, btn_dark_sb, "Pista (%d)" % run_hint, 26, Color.WHITE)
	draw_button(BTN_QUIT, btn_dark_sb, "Rendirse", 26, Color("#ff9ecd"))


func _draw_win() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0, 0, 0, 0.5))
	var words := ["", "Por los pelos", "¡Bien!", "¡PERFECTO!"]
	var pulse := 1.0 + 0.06 * sin(banner_t * 8.0)
	text_c(460, words[stars], int(64 * pulse), Color("#ffd166"))
	for s in 3:
		var c := Color("#ffd166") if s < stars else Color(1, 1, 1, 0.2)
		draw_circle(Vector2(SCREEN.x / 2.0 + (s - 1) * 110.0, 550.0), 36.0, c)
	text_c(650, "+%d monedas" % base_reward, 38, Color.WHITE)
	text_c(700, "Movimientos sobrantes %d · bonus combo %d" % [moves_left, combo_bonus], 22, Color("#aaaacc"))
	draw_button(NEXT_RECT, btn_green_sb, "Continuar" if run_level < RUN_LEN else "Terminar run", 36, Color("#10101e"))
	draw_button(AD_RECT, btn_purple_sb, "Recompensa cobrada" if ad_used else "Ver anuncio: x2 monedas", 28, Color.WHITE)


func _draw_fail() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0, 0, 0, 0.6))
	text_c(460, fail_reason, 40, Color("#ef476f"))
	text_c(530, "Vidas: %d" % hearts, 32, Color.WHITE)
	var can_undo := run_undo > 0 and not history.is_empty()
	draw_button(FAIL_UNDO, btn_blue_sb if can_undo else btn_dark_sb, "Deshacer (%d)" % run_undo, 30, Color.WHITE if can_undo else Color("#666688"))
	var can_ad := fail_is_moves and not ad_fail_used
	draw_button(FAIL_AD, btn_purple_sb if can_ad else btn_dark_sb, "Anuncio: +5 movimientos" if can_ad else "Anuncio no disponible", 28, Color.WHITE if can_ad else Color("#666688"))
	draw_button(FAIL_RETRY, btn_red_sb, "Reintentar nivel (-1 vida)" if hearts > 1 else "Rendirse (sin vidas)", 28, Color.WHITE)


func _draw_choose() -> void:
	text_c(150, "Nivel %d superado" % run_level, 28, Color("#aaaacc"))
	text_c(220, "Elige una reliquia", 52, Color.WHITE)
	text_c(270, "Vidas %d · Deshacer %d · Pistas %d · Monedas %d" % [hearts, run_undo, run_hint, coins], 22, Color("#ffd166"))
	for i in choices.size():
		var id: String = choices[i]
		var r := card_rect(i)
		draw_style_box(card_sb, r)
		draw_string(font, r.position + Vector2(30, 75), RELICS[id][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 42, Color("#ffd166"))
		draw_string(font, r.position + Vector2(30, 135), RELICS[id][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color.WHITE)
	draw_button(SHOP_HEART, btn_dark_sb, "Comprar vida (40)", 26, Color.WHITE)
	draw_button(SHOP_UNDO, btn_dark_sb, "Comprar deshacer (25)", 26, Color.WHITE)
	draw_button(SHOP_SKIP, btn_dark_sb, "Saltar: +15 monedas", 26, Color("#aaaacc"))


func _draw_over() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0, 0, 0, 0.45))
	text_c(360, over_text, 50, Color("#ffd166") if over_win else Color("#ef476f"))
	text_c(450, "Niveles superados: %d/%d" % [run_cleared, RUN_LEN], 32, Color.WHITE)
	text_c(510, "Monedas ganadas: %d" % run_gain, 32, Color.WHITE)
	text_c(570, "Total: %d monedas" % coins, 28, Color("#aaaacc"))
	if not over_win:
		text_c(660, "Gasta monedas en mejoras permanentes y vuelve a intentarlo", 22, Color("#aaaacc"))
	draw_button(NEXT_RECT, btn_blue_sb, "Volver al menú", 36, Color.WHITE)
