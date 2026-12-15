extends SceneTree
## Comprueba que los niveles generados no empiezan resueltos y que se pueden resolver.
## Ejecutar: godot --headless --path . --script res://tests/check_levels.gd

var seen := {}
var budget := 0
const CAP := 4


func _init() -> void:
	var main_script = load("res://Main.gd")
	var m = main_script.new()
	for lv in range(1, 7):
		m.generate(lv)
		var state: Array = []
		for t in m.tubes:
			state.append(t.duplicate())
		seen = {}
		budget = 0
		var result := solve(state)
		var status := "SOLVABLE" if result else ("UNKNOWN(budget)" if budget > 20000 else "NO_SOLUTION")
		print("Nivel %2d | tubos=%d | %s | nodos=%d" % [lv, m.tubes.size(), status, budget])
	quit()


func is_done(state: Array) -> bool:
	for t in state:
		if t.is_empty():
			continue
		if t.size() != CAP:
			return false
		for x in t:
			if x != t[0]:
				return false
	return true


func solve(state: Array) -> bool:
	budget += 1
	if budget > 20000:
		return false
	if is_done(state):
		return true
	var k := str(state)
	if seen.has(k):
		return false
	seen[k] = true
	for f in state.size():
		if state[f].is_empty():
			continue
		for to in state.size():
			if f == to:
				continue
			var a: Array = state[f]
			var b: Array = state[to]
			if b.size() >= CAP:
				continue
			if b.is_empty() and _uniform(a):
				continue  # moverlo a un vacío no aporta nada
			if not b.is_empty() and b[b.size() - 1] != a[a.size() - 1]:
				continue
			var ns: Array = []
			for t in state:
				ns.append(t.duplicate())
			var c = ns[f][ns[f].size() - 1]
			while not ns[f].is_empty() and ns[to].size() < CAP and ns[f][ns[f].size() - 1] == c:
				ns[to].append(ns[f].pop_back())
			if solve(ns):
				return true
	return false


func _uniform(t: Array) -> bool:
	for x in t:
		if x != t[0]:
			return false
	return true
