extends SceneTree
func _init() -> void:
	var main_script = load("res://Main.gd")
	var m = main_script.new()
	for lv in range(1, 4):
		m.generate(lv)
		print("nivel ", lv, " tubos=", m.tubes.size(), " solved=", m.is_solved())
	quit()
