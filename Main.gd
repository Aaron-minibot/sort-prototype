extends Node2D
## Sort Rogue: puzzle de ordenar tubos con runs de 10 niveles.
## Entre niveles eliges una mejora, algunos niveles traen maldiciones, hay combos,
## niveles jefe cada 5, modo diario y mejoras permanentes que se compran con monedas.

const RUN_LEN := 10
const CAP := 4
const BASE_EMPTY := 2
const MAX_TUBES := 12
const SEG_H := 68.0
const TUBE_W := 110.0
const TUBE_H := 300.0
const SCREEN := Vector2(720, 1280)
const SAVE_PATH := "user://sortrogue.cfg"

const SCR_MENU := 0
const SCR_PLAY := 1
const SCR_WIN := 2
const SCR_CHOOSE := 3
const SCR_OVER := 4

const MENU_PLAY := Rect2(150, 470, 420, 100)
const MENU_DAILY := Rect2(150, 600, 420, 100)
const MENU_UP_UNDO := Rect2(150, 760, 420, 90)
const MENU_UP_COINS := Rect2(150, 880, 420, 90)
const BTN_UNDO := Rect2(30, 1196, 200, 64)
const BTN_HINT := Rect2(260, 1196, 200, 64)
const BTN_QUIT := Rect2(490, 1196, 200, 64)
const NEXT_RECT := Rect2(150, 820, 420, 96)
const AD_RECT := Rect2(150, 940, 420, 84)

const COLORS := [
	Color("#ef476f"), Color("#ffd166"), Color("#06d6a0"), Color("#118ab2"),
	Color("#8338ec"), Color("#fb5607"), Color("#3a86ff"), Color("#ff79c6"),
]
const POWERUPS := ["extra_tube", "undo", "hint", "coin2"]
const POWERUP_NAMES := {
	"extra_tube": "Tubo extra",
	"undo": "Deshacer +1",
	"hint": "Pista +1",
	"coin2": "Monedas x2",
}
const POWERUP_DESC := {
	"extra_tube": "Un tubo vacío más en los próximos niveles",
	"undo": "Una carga para deshacer un movimiento",
	"hint": "Una carga para ver una jugada recomendada",
	"coin2": "Doble de monedas en el siguiente nivel",
}

var screen := SCR_MENU
var tubes: Array = []
var level_colors := 2
var run_level := 1
var run_seed := 0
var is_daily := false
var run_rng := RandomNumberGenerator.new()
var run_undo := 0
var run_hint := 0
var run_extra := 0
var coin_mult_next := false
var run_cleared := 0
var run_gain := 0
var history: Array = []
var selected := -1
var moves := 0
var won := false
var stars := 0
var base_reward := 0
var ad_used := false
var curse := ""
var move_limit := 0
var combo := 0
var combo_best := 0
var combo_bonus := 0
var hint_from := -1
var hint_to := -1
var hud_msg := ""
var choices: Array = []
var over_win := false
var over_text := ""
var banner_t := 0.0
var particles: Array = []
var anim: Dictionary = {}
var shake := 0.0
var font: Font = ThemeDB.fallback_font

# Progreso persistente
var coins := 0
var streak := 0
var best_level := 0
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
var player: AudioStreamPlayer
var sounds: Dictionary = {}


func _ready() -> void:
	load_progress()
	glass_sb = make_box(Color(1, 1, 1, 0.07), 40)
	glass_sb.border_color = Color(1, 1, 1, 0.35)
	glass_sb.set_border_width_all(4)
	fog_sb = make_box(Color("#0c0c18"), 16)
	card_sb = make_box(Color("#2d2d4a"), 30)
	for c in COLORS:
		seg_sbs.append(make_box(c, 16))
	btn_green_sb = make_box(Color("#06d6a0"), 30)
	btn_purple_sb = make_box(Color("#8338ec"), 30)
	btn_blue_sb = make_box(Color("#3a86ff"), 30)
	btn_dark_sb = make_box(Color("#2d2d4a"), 30)

	player = AudioStreamPlayer.new()
	add_child(player)
	sounds = {
		"pick": make_tone(660.0, 760.0, 0.06),
		"pour": make_tone(420.0, 520.0, 0.12),
		"complete": make_tone(880.0, 1320.0, 0.25),
		"win": make_tone(523.0, 1046.0, 0.6),
		"fail": make_tone(300.0, 150.0, 0.4),
	}
	screen = SCR_MENU


func make_box(c: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(radius)
	return sb


# ---------- Progreso ----------

func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		coins = cfg.get_value("p", "coins", 0)
		streak = cfg.get_value("p", "streak", 0)
		best_level = cfg.get_value("p", "best_level", 0)
		up_undo = cfg.get_value("p", "up_undo", 0)
		up_coins = cfg.get_value("p", "up_coins", 0)


func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("p", "coins", coins)
	cfg.set_value("p", "streak", streak)
	cfg.set_value("p", "best_level", best_level)
	cfg.set_value("p", "up_undo", up_undo)
	cfg.set_value("p", "up_coins", up_coins)
	cfg.save(SAVE_PATH)


# ---------- Audio y háptica ----------

## Tono sintetizado en código (sin archivos de audio).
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
	player.stream = sounds[sfx_name]
	player.play()


# ---------- Runs y niveles ----------

func start_run(daily: bool) -> void:
	is_daily = daily
	if daily:
		var d: Dictionary = Time.get_date_dict_from_system()
		run_seed = int(d["year"]) * 10000 + int(d["month"]) * 100 + int(d["day"])
	else:
		run_seed = randi()
	run_rng.seed = run_seed + 99
	run_level = 1
	run_undo = up_undo
	run_hint = 0
	run_extra = 0
	coin_mult_next = false
	run_cleared = 0
	run_gain = 0
	streak = 0
	start_level()


func colors_for_level(lv: int) -> int:
	return clampi(2 + (lv - 1) / 2, 2, COLORS.size())


func is_boss(lv: int) -> bool:
	return lv % 5 == 0


func start_level() -> void:
	selected = -1
	moves = 0
	won = false
	stars = 0
	ad_used = false
	anim = {}
	history = []
	combo = 0
	combo_best = 0
	combo_bonus = 0
	hint_from = -1
	hint_to = -1
	curse = ""
	if run_level >= 3 and run_rng.randf() < 0.4:
		curse = "fog" if run_rng.randf() < 0.5 else "limit"
	generate(run_level)
	if curse == "limit":
		move_limit = current_par() * 2
	if curse == "fog":
		hud_msg = "Maldición: niebla. Solo ves el color superior."
	elif curse == "limit":
		hud_msg = "Maldición: máximo %d movimientos." % move_limit
	elif is_boss(run_level):
		hud_msg = "Nivel jefe: un color extra y recompensa doble."
	else:
		hud_msg = ""
	banner_t = 0.0
	screen = SCR_PLAY
	queue_redraw()


func current_par() -> int:
	return level_colors * 4


## Mismo seed de run + mismo nivel = mismo tablero.
func generate(lv: int) -> void:
	var n := colors_for_level(lv)
	if is_boss(lv):
		n = mini(n + 1, COLORS.size())
	level_colors = n
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed * 1000 + lv
	var empties := mini(BASE_EMPTY + run_extra, MAX_TUBES - n)
	var attempts := 0
	while true:
		var pool: Array = []
		for c in n:
			for i in CAP:
				pool.append(c)
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = pool[i]
			pool[i] = pool[j]
			pool[j] = tmp
		tubes = []
		for i in n:
			tubes.append(pool.slice(i * CAP, (i + 1) * CAP))
		for i in empties:
			tubes.append([])
		attempts += 1
		if not is_solved() or attempts > 20:
			break


func copy_tubes(src: Array) -> Array:
	var out: Array = []
	for t in src:
		out.append(t.duplicate())
	return out


func can_pour(from: int, to: int) -> bool:
	if from == to:
		return false
	var a: Array = tubes[from]
	var b: Array = tubes[to]
	if a.is_empty() or b.size() >= CAP:
		return false
	if b.is_empty():
		return true
	return b[b.size() - 1] == a[a.size() - 1]


## Vierte todos los segmentos superiores del mismo color. Devuelve [cantidad, color].
func pour(from: int, to: int) -> Array:
	var a: Array = tubes[from]
	var b: Array = tubes[to]
	var c: int = a[a.size() - 1]
	var count := 0
	while not a.is_empty() and b.size() < CAP and a[a.size() - 1] == c:
		b.append(a.pop_back())
		count += 1
	moves += 1
	return [count, c]


func is_tube_done(i: int) -> bool:
	var t: Array = tubes[i]
	if t.size() != CAP:
		return false
	for x in t:
		if x != t[0]:
			return false
	return true


func is_solved() -> bool:
	for i in tubes.size():
		var t: Array = tubes[i]
		if t.is_empty():
			continue
		if not is_tube_done(i):
			return false
	return true


func top_run(t: Array) -> int:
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


func try_move(from: int, to: int) -> void:
	hint_from = -1
	hint_to = -1
	history.append(copy_tubes(tubes))
	if history.size() > 60:
		history.pop_front()
	var color: int = tubes[from][tubes[from].size() - 1]
	var res := pour(from, to)
	var count: int = res[0]
	anim = {"src": top_point(from), "dst": top_point(to), "color": color, "count": count, "t": 0.0}
	play_sfx("pour")
	Input.vibrate_handheld(15)
	burst(top_point(to), COLORS[color], 10)
	if is_tube_done(to):
		combo += 1
		combo_best = maxi(combo_best, combo)
		combo_bonus += 5 * combo
		play_sfx("complete")
		Input.vibrate_handheld(40)
		burst(top_point(to), COLORS[color], 32)
		shake = 10.0 + float(mini(combo, 5)) * 2.0
		hud_msg = "¡Combo x%d!" % combo if combo >= 2 else hud_msg
	else:
		combo = 0
	if is_solved():
		on_level_won()
	elif curse == "limit" and moves > move_limit:
		fail_run("Te has pasado del límite de movimientos.")


func undo() -> void:
	if screen != SCR_PLAY or won or run_undo <= 0 or history.is_empty():
		return
	tubes = history.pop_back()
	run_undo -= 1
	moves = maxi(0, moves - 1)
	selected = -1
	combo = 0
	hint_from = -1
	hint_to = -1
	play_sfx("pick")
	queue_redraw()


func hint() -> void:
	if screen != SCR_PLAY or won or run_hint <= 0:
		return
	var best_score := -1
	for f in tubes.size():
		for t in tubes.size():
			if not can_pour(f, t):
				continue
			var score := 0
			if not tubes[t].is_empty():
				score = 1
				if tubes[t].size() + top_run(tubes[f]) == CAP:
					score = 3
			if score > best_score:
				best_score = score
				hint_from = f
				hint_to = t
	if best_score >= 0:
		run_hint -= 1
		selected = -1
		play_sfx("pick")


func on_level_won() -> void:
	won = true
	screen = SCR_WIN
	var par := current_par()
	if moves <= par:
		stars = 3
	elif moves <= par * 3 / 2:
		stars = 2
	else:
		stars = 1
	streak = streak + 1 if stars == 3 else 0
	var mult := 1.0
	if is_boss(run_level):
		mult *= 2.0
	if curse != "":
		mult *= 1.5
	if coin_mult_next:
		mult *= 2.0
		coin_mult_next = false
	if up_coins > 0:
		mult *= 1.1
	base_reward = int(round((10.0 + stars * 5.0 + mini(streak, 5) * 2.0 + combo_bonus) * mult))
	coins += base_reward
	run_gain += base_reward
	run_cleared += 1
	best_level = maxi(best_level, run_level)
	shake = 14.0
	play_sfx("win")
	Input.vibrate_handheld(120)
	for i in 3:
		burst(Vector2(randf_range(160.0, 560.0), randf_range(300.0, 600.0)), COLORS[randi() % COLORS.size()], 40)
	save_progress()


func fail_run(reason: String) -> void:
	if screen != SCR_PLAY:
		return
	over_win = false
	over_text = reason
	screen = SCR_OVER
	play_sfx("fail")
	Input.vibrate_handheld(200)
	save_progress()
	queue_redraw()


func go_choose() -> void:
	if run_level >= RUN_LEN:
		over_win = true
		over_text = "¡Run completada!"
		screen = SCR_OVER
		save_progress()
		return
	var pool: Array = POWERUPS.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := run_rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	choices = pool.slice(0, 3)
	screen = SCR_CHOOSE
	queue_redraw()


func choose_powerup(idx: int) -> void:
	var id: String = choices[idx]
	match id:
		"extra_tube":
			run_extra += 1
		"undo":
			run_undo += 1
		"hint":
			run_hint += 1
		"coin2":
			coin_mult_next = true
	play_sfx("pick")
	run_level += 1
	start_level()


func abandon_run() -> void:
	if screen != SCR_PLAY:
		return
	over_win = false
	over_text = "Has abandonado la run."
	screen = SCR_OVER
	save_progress()


## PLACEHOLDER de anuncio recompensado: aquí iría el SDK de anuncios (p. ej. AdMob).
func show_rewarded_ad(on_reward: Callable) -> void:
	on_reward.call()


func _grant_ad_reward() -> void:
	ad_used = true
	coins += base_reward
	run_gain += base_reward
	burst(Vector2(SCREEN.x / 2.0, 800.0), Color("#ffd166"), 40)
	save_progress()


func on_ad_pressed() -> void:
	if ad_used:
		return
	show_rewarded_ad(_grant_ad_reward)


func buy_upgrade(kind: String) -> void:
	if kind == "undo" and up_undo == 0 and coins >= 60:
		coins -= 60
		up_undo = 1
	elif kind == "coins" and up_coins == 0 and coins >= 120:
		coins -= 120
		up_coins = 1
	else:
		return
	play_sfx("complete")
	save_progress()


# ---------- Geometría e input ----------

func tube_base_rect(i: int) -> Rect2:
	var n := tubes.size()
	var cols := mini(n, 4)
	var col := i % cols
	var row := i / cols
	var total_w := cols * 150.0
	var x0 := (SCREEN.x - total_w) / 2.0 + col * 150.0 + 20.0
	var y0 := 200.0 + row * 340.0
	return Rect2(x0, y0, TUBE_W, TUBE_H)


func top_point(i: int) -> Vector2:
	var r := tube_base_rect(i)
	return Vector2(r.get_center().x, r.position.y + 10.0)


func tube_at(pos: Vector2) -> int:
	for i in tubes.size():
		if tube_base_rect(i).grow(16).has_point(pos):
			return i
	return -1


func card_rect(i: int) -> Rect2:
	return Rect2(60, 380 + i * 240, 600, 200)


func _unhandled_input(event: InputEvent) -> void:
	# Con emulate_mouse_from_touch, un toque en el móvil llega como clic de ratón.
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var pos: Vector2 = event.position
	match screen:
		SCR_MENU:
			if MENU_PLAY.has_point(pos):
				start_run(false)
			elif MENU_DAILY.has_point(pos):
				start_run(true)
			elif MENU_UP_UNDO.has_point(pos):
				buy_upgrade("undo")
			elif MENU_UP_COINS.has_point(pos):
				buy_upgrade("coins")
		SCR_PLAY:
			if BTN_UNDO.has_point(pos):
				undo()
			elif BTN_HINT.has_point(pos):
				hint()
			elif BTN_QUIT.has_point(pos):
				abandon_run()
			else:
				handle_tube_tap(pos)
		SCR_WIN:
			if NEXT_RECT.has_point(pos):
				go_choose()
			elif AD_RECT.has_point(pos):
				on_ad_pressed()
		SCR_CHOOSE:
			for i in choices.size():
				if card_rect(i).has_point(pos):
					choose_powerup(i)
					break
		SCR_OVER:
			if NEXT_RECT.has_point(pos):
				screen = SCR_MENU
				queue_redraw()
	queue_redraw()


func handle_tube_tap(pos: Vector2) -> void:
	if won:
		return
	var idx := tube_at(pos)
	if idx == -1:
		selected = -1
	elif selected == -1:
		if not tubes[idx].is_empty():
			selected = idx
			hint_from = -1
			hint_to = -1
			play_sfx("pick")
			Input.vibrate_handheld(10)
	elif selected == idx:
		selected = -1
	elif can_pour(selected, idx):
		try_move(selected, idx)
		selected = -1
	else:
		selected = idx if not tubes[idx].is_empty() else -1
		if selected != -1:
			play_sfx("pick")


# ---------- Partículas y animación ----------

func burst(at: Vector2, col: Color, n: int) -> void:
	if particles.size() > 400:
		return
	for i in n:
		var ang := randf() * TAU
		var spd := randf_range(180.0, 620.0)
		particles.append({
			"p": at,
			"v": Vector2(cos(ang), sin(ang)) * spd,
			"c": col,
			"life": randf_range(0.5, 1.0),
			"r": randf_range(5.0, 11.0),
		})


func _process(delta: float) -> void:
	for p in particles:
		p.v.y += 900.0 * delta
		p.p += p.v * delta
		p.life -= delta
	particles = particles.filter(func(p): return p.life > 0.0)
	shake = maxf(0.0, shake - 40.0 * delta)
	banner_t += delta
	if not anim.is_empty():
		anim.t += delta / 0.28
		if anim.t >= 1.0:
			anim = {}
	queue_redraw()


# ---------- Dibujo ----------

func draw_button(r: Rect2, sb: StyleBoxFlat, label: String, size: int, col: Color) -> void:
	draw_style_box(sb, r)
	draw_string(font, r.position + Vector2(0, r.size.y * 0.64), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, size, col)


func _draw() -> void:
	var off := Vector2.ZERO
	if shake > 0.0:
		off = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
	draw_set_transform(off)
	draw_rect(Rect2(Vector2(-40, -40), SCREEN + Vector2(80, 80)), Color("#1b1b2f"))
	draw_rect(Rect2(0, 0, SCREEN.x, 420), Color(1, 1, 1, 0.03))

	match screen:
		SCR_MENU:
			_draw_menu()
		SCR_PLAY:
			_draw_play()
		SCR_WIN:
			_draw_play()
			_draw_win_overlay()
		SCR_CHOOSE:
			_draw_choose()
		SCR_OVER:
			_draw_over()

	for p in particles:
		draw_circle(p.p, p.r * p.life, p.c)
	draw_set_transform(Vector2.ZERO)


func _draw_menu() -> void:
	draw_string(font, Vector2(0, 240), "SORT ROGUE", HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 76, Color.WHITE)
	draw_string(font, Vector2(0, 310), "Monedas %d   ·   Mejor nivel %d" % [coins, best_level], HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 32, Color("#ffd166"))
	draw_string(font, Vector2(0, 370), "Runs de %d niveles con mejoras y maldiciones" % RUN_LEN, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 24, Color("#aaaacc"))
	draw_button(MENU_PLAY, btn_green_sb, "Jugar run", 40, Color("#10101e"))
	draw_button(MENU_DAILY, btn_purple_sb, "Modo diario (hoy)", 36, Color.WHITE)
	var undo_label := "Deshacer inicial +1: comprado" if up_undo > 0 else "Deshacer inicial +1 (60)"
	draw_button(MENU_UP_UNDO, btn_dark_sb, undo_label, 28, Color.WHITE)
	var coins_label := "+10% monedas: comprado" if up_coins > 0 else "+10% monedas (120)"
	draw_button(MENU_UP_COINS, btn_dark_sb, coins_label, 28, Color.WHITE)


func _draw_play() -> void:
	draw_string(font, Vector2(40, 90), "Nivel %d/%d" % [run_level, RUN_LEN], HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color.WHITE)
	draw_string(font, Vector2(40, 140), "Movimientos %d%s" % [moves, ("/%d" % move_limit) if curse == "limit" else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("#aaaacc"))
	draw_string(font, Vector2(400, 90), "Monedas %d" % coins, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color("#ffd166"))
	draw_string(font, Vector2(400, 140), "Racha x%d   Combo x%d" % [streak, combo], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("#aaaacc"))
	if hud_msg != "":
		draw_string(font, Vector2(0, 186), hud_msg, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 24, Color("#ff9ecd"))

	for i in tubes.size():
		var r := tube_base_rect(i)
		if i == selected:
			r.position.y -= 30.0
		if i == hint_to or i == hint_from:
			draw_rect(tube_base_rect(i).grow(14), Color("#ffd166"), false, 5.0)
		draw_style_box(glass_sb, r.grow(8))
		var t: Array = tubes[i]
		for k in t.size():
			var seg_y := r.end.y - 10.0 - (k + 1) * SEG_H + 4.0
			var seg_rect := Rect2(r.position.x + 10.0, seg_y, r.size.x - 20.0, SEG_H - 8.0)
			var hidden := curse == "fog" and k < t.size() - 1
			if hidden:
				draw_style_box(fog_sb, seg_rect)
			else:
				draw_style_box(seg_sbs[t[k]], seg_rect)

	if not anim.is_empty():
		var t: float = anim.t
		var e := t * t * (3.0 - 2.0 * t)
		var p: Vector2 = anim.src.lerp(anim.dst, e)
		p.y -= sin(t * PI) * 140.0
		var h: float = 14.0 * float(anim["count"])
		draw_style_box(seg_sbs[anim.color], Rect2(p.x - 36, p.y - h, 72, h))

	draw_button(BTN_UNDO, btn_dark_sb, "Deshacer (%d)" % run_undo, 26, Color.WHITE)
	draw_button(BTN_HINT, btn_dark_sb, "Pista (%d)" % run_hint, 26, Color.WHITE)
	draw_button(BTN_QUIT, btn_dark_sb, "Salir", 26, Color("#ff9ecd"))


func _draw_win_overlay() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0, 0, 0, 0.45))
	var words := ["", "Bien", "¡Muy bien!", "¡PERFECTO!"]
	var pulse := 1.0 + 0.06 * sin(banner_t * 8.0)
	draw_string(font, Vector2(0, 470), words[stars], HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, int(64 * pulse), Color("#ffd166"))
	for s in 3:
		var c := Color("#ffd166") if s < stars else Color(1, 1, 1, 0.2)
		draw_circle(Vector2(SCREEN.x / 2.0 + (s - 1) * 110.0, 560.0), 36.0, c)
	draw_string(font, Vector2(0, 680), "+%d monedas" % base_reward, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 36, Color.WHITE)
	draw_button(NEXT_RECT, btn_green_sb, "Continuar", 36, Color("#10101e"))
	var ad_text := "Recompensa cobrada" if ad_used else "Ver anuncio: x2 monedas"
	draw_button(AD_RECT, btn_purple_sb, ad_text, 30, Color.WHITE)


func _draw_choose() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0, 0, 0, 0.4))
	draw_string(font, Vector2(0, 260), "Elige una mejora", HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 56, Color.WHITE)
	draw_string(font, Vector2(0, 310), "Nivel %d completado" % (run_level), HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 28, Color("#aaaacc"))
	for i in choices.size():
		var id: String = choices[i]
		var r := card_rect(i)
		draw_style_box(card_sb, r)
		draw_string(font, r.position + Vector2(30, 80), POWERUP_NAMES[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color("#ffd166"))
		draw_string(font, r.position + Vector2(30, 140), POWERUP_DESC[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)


func _draw_over() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0, 0, 0, 0.45))
	draw_string(font, Vector2(0, 380), over_text, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 48, Color("#ffd166") if over_win else Color("#ff9ecd"))
	draw_string(font, Vector2(0, 470), "Niveles superados: %d" % run_cleared, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 32, Color.WHITE)
	draw_string(font, Vector2(0, 530), "Monedas ganadas: %d" % run_gain, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 32, Color.WHITE)
	draw_string(font, Vector2(0, 590), "Total: %d monedas" % coins, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 28, Color("#aaaacc"))
	draw_button(NEXT_RECT, btn_blue_sb, "Volver al menú", 36, Color.WHITE)
