extends Node2D
## Prototipo de puzzle de ordenar tubos con retroalimentación visual, sonora y háptica.
## Patrones aplicados (ver informe): recompensa inmediata en cada acción, celebración al
## completar un tubo, estrellas y racha, progreso persistente y un punto de anuncio
## recompensado que de momento es un placeholder.

const CAP := 4                 # segmentos por tubo
const EXTRA_EMPTY := 2         # tubos vacíos extra
const SEG_H := 68.0
const TUBE_W := 110.0
const TUBE_H := 300.0
const SCREEN := Vector2(720, 1280)
const SAVE_PATH := "user://progress.cfg"
const NEXT_RECT := Rect2(150, 820, 420, 96)
const AD_RECT := Rect2(150, 940, 420, 84)

const COLORS := [
	Color("#ef476f"), Color("#ffd166"), Color("#06d6a0"), Color("#118ab2"),
	Color("#8338ec"), Color("#fb5607"), Color("#3a86ff"), Color("#ff79c6"),
]

var tubes: Array = []
var level := 1
var coins := 0
var streak := 0
var selected := -1
var moves := 0
var won := false
var stars := 0
var base_reward := 0
var ad_used := false
var shake := 0.0
var banner := ""
var banner_t := 0.0
var particles: Array = []
var anim: Dictionary = {}
var font: Font = ThemeDB.fallback_font

var glass_sb: StyleBoxFlat
var seg_sbs: Array = []
var btn_next_sb: StyleBoxFlat
var btn_ad_sb: StyleBoxFlat
var player: AudioStreamPlayer
var sounds: Dictionary = {}


func _ready() -> void:
	load_progress()

	glass_sb = StyleBoxFlat.new()
	glass_sb.bg_color = Color(1, 1, 1, 0.07)
	glass_sb.border_color = Color(1, 1, 1, 0.35)
	glass_sb.set_border_width_all(4)
	glass_sb.set_corner_radius_all(40)
	for c in COLORS:
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(16)
		seg_sbs.append(sb)
	btn_next_sb = StyleBoxFlat.new()
	btn_next_sb.bg_color = Color("#06d6a0")
	btn_next_sb.set_corner_radius_all(30)
	btn_ad_sb = StyleBoxFlat.new()
	btn_ad_sb.bg_color = Color("#8338ec")
	btn_ad_sb.set_corner_radius_all(30)

	player = AudioStreamPlayer.new()
	add_child(player)
	sounds = {
		"pick": make_tone(660.0, 760.0, 0.06),
		"pour": make_tone(420.0, 520.0, 0.12),
		"complete": make_tone(880.0, 1320.0, 0.25),
		"win": make_tone(523.0, 1046.0, 0.6),
	}
	start_level()


# ---------- Progreso ----------

func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		level = cfg.get_value("p", "level", 1)
		coins = cfg.get_value("p", "coins", 0)
		streak = cfg.get_value("p", "streak", 0)


func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("p", "level", level)
	cfg.set_value("p", "coins", coins)
	cfg.set_value("p", "streak", streak)
	cfg.save(SAVE_PATH)


# ---------- Audio y háptica ----------

## Tono sintetizado en código (sin archivos de audio). Decae en el tiempo.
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


func play_sfx(name: String) -> void:
	player.stream = sounds[name]
	player.play()


# ---------- Generación y reglas ----------

func colors_for_level(lv: int) -> int:
	return clampi(2 + (lv - 1) / 2, 2, COLORS.size())


func par_for_level(lv: int) -> int:
	return colors_for_level(lv) * 4


func start_level() -> void:
	selected = -1
	moves = 0
	won = false
	stars = 0
	ad_used = false
	anim = {}
	generate(level)
	queue_redraw()


## Mismo número de nivel = mismo tablero (semilla fija).
func generate(lv: int) -> void:
	var n := colors_for_level(lv)
	var rng := RandomNumberGenerator.new()
	rng.seed = lv * 7919 + 17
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
		for i in EXTRA_EMPTY:
			tubes.append([])
		attempts += 1
		if not is_solved() or attempts > 20:
			break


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


func try_move(from: int, to: int) -> void:
	var color: int = tubes[from][tubes[from].size() - 1]
	var res := pour(from, to)
	var count: int = res[0]
	anim = {"src": top_point(from), "dst": top_point(to), "color": color, "count": count, "t": 0.0}
	play_sfx("pour")
	Input.vibrate_handheld(15)
	burst(top_point(to), COLORS[color], 10)
	if is_tube_done(to):
		play_sfx("complete")
		Input.vibrate_handheld(40)
		burst(top_point(to), COLORS[color], 32)
		shake = 10.0
	if is_solved():
		on_level_won()


func on_level_won() -> void:
	won = true
	var par := par_for_level(level)
	if moves <= par:
		stars = 3
	elif moves <= par * 3 / 2:
		stars = 2
	else:
		stars = 1
	streak = streak + 1 if stars == 3 else 0
	base_reward = 10 + stars * 5 + mini(streak, 5) * 2
	coins += base_reward
	var words := ["", "Bien", "¡Muy bien!", "¡PERFECTO!"]
	banner = words[stars]
	banner_t = 0.0
	shake = 14.0
	play_sfx("win")
	Input.vibrate_handheld(120)
	for i in 3:
		burst(Vector2(randf_range(160.0, 560.0), randf_range(300.0, 600.0)), COLORS[randi() % COLORS.size()], 40)
	save_progress()


func go_next() -> void:
	level += 1
	start_level()
	save_progress()


## PLACEHOLDER de anuncio recompensado. Aquí iría la llamada al SDK de anuncios
## (por ejemplo AdMob). De momento concede la recompensa directamente para probar el flujo.
func show_rewarded_ad(on_reward: Callable) -> void:
	on_reward.call()


func _grant_ad_reward() -> void:
	ad_used = true
	coins += base_reward
	burst(Vector2(SCREEN.x / 2.0, 800.0), Color("#ffd166"), 40)
	save_progress()


func on_ad_pressed() -> void:
	if ad_used:
		return
	show_rewarded_ad(_grant_ad_reward)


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


func _unhandled_input(event: InputEvent) -> void:
	# Con emulate_mouse_from_touch, un toque en el móvil llega como clic de ratón.
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var pos: Vector2 = event.position
	if won:
		if NEXT_RECT.has_point(pos):
			go_next()
		elif AD_RECT.has_point(pos):
			on_ad_pressed()
		return
	var idx := tube_at(pos)
	if idx == -1:
		selected = -1
	elif selected == -1:
		if not tubes[idx].is_empty():
			selected = idx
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
	queue_redraw()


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

func _draw() -> void:
	var off := Vector2.ZERO
	if shake > 0.0:
		off = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
	draw_set_transform(off)

	draw_rect(Rect2(Vector2(-40, -40), SCREEN + Vector2(80, 80)), Color("#1b1b2f"))
	draw_rect(Rect2(0, 0, SCREEN.x, 420), Color(1, 1, 1, 0.03))

	draw_string(font, Vector2(40, 90), "Nivel %d" % level, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color.WHITE)
	draw_string(font, Vector2(40, 140), "Movimientos %d" % moves, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("#aaaacc"))
	draw_string(font, Vector2(400, 90), "Monedas %d" % coins, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color("#ffd166"))
	draw_string(font, Vector2(400, 140), "Racha x%d" % streak, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("#aaaacc"))

	for i in tubes.size():
		var r := tube_base_rect(i)
		if i == selected:
			r.position.y -= 30.0
		draw_style_box(glass_sb, r.grow(8))
		var t: Array = tubes[i]
		for k in t.size():
			var seg_y := r.end.y - 10.0 - (k + 1) * SEG_H + 4.0
			draw_style_box(seg_sbs[t[k]], Rect2(r.position.x + 10.0, seg_y, r.size.x - 20.0, SEG_H - 8.0))

	# Segmentos que se están vertiendo (animación).
	if not anim.is_empty():
		var t: float = anim.t
		var e := t * t * (3.0 - 2.0 * t)
		var p: Vector2 = anim.src.lerp(anim.dst, e)
		p.y -= sin(t * PI) * 140.0
		var h: float = 14.0 * float(anim["count"])
		draw_style_box(seg_sbs[anim.color], Rect2(p.x - 36, p.y - h, 72, h))

	for p in particles:
		draw_circle(p.p, p.r * p.life, p.c)

	if won:
		_draw_win_overlay()

	draw_set_transform(Vector2.ZERO)


func _draw_win_overlay() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0, 0, 0, 0.45))
	var pulse := 1.0 + 0.06 * sin(banner_t * 8.0)
	draw_string(font, Vector2(0, 470), banner, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, int(64 * pulse), Color("#ffd166"))

	for s in 3:
		var c := Color("#ffd166") if s < stars else Color(1, 1, 1, 0.2)
		draw_circle(Vector2(SCREEN.x / 2.0 + (s - 1) * 110.0, 560.0), 36.0, c)

	draw_string(font, Vector2(0, 680), "+%d monedas" % base_reward, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 36, Color.WHITE)

	draw_style_box(btn_next_sb, NEXT_RECT)
	draw_string(font, NEXT_RECT.position + Vector2(0, 60), "Siguiente nivel", HORIZONTAL_ALIGNMENT_CENTER, NEXT_RECT.size.x, 36, Color("#10101e"))

	draw_style_box(btn_ad_sb, AD_RECT)
	var ad_text := "Recompensa cobrada" if ad_used else "Ver anuncio: x2 monedas"
	draw_string(font, AD_RECT.position + Vector2(0, 54), ad_text, HORIZONTAL_ALIGNMENT_CENTER, AD_RECT.size.x, 30, Color.WHITE)
