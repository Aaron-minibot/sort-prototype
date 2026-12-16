extends SceneTree
## Mide generación por nivel y compara un bot aleatorio con un bot que sigue al solver.
func _init() -> void:
	var m = load("res://Main.gd").new()
	root.add_child(m)
	m._ready()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	# 1) Tiempos y presupuestos
	for s in [11, 222]:
		m.run_seed = s
		m.relics = {}
		for lv in range(1, 13):
			m.run_level = lv
			var t0 := Time.get_ticks_msec()
			m.build_level()
			print("seed %d nivel %2d: %dms solver=%d budget=%d tubos=%d %s" % [s, lv, Time.get_ticks_msec() - t0, m.solver_len, m.budget, m.tubes.size(), m.level_tag])
	# 2) Bot aleatorio: ¿cuántos niveles supera con 1 intento?
	var rand_clear := 0
	var rand_tries := 0
	for s in range(5):
		m.run_seed = 500 + s
		for lv in range(1, 13):
			m.run_level = lv
			m.build_level()
			rand_tries += 1
			var guard := 0
			while m.screen == m.SCR_PLAY and guard < 400:
				guard += 1
				var mv: Array = []
				for f in m.tubes.size():
					for t in m.tubes.size():
						if m.legal(f, t):
							mv.append([f, t])
				var x = mv[rng.randi_range(0, mv.size() - 1)]
				m.try_move(x[0], x[1])
			if m.screen == m.SCR_WIN:
				rand_clear += 1
	print("BOT ALEATORIO: %d/%d niveles superados" % [rand_clear, rand_tries])
	# 3) Bot solver: replanifica en cada jugada (ve los ocultos, techo de dificultad)
	var sol_clear := 0
	var sol_tries := 0
	var t1 := Time.get_ticks_msec()
	for s in range(3):
		m.run_seed = 800 + s
		for lv in range(1, 13):
			m.run_level = lv
			m.build_level()
			sol_tries += 1
			var guard := 0
			while m.screen == m.SCR_PLAY and guard < 200:
				guard += 1
				var lk = m.locked_idx if not m.lock_open else -1
				var res: Dictionary = m.solve(m.tubes, lk, 6000, m.ncol)
				if not res["ok"] or res["path"].is_empty():
					break
				m.try_move(res["path"][0][0], res["path"][0][1])
			if m.screen == m.SCR_WIN:
				sol_clear += 1
			else:
				print("  solver falló seed %d nivel %d pantalla %d mov %d" % [m.run_seed, lv, m.screen, m.moves_left])
	print("BOT SOLVER: %d/%d niveles superados (%dms)" % [sol_clear, sol_tries, Time.get_ticks_msec() - t1])
	quit()
