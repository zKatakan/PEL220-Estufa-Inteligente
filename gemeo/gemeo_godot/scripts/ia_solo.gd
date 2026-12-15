extends Node
const Catalogo = preload("res://scripts/catalogo.gd")
# Isolation Forest treinado offline; modo observação, sem interferir no MPC.
var floresta: Dictionary = {}
var historicos: Dictionary = {}
var suspeitas: Dictionary = {}
var normais: Dictionary = {}
var ativos: Dictionary = {}
func _ready() -> void:
	var arq := FileAccess.open("res://ia_floresta.json", FileAccess.READ)
	if arq == null:
		push_warning("IA: modelo indisponível")
		return
	var obj = JSON.parse_string(arq.get_as_text())
	if obj is Dictionary:
		floresta = obj

func _c(n: int) -> float:
	if n <= 1:
		return 0.0
	if n == 2:
		return 1.0
	return 2.0 * (log(float(n - 1)) + 0.5772156649) - 2.0 * float(n - 1) / float(n)

func observar(id: String, residuo: float) -> void:
	if floresta.is_empty():
		return
	var h: Array = historicos.get(id, [])
	h.append(residuo)
	if h.size() > 6:
		h.pop_front()
	historicos[id] = h
	if h.size() < 6:
		return
	var media: float = 0.0
	for v in h:
		media += float(v) / 6.0
	var f: Array = [residuo, media, residuo - float(h[4])]
	var soma: float = 0.0
	var trees: Array = floresta["trees"]
	for tree in trees:
		var node: int = 0
		var depth: int = 0
		while int(tree["left"][node]) != -1:
			var j: int = int(tree["feature"][node])
			if float(f[j]) <= float(tree["threshold"][node]):
				node = int(tree["left"][node])
			else:
				node = int(tree["right"][node])
			depth += 1
		soma += float(depth) + _c(int(tree["n"][node]))
	var score: float = pow(2.0, -soma / float(trees.size()) / _c(int(floresta["max_samples"])))
	var anomalia: bool = score > float(floresta["threshold"]) and (absf(residuo) >= 0.020 or absf(media) >= 0.015 or absf(float(f[2])) >= 0.025)
	suspeitas[id] = int(suspeitas.get(id, 0)) + 1 if anomalia else 0
	normais[id] = int(normais.get(id, 0)) + 1 if not anomalia else 0
	if anomalia and (int(suspeitas[id]) >= 2 or absf(residuo) >= 0.07) and not ativos.get(id, false):
		ativos[id] = true
		Gemeo.registrar("IA Isolation Forest: %s · anomalia · score %.3f" % [Catalogo.nome(id), score], "modelo")
	elif int(normais[id]) >= 3 and ativos.get(id, false):
		ativos[id] = false
		Gemeo.registrar("IA Isolation Forest: %s · normalizado · score %.3f" % [Catalogo.nome(id), score], "modelo")
