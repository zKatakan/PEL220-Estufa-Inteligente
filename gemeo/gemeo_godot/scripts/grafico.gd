extends Control
## PEL 220 | Gêmeo digital da estufa - UM GRÁFICO (o que eram os painéis do Grafana)
##
## Dois modos:
##   linhas  séries numéricas no tempo (Time series), com faixas e linhas de referência
##   estados uma faixa por série, colorida enquanto ON (State timeline)
## O eixo do tempo mostra a hora do computador e, embaixo, a hora DA ESTUFA no mesmo instante
## (tirada da série do relógio do gateway), porque na simulação as duas andam diferente.

const Catalogo = preload("res://scripts/catalogo.gd")

const COR_TEXTO := Color(0.86, 0.9, 0.95)
const COR_SUAVE := Color(0.55, 0.62, 0.7)
const COR_GRADE := Color(1, 1, 1, 0.07)
const COR_ESTUFA := Color(0.45, 0.85, 0.78)

var titulo := ""
var unidade := ""
var casas := 1
var series: Array = []        ## [{"nome", "cor", "pontos": [[t, v], ...]}]
var faixas: Array = []        ## [{"de", "ate", "cor", "texto"}]
var referencias: Array = []   ## [{"y", "cor", "texto"}]
var relogio_estufa: Array = []  ## pontos [t, hora da estufa]
var t0 := 0.0
var t1 := 1.0
var y_min := NAN              ## fixos quando não são NAN
var y_max := NAN
var modo_estados := false
var eixo_estufa := false       ## o tempo é o minuto da estufa (previsões), não o relógio do computador


func _init() -> void:
	custom_minimum_size = Vector2(0, 150)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var f := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.035))
	draw_string(f, Vector2(10, 17), titulo, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, COR_TEXTO)
	var esquerda := 112.0 if modo_estados else 50.0
	var area := Rect2(esquerda, 26, size.x - esquerda - 10, size.y - 26 - 34)
	if area.size.x < 20 or area.size.y < 10:
		return
	if modo_estados:
		_estados(area, f)
	else:
		_linhas(area, f)
	_eixo_tempo(area, f)


func _x(t: float, area: Rect2) -> float:
	return area.position.x + (t - t0) / maxf(1.0, t1 - t0) * area.size.x


func _linhas(area: Rect2, f: Font) -> void:
	# faixa vertical: automática ou fixa
	var lo := INF
	var hi := -INF
	for s in series:
		for p in s["pontos"]:
			if float(p[0]) >= t0 and (p[1] is float or p[1] is int):
				lo = minf(lo, float(p[1]))
				hi = maxf(hi, float(p[1]))
	if lo == INF:
		draw_string(f, area.position + Vector2(8, area.size.y / 2), "sem dados nesta janela",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COR_SUAVE)
		return
	for r in referencias:
		lo = minf(lo, float(r["y"]))
		hi = maxf(hi, float(r["y"]))
	if not is_nan(y_min):
		lo = y_min
	if not is_nan(y_max):
		hi = y_max
	if hi - lo < 1e-6:
		hi += 0.5
		lo -= 0.5
	if is_nan(y_min) or is_nan(y_max):
		var folga := (hi - lo) * 0.1
		if is_nan(y_min):
			lo -= folga
		if is_nan(y_max):
			hi += folga
	var y := func(v: float) -> float: return area.end.y - (v - lo) / (hi - lo) * area.size.y

	for fx in faixas:
		var y0: float = y.call(clampf(float(fx["ate"]), lo, hi))
		var y1: float = y.call(clampf(float(fx["de"]), lo, hi))
		if y1 > y0:
			draw_rect(Rect2(area.position.x, y0, area.size.x, y1 - y0), fx["cor"])
			draw_string(f, Vector2(area.position.x + 4, y1 - 4), str(fx.get("texto", "")),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COR_SUAVE)
	for i in 3:
		var v := lo + (hi - lo) * i / 2.0
		var yy: float = y.call(v)
		draw_line(Vector2(area.position.x, yy), Vector2(area.end.x, yy), COR_GRADE)
		var rotulo := Catalogo.milhar(v) if absf(v) >= 1000.0 else Catalogo.fmt(v, casas)
		draw_string(f, Vector2(4, yy + 4), rotulo, HORIZONTAL_ALIGNMENT_RIGHT,
			area.position.x - 8, 11, COR_SUAVE)
	for r in referencias:
		var yy: float = y.call(float(r["y"]))
		draw_dashed_line(Vector2(area.position.x, yy), Vector2(area.end.x, yy), r["cor"], 1.0, 6.0)
		draw_string(f, Vector2(area.position.x, yy - 3), str(r.get("texto", "")), HORIZONTAL_ALIGNMENT_RIGHT,
			area.size.x - 4, 11, r["cor"])

	var vao := maxf(20.0, 4.0 * (t1 - t0) / 300.0)   # buraco nos dados maior que isso: a linha quebra
	for s in series:
		var trecho := PackedVector2Array()
		var anterior := -INF
		for p in s["pontos"]:
			var t := float(p[0])
			if t < t0 - vao or not (p[1] is float or p[1] is int):
				continue
			if t - anterior > vao and trecho.size() > 0:
				_tracar(trecho, s["cor"])
				trecho = PackedVector2Array()
			trecho.append(Vector2(clampf(_x(t, area), area.position.x, area.end.x),
				clampf(y.call(float(p[1])), area.position.y, area.end.y)))
			anterior = t
		_tracar(trecho, s["cor"])
	# legenda
	var lx := area.end.x
	for i in range(series.size() - 1, -1, -1):
		var s = series[i]
		var largura := f.get_string_size(str(s["nome"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		lx -= largura + 22
		draw_rect(Rect2(lx, 9, 10, 4), s["cor"])
		draw_string(f, Vector2(lx + 14, 16), str(s["nome"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COR_SUAVE)


func _tracar(trecho: PackedVector2Array, cor: Color) -> void:
	if trecho.size() >= 2:
		draw_polyline(trecho, cor, 2.0, true)
	elif trecho.size() == 1:
		draw_circle(trecho[0], 2.0, cor)


func _estados(area: Rect2, f: Font) -> void:
	if series.is_empty():
		draw_string(f, area.position + Vector2(0, 16), "nenhuma série", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COR_SUAVE)
		return
	var alto := area.size.y / series.size()
	for i in series.size():
		var s = series[i]
		var y0 := area.position.y + i * alto
		var barra := Rect2(area.position.x, y0 + 3, area.size.x, alto - 6)
		draw_rect(barra, Color(1, 1, 1, 0.05))
		draw_string(f, Vector2(6, y0 + alto / 2 + 4), str(s["nome"]), HORIZONTAL_ALIGNMENT_LEFT,
			area.position.x - 10, 12, COR_TEXTO)
		var pontos: Array = s["pontos"]
		for k in pontos.size():
			var ta := float(pontos[k][0])
			var tb := float(pontos[k + 1][0]) if k + 1 < pontos.size() else minf(t1, ta + 30.0)
			if tb < t0 or not Catalogo.ligado(pontos[k][1]):
				continue
			var xa := clampf(_x(ta, area), area.position.x, area.end.x)
			var xb := clampf(_x(tb, area), area.position.x, area.end.x)
			if xb > xa:
				draw_rect(Rect2(xa, barra.position.y, maxf(1.5, xb - xa), barra.size.y), s["cor"])


func _eixo_tempo(area: Rect2, f: Font) -> void:
	var janela := t1 - t0
	if eixo_estufa:
		var p := 15.0 if janela <= 90.0 else (30.0 if janela <= 180.0 else 60.0)
		var m := ceilf(t0 / p) * p
		while m <= t1:
			var px := _x(m, area)
			draw_line(Vector2(px, area.position.y), Vector2(px, area.end.y), COR_GRADE)
			draw_string(f, Vector2(px - 30, area.end.y + 14), Catalogo.hora_texto(m / 60.0), HORIZONTAL_ALIGNMENT_CENTER,
				60, 11, COR_ESTUFA)
			m += p
		draw_string(f, Vector2(4, area.end.y + 14), "estufa", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COR_ESTUFA)
		return
	var passo := 300.0
	for candidato in [60.0, 120.0, 300.0, 600.0, 900.0, 1800.0, 3600.0, 7200.0, 10800.0]:
		passo = candidato
		if janela / candidato <= 6.0:
			break
	var t := ceilf(t0 / passo) * passo
	while t <= t1:
		var x := _x(t, area)
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), COR_GRADE)
		draw_string(f, Vector2(x - 30, area.end.y + 14), Catalogo.hora_local(t), HORIZONTAL_ALIGNMENT_CENTER,
			60, 11, COR_SUAVE)
		var he := _hora_estufa(t)
		if he >= 0.0:
			draw_string(f, Vector2(x - 30, area.end.y + 27), Catalogo.hora_texto(he), HORIZONTAL_ALIGNMENT_CENTER,
				60, 11, COR_ESTUFA)
		t += passo
	if not relogio_estufa.is_empty():
		draw_string(f, Vector2(4, area.end.y + 27), "estufa", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COR_ESTUFA)


## Hora da estufa no instante t, pelo ponto do relógio mais próximo (até 60 s de distância)
func _hora_estufa(t: float) -> float:
	var melhor := -1.0
	var dist := 60.0
	for p in relogio_estufa:
		var d := absf(float(p[0]) - t)
		if d < dist and (p[1] is float or p[1] is int):
			dist = d
			melhor = float(p[1])
	return melhor
