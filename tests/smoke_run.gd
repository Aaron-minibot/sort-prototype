extends SceneTree
## Juega runs con jugadas legales aleatorias para detectar errores de ejecución.
func _init() -> void:
	var main_script = load("res://Main.gd")
	var m = main_script.new()
	root.add_child(m)
	m._ready()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var runs_done := 0
	var steps := 0
	var log_lines: Array = []
	for run in 3:
		m.start_run(run == 2)
		var guard := 0
		while guard < 3000:
			guard += 1
			steps += 1
			if m.screen == m.SCR_PLAY:
				if guard % 37 == 0:
					m.hint()
				if guard % 53 == 0:
					m.undo()
				var moves_list: Array = []
				for f in m.tubes.size():
					for t in m.tubes.size():
						if m.can_pour(f, t):
							moves_list.append([f, t])
				if moves_list.is_empty():
					log_lines.append("sin movimientos en nivel %d" % m.run_level)
					m.abandon_run()
				else:
					var mv = moves_list[rng.randi_range(0, moves_list.size() - 1)]
					m.try_move(mv[0], mv[1])
			elif m.screen == m.SCR_WIN:
				m.go_choose()
			elif m.screen == m.SCR_CHOOSE:
				m.choose_powerup(rng.randi_range(0, 2))
			elif m.screen == m.SCR_OVER:
				log_lines.append("run %d terminó: %s nivel=%d cleared=%d gain=%d" % [run, m.over_text, m.run_level, m.run_cleared, m.run_gain])
				m.screen = m.SCR_MENU
				break
		runs_done += 1
	m.buy_upgrade("undo")
	m.buy_upgrade("coins")
	print("RUNS=%d STEPS=%d" % [runs_done, steps])
	for l in log_lines:
		print(l)
	quit()
