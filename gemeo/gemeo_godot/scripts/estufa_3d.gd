extends Node3D
## PEL 220 | Gêmeo digital da estufa - A ESTUFA EM 3D
##
## Construída por código (5 m x 4 m, três canteiros ao longo do comprimento) e redesenhada a
## cada leitura do Orion. Tudo o que muda na cena vem da PLATAFORMA, não do simulador:
##   cor do solo e das plantas   umidade do solo medida (e o estresse que o gêmeo calcula)
##   sol e céu                   relógio do gateway e radiação da estação externa
##   ventilador, tela, gotejo    o "state" que cada atuador relatou
##   rótulos                     a última medida; laranja quando o dado está parado
## Um ventilador com defeito na estufa simulada continua girando aqui: o gêmeo é tão bom
## quanto o que os sensores contam a ele.

const Catalogo = preload("res://scripts/catalogo.gd")

const L := 5.0          # comprimento (x)
const W := 4.0          # largura (z)
const H := 2.2          # pé-direito
const CUME := 3.0       # altura do cume
const Z_CANTEIROS := [-1.3, 0.0, 1.3]
const COR_SOLO_SECO := Color("#d7b98e")
const COR_SOLO_UMIDO := Color("#4e342e")
const COR_FOLHA := Color("#43a047")
const COR_FOLHA_SECA := Color("#b8a04a")
const COR_MURCHA := Color("#8d6e63")

var _mat_solo: Array = []
var _mat_folha: Array = []
var _plantas: Array = []        # por canteiro: nós das plantas
var _frutos: Array = []
var _rotor: Node3D
var _vel_rotor := 0.0
var _tela_pivo: Node3D
var _tela_atual := 0.04
var _tela_alvo := 0.04
var _gotas: Array = []
var _mat_gotejo: Array = []
var _mat_luz_valvula: Array = []
var _copos: Node3D
var _rotulos := {}              # id -> Label3D
var _nomes_rotulo := {}
var _sol: DirectionalLight3D
var _ambiente: Environment
var _ceu: ProceduralSkyMaterial
var _mat_ar: StandardMaterial3D
var _destaque := ""


func _ready() -> void:
	_montar_ambiente()
	_montar_terreno()
	_montar_estrutura()
	_montar_canteiros()
	_montar_ventilador()
	_montar_tela()
	_montar_sensores()
	_montar_ar()


# ---------------------------------------------------------------------------
# Peças
# ---------------------------------------------------------------------------
func _material(cor: Color, rugosidade := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.roughness = rugosidade
	m.metallic = metal
	return m


func _caixa(tam: Vector3, pos: Vector3, mat: Material, pai: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = tam
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	(pai if pai != null else self).add_child(mi)
	return mi


func _cilindro(raio: float, altura: float, pos: Vector3, mat: Material, pai: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = raio
	c.bottom_radius = raio
	c.height = altura
	c.radial_segments = 16
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	(pai if pai != null else self).add_child(mi)
	return mi


func _esfera(raio: float, altura: float, pos: Vector3, mat: Material, pai: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = raio
	s.height = altura
	s.radial_segments = 12
	s.rings = 6
	mi.mesh = s
	mi.material_override = mat
	mi.position = pos
	pai.add_child(mi)
	return mi


## Área clicável: um corpo estático com a entidade do Orion como metadado
func _clicavel(id: String, tam: Vector3, pos: Vector3) -> void:
	var corpo := StaticBody3D.new()
	corpo.position = pos
	corpo.set_meta("entidade", id)
	var forma := CollisionShape3D.new()
	var caixa := BoxShape3D.new()
	caixa.size = tam
	forma.shape = caixa
	corpo.add_child(forma)
	add_child(corpo)


func _rotulo(id: String, nome: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.position = pos
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true              # mesmo tamanho na tela, perto ou longe
	l.pixel_size = 0.0005
	l.font_size = 28
	l.outline_size = 9
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.render_priority = 10             # por cima dos materiais transparentes (vidro, tela)
	l.outline_render_priority = 9
	l.text = nome
	add_child(l)
	_rotulos[id] = l
	_nomes_rotulo[id] = nome
	_clicavel(id, Vector3(0.7, 0.25, 0.7), pos)


# ---------------------------------------------------------------------------
# Montagem
# ---------------------------------------------------------------------------
func _montar_ambiente() -> void:
	_ceu = ProceduralSkyMaterial.new()
	var ceu := Sky.new()
	ceu.sky_material = _ceu
	_ambiente = Environment.new()
	_ambiente.background_mode = Environment.BG_SKY
	_ambiente.sky = ceu
	_ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_ambiente.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = _ambiente
	add_child(we)
	_sol = DirectionalLight3D.new()
	_sol.shadow_enabled = true
	_sol.directional_shadow_max_distance = 40.0
	add_child(_sol)
	_atualizar_ceu(10.0, 600.0)


func _montar_terreno() -> void:
	var chao := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(80, 80)
	chao.mesh = plano
	chao.material_override = _material(Color(0.2, 0.32, 0.16))
	add_child(chao)
	_caixa(Vector3(L, 0.02, W), Vector3(0, 0.01, 0), _material(Color(0.55, 0.55, 0.52)))


func _montar_estrutura() -> void:
	var metal := _material(Color(0.85, 0.88, 0.9), 0.4, 0.6)
	var vidro := StandardMaterial3D.new()
	vidro.albedo_color = Color(0.75, 0.9, 1.0, 0.13)
	vidro.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vidro.roughness = 0.25
	vidro.metallic_specular = 0.15     # pouco reflexo: o que está dentro aparece
	vidro.cull_mode = BaseMaterial3D.CULL_DISABLED
	var inclinacao := atan((CUME - H) / (W / 2.0))
	var caibro := sqrt(pow(W / 2.0, 2) + pow(CUME - H, 2))
	# pilares, vigas e caibros
	for x in [-2.5, -1.25, 0.0, 1.25, 2.5]:
		for s in [-1.0, 1.0]:
			_caixa(Vector3(0.06, H, 0.06), Vector3(x, H / 2.0, s * W / 2.0), metal)
			var c := _caixa(Vector3(0.05, 0.05, caibro), Vector3(x, (H + CUME) / 2.0, s * W / 4.0), metal)
			c.rotation.x = s * inclinacao
	for s in [-1.0, 1.0]:
		_caixa(Vector3(L, 0.06, 0.06), Vector3(0, H, s * W / 2.0), metal)
		_caixa(Vector3(0.06, 0.06, W), Vector3(s * L / 2.0, H, 0), metal)
	_caixa(Vector3(L, 0.07, 0.07), Vector3(0, CUME, 0), metal)
	# vidro: paredes, oitões e telhado
	for s in [-1.0, 1.0]:
		_caixa(Vector3(L, H, 0.02), Vector3(0, H / 2.0, s * W / 2.0), vidro)
		_caixa(Vector3(0.02, H, W), Vector3(s * L / 2.0, H / 2.0, 0), vidro)
		var oitao := MeshInstance3D.new()
		var prisma := PrismMesh.new()
		prisma.size = Vector3(W, CUME - H, 0.02)
		oitao.mesh = prisma
		oitao.material_override = vidro
		oitao.position = Vector3(s * L / 2.0, H + (CUME - H) / 2.0, 0)
		oitao.rotation.y = PI / 2.0
		add_child(oitao)
		var telhado := _caixa(Vector3(L, 0.02, caibro), Vector3(0, (H + CUME) / 2.0, s * W / 4.0), vidro)
		telhado.rotation.x = s * inclinacao


func _montar_canteiros() -> void:
	var madeira := _material(Color("#6d4c41"))
	var cano := _material(Color("#78909c"), 0.5, 0.3)
	var vermelho := _material(Color("#e53935"), 0.5)
	var caule := _material(Color("#5d7b3a"))
	# tubulação principal na cabeceira (x = -2.3)
	var principal := _cilindro(0.03, W - 0.6, Vector3(-2.3, 0.5, 0), cano)
	principal.rotation.x = PI / 2.0
	for i in 3:
		var z: float = Z_CANTEIROS[i]
		_caixa(Vector3(4.2, 0.35, 0.9), Vector3(0, 0.175, z), madeira)
		var ms := _material(COR_SOLO_SECO, 1.0)
		_mat_solo.append(ms)
		_caixa(Vector3(4.1, 0.02, 0.8), Vector3(0, 0.355, z), ms)
		var mf := _material(COR_FOLHA, 0.8)
		_mat_folha.append(mf)
		var lista := []
		var frutos := []
		for k in 7:
			for lado in [-0.2, 0.2]:
				var planta := Node3D.new()
				planta.position = Vector3(-1.8 + 0.6 * k + (0.15 if lado > 0 else 0.0), 0.36, z + lado)
				add_child(planta)
				lista.append(planta)
				match i:
					0:   # alface: roseta
						_esfera(0.13, 0.12, Vector3(0, 0.06, 0), mf, planta)
						_esfera(0.09, 0.14, Vector3(0.05, 0.1, 0.03), mf, planta)
						_esfera(0.08, 0.12, Vector3(-0.05, 0.1, -0.03), mf, planta)
					1:   # tomate: haste, folhas e frutos
						_cilindro(0.012, 0.75, Vector3(0, 0.375, 0), caule, planta)
						for n in 4:
							_esfera(0.09, 0.08, Vector3(0.06 * (1 if n % 2 == 0 else -1), 0.2 + 0.15 * n, 0.02), mf, planta)
						frutos.append(_esfera(0.035, 0.07, Vector3(0.05, 0.25, 0.07), vermelho, planta))
						frutos.append(_esfera(0.03, 0.06, Vector3(-0.05, 0.45, -0.05), vermelho, planta))
					_:   # manjericão: moita
						for n in 4:
							_esfera(0.07, 0.1, Vector3(0.05 * cos(n * 1.6), 0.07 + 0.05 * (n % 2), 0.05 * sin(n * 1.6)), mf, planta)
						_esfera(0.06, 0.1, Vector3(0, 0.17, 0), mf, planta)
		_plantas.append(lista)
		_frutos.append(frutos)
		# gotejador ao longo do canteiro, válvula na cabeceira
		var mg := _material(Color("#90a4ae"), 0.5)
		_mat_gotejo.append(mg)
		var linha := _cilindro(0.012, 4.0, Vector3(0, 0.39, z), mg)
		linha.rotation.z = PI / 2.0
		_caixa(Vector3(0.14, 0.14, 0.14), Vector3(-2.3, 0.5, z), _material(Color("#b0bec5"), 0.4, 0.4))
		var ml := _material(Color("#cfd8dc"))
		_mat_luz_valvula.append(ml)
		_esfera(0.04, 0.08, Vector3(-2.3, 0.6, z), ml, self)
		var gotas := CPUParticles3D.new()
		gotas.position = Vector3(0, 0.45, z)
		gotas.amount = 90
		gotas.lifetime = 0.35
		gotas.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		gotas.emission_box_extents = Vector3(1.95, 0.01, 0.05)
		gotas.direction = Vector3(0, -1, 0)
		gotas.spread = 8.0
		gotas.initial_velocity_min = 0.1
		gotas.initial_velocity_max = 0.3
		gotas.gravity = Vector3(0, -2.5, 0)
		var gota := SphereMesh.new()
		gota.radius = 0.012
		gota.height = 0.03
		var agua := StandardMaterial3D.new()
		agua.albedo_color = Color("#4dabf7")
		agua.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gota.material = agua
		gotas.mesh = gota
		gotas.emitting = false
		add_child(gotas)
		_gotas.append(gotas)
		_rotulo(Catalogo.VALVULAS[i], "Válvula " + Catalogo.CANTEIROS[i]["nome"], Vector3(-2.3, 0.85, z))
		_clicavel(Catalogo.VALVULAS[i], Vector3(0.3, 0.3, 0.3), Vector3(-2.3, 0.5, z))
		# sonda de umidade do solo
		_cilindro(0.012, 0.22, Vector3(1.95, 0.42, z + 0.3), _material(Color("#37474f")))
		_caixa(Vector3(0.06, 0.04, 0.04), Vector3(1.95, 0.55, z + 0.3), _material(Color("#26a69a")))
		_rotulo(Catalogo.SOLOS[i], "Solo " + Catalogo.CANTEIROS[i]["nome"], Vector3(1.95, 0.95, z + 0.3))
		_clicavel(Catalogo.SOLOS[i], Vector3(4.2, 0.4, 0.9), Vector3(0, 0.2, z))


func _montar_ventilador() -> void:
	var carcaca := _cilindro(0.38, 0.14, Vector3(2.44, 1.45, 0), _material(Color("#eceff1"), 0.5, 0.2))
	carcaca.rotation.z = PI / 2.0
	_rotor = Node3D.new()
	_rotor.position = Vector3(2.35, 1.45, 0)
	add_child(_rotor)
	var pa := _material(Color("#78909c"), 0.4, 0.5)
	for k in 4:
		var braco := Node3D.new()
		braco.rotation.x = k * PI / 2.0
		_rotor.add_child(braco)
		var p := _caixa(Vector3(0.02, 0.3, 0.1), Vector3(0, 0.17, 0), pa, braco)
		p.rotation.y = 0.35
	var cubo := _cilindro(0.06, 0.06, Vector3(2.33, 1.45, 0), _material(Color("#455a64")))
	cubo.rotation.z = PI / 2.0
	_rotulo(Catalogo.VENTILADOR, "Ventilador", Vector3(2.3, 2.05, 0))
	_clicavel(Catalogo.VENTILADOR, Vector3(0.3, 0.8, 0.8), Vector3(2.4, 1.45, 0))


func _montar_tela() -> void:
	_tela_pivo = Node3D.new()
	_tela_pivo.position = Vector3(0, H - 0.1, -W / 2.0 + 0.05)
	add_child(_tela_pivo)
	var pano := StandardMaterial3D.new()
	pano.albedo_color = Color(0.1, 0.17, 0.09, 0.82)
	pano.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pano.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pano.cull_mode = BaseMaterial3D.CULL_DISABLED
	_caixa(Vector3(L - 0.1, 0.01, W - 0.1), Vector3(0, 0, (W - 0.1) / 2.0), pano, _tela_pivo)
	# cópia que só aparece no mapa de sombras: a tela faz sombra de verdade sobre os canteiros
	var sombra := _caixa(Vector3(L - 0.1, 0.01, W - 0.1), Vector3(0, 0, (W - 0.1) / 2.0),
		_material(Color.BLACK), _tela_pivo)
	sombra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var rolo := _cilindro(0.05, L - 0.1, Vector3(0, H - 0.1, -W / 2.0 + 0.05), _material(Color("#4e5744")))
	rolo.rotation.z = PI / 2.0
	_rotulo(Catalogo.TELA, "Tela de sombra", Vector3(-1.6, H - 0.05, -W / 2.0 + 0.25))
	_clicavel(Catalogo.TELA, Vector3(L, 0.2, 0.3), Vector3(0, H - 0.1, -W / 2.0 + 0.1))


func _montar_sensores() -> void:
	var fio := _material(Color("#455a64"))
	# DHT22 pendurado no cume
	_cilindro(0.005, CUME - 1.6, Vector3(-0.3, (CUME + 1.6) / 2.0, 0), fio)
	_caixa(Vector3(0.08, 0.12, 0.05), Vector3(-0.3, 1.55, 0), _material(Color("#f5f5f5")))
	_rotulo(Catalogo.AR, "Ar", Vector3(-0.3, 1.33, 0))
	# LDR
	_cilindro(0.005, CUME - 2.05, Vector3(1.3, (CUME + 2.05) / 2.0, 0), fio)
	_esfera(0.05, 0.05, Vector3(1.3, 2.02, 0), _material(Color("#ffca28")), self)
	_rotulo(Catalogo.LUZ, "Luz", Vector3(1.3, 1.8, 0))
	# gateway na parede oeste
	_caixa(Vector3(0.05, 0.22, 0.3), Vector3(-2.45, 1.35, 0.65), _material(Color("#263238")))
	var tela := StandardMaterial3D.new()
	tela.albedo_color = Color("#80cbc4")
	tela.emission_enabled = true
	tela.emission = Color("#80cbc4")
	_caixa(Vector3(0.01, 0.1, 0.18), Vector3(-2.42, 1.38, 0.65), tela)
	_rotulo(Catalogo.RELOGIO, "Gateway", Vector3(-2.35, 1.7, 0.65))
	# estação meteorológica do lado de fora
	var base := Vector3(-4.3, 0, -3.3)
	_cilindro(0.04, 2.6, base + Vector3(0, 1.3, 0), _material(Color("#546e7a"), 0.5, 0.4))
	_caixa(Vector3(0.26, 0.3, 0.26), base + Vector3(0, 1.6, 0.16), _material(Color("#f5f5f5")))
	_copos = Node3D.new()
	_copos.position = base + Vector3(0, 2.65, 0)
	add_child(_copos)
	for k in 3:
		var braco := Node3D.new()
		braco.rotation.y = k * TAU / 3.0
		_copos.add_child(braco)
		_caixa(Vector3(0.22, 0.015, 0.015), Vector3(0.11, 0, 0), _material(Color("#90a4ae")), braco)
		_esfera(0.04, 0.06, Vector3(0.22, 0, 0), _material(Color("#eceff1")), braco)
	_rotulo(Catalogo.EXTERNO, "Estação externa", base + Vector3(0, 3.05, 0))
	_clicavel(Catalogo.EXTERNO, Vector3(0.5, 2.8, 0.5), base + Vector3(0, 1.4, 0))


func _montar_ar() -> void:
	_mat_ar = StandardMaterial3D.new()
	_mat_ar.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_ar.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_ar.albedo_color = Color(1, 1, 1, 0.0)
	_mat_ar.cull_mode = BaseMaterial3D.CULL_BACK
	_caixa(Vector3(L - 0.05, H - 0.04, W - 0.05), Vector3(0, H / 2.0, 0), _mat_ar)


# ---------------------------------------------------------------------------
# Atualização (a cada leitura do Orion)
# ---------------------------------------------------------------------------
func atualizar() -> void:
	var r := Gemeo.relogio()
	var rs = Gemeo.valor_fresco(Catalogo.EXTERNO, "solarRadiation")
	_atualizar_ceu(r["hora"], -1.0 if rs == null else float(rs))
	var t = Gemeo.valor(Catalogo.AR, "temperature")
	if Catalogo.numero(t):
		var frio := Color(0.3, 0.55, 1.0)
		var quente := Color(1.0, 0.35, 0.2)
		var c := frio.lerp(quente, clampf((float(t) - 15.0) / 20.0, 0.0, 1.0))
		c.a = 0.05
		_mat_ar.albedo_color = c
	for i in 3:
		var th = Gemeo.valor(Catalogo.SOLOS[i], "soilMoisture")
		if not Catalogo.numero(th):
			continue
		var theta := float(th)
		_mat_solo[i].albedo_color = COR_SOLO_SECO.lerp(COR_SOLO_UMIDO, clampf((theta - 0.15) / 0.25, 0.0, 1.0))
		var ks := Catalogo.estresse(theta)
		var cor := COR_FOLHA_SECA.lerp(COR_FOLHA, (ks - 0.5) / 0.5) if ks >= 0.5 else COR_MURCHA.lerp(COR_FOLHA_SECA, ks / 0.5)
		_mat_folha[i].albedo_color = cor
		for p in _plantas[i]:
			p.scale = Vector3(1.0, 0.65 + 0.35 * ks, 1.0)
		for f in _frutos[i]:
			f.visible = ks > 0.3
	for i in 3:
		var aberta := Gemeo.estado_conhecido(Catalogo.VALVULAS[i]) == "ON"
		_gotas[i].emitting = aberta
		_mat_gotejo[i].albedo_color = Color("#4dabf7") if aberta else Color("#90a4ae")
		_mat_luz_valvula[i].albedo_color = Color("#29b6f6") if aberta else Color("#cfd8dc")
	_tela_alvo = 1.0 if Gemeo.estado_atuador(Catalogo.TELA) == "ON" else 0.04
	_atualizar_rotulos()


func _process(delta: float) -> void:
	var alvo := 18.0 if Gemeo.estado_conhecido(Catalogo.VENTILADOR) == "ON" else 0.0
	_vel_rotor = lerpf(_vel_rotor, alvo, clampf(delta * 1.5, 0.0, 1.0))
	if _rotor:
		_rotor.rotate_x(_vel_rotor * delta)
	_tela_atual = lerpf(_tela_atual, _tela_alvo, clampf(delta * 1.2, 0.0, 1.0))
	if _tela_pivo:
		_tela_pivo.scale = Vector3(1, 1, _tela_atual)
	if _copos:
		_copos.rotate_y(delta * 2.5)


func _atualizar_ceu(hora: float, rs: float) -> void:
	var altura := sin(PI * (hora - 6.0) / 12.0)        # 0 no nascer e no pôr do sol, 1 ao meio-dia
	var dia := altura > 0.0
	var claro := clampf(altura * 3.0, 0.0, 1.0)
	var nuvens := 0.0
	if dia and rs >= 0.0:
		nuvens = clampf(1.0 - rs / maxf(1.0, 850.0 * altura), 0.0, 0.75)
	var topo_dia := Color(0.22, 0.47, 0.85).lerp(Color(0.55, 0.6, 0.66), nuvens)
	var horiz_dia := Color(0.72, 0.84, 0.95).lerp(Color(0.75, 0.77, 0.8), nuvens)
	var noite := Color(0.02, 0.03, 0.08)
	_ceu.sky_top_color = noite.lerp(topo_dia, claro)
	_ceu.sky_horizon_color = Color(0.06, 0.07, 0.12).lerp(horiz_dia, claro)
	if dia and altura < 0.3:
		_ceu.sky_horizon_color = _ceu.sky_horizon_color.lerp(Color(1.0, 0.62, 0.35), (1.0 - altura / 0.3) * 0.5)
	_ceu.ground_horizon_color = _ceu.sky_horizon_color.darkened(0.3)
	_ceu.ground_bottom_color = Color(0.1, 0.12, 0.1).lerp(Color(0.3, 0.35, 0.28), claro)
	_ambiente.ambient_light_energy = lerpf(0.5, 1.0, claro)
	if dia:
		var elev := rad_to_deg(asin(clampf(altura, 0.0, 1.0))) * 0.85 + 4.0
		_sol.rotation_degrees = Vector3(-elev, lerpf(80.0, -80.0, (hora - 6.0) / 12.0), 0)
		_sol.light_color = Color(1.0, 0.95, 0.88).lerp(Color(1.0, 0.7, 0.45), clampf(1.0 - altura / 0.25, 0.0, 1.0))
		_sol.light_energy = lerpf(0.25, 1.25, claro) * (1.0 - 0.6 * nuvens)
	else:
		_sol.rotation_degrees = Vector3(-45, 30, 0)
		_sol.light_color = Color(0.6, 0.7, 1.0)
		_sol.light_energy = 0.25


func _atualizar_rotulos() -> void:
	for id in _rotulos:
		var l: Label3D = _rotulos[id]
		var nome: String = _nomes_rotulo[id]
		var texto := nome
		var e = Gemeo.entidades.get(id)
		if e == null:
			l.text = nome + "\n(sem entidade)"
			l.modulate = Color(0.65, 0.65, 0.65)
			continue
		match Catalogo.tipo_de(id):
			"AirSensor":
				texto += "\n%s °C · %s %%" % [Catalogo.fmt_ou(e.get("temperature"), 1),
					Catalogo.fmt_ou(e.get("humidity"), 0)]
			"LightSensor":
				texto += "\n%s lx" % Catalogo.milhar_ou(e.get("illuminance"))
			"SoilSensor":
				texto += "\n%s m³/m³" % Catalogo.fmt_ou(e.get("soilMoisture"), 3)
			"WeatherStation":
				texto += "\n%s °C · %s W/m²" % [Catalogo.fmt_ou(e.get("temperature"), 1),
					Catalogo.milhar_ou(e.get("solarRadiation"))]
			"Gateway":
				texto += "\n%s" % str(e.get("localTime", "—"))
			_:
				var a := Catalogo.atuador(id)
				var est := Gemeo.estado_atuador(id)
				texto += "\n" + ("—" if est == "" else (str(a.get("on", "ON")) if est == "ON" else str(a.get("off", "OFF"))).to_upper())
				if est != "" and not Gemeo.fresco(id):
					texto += "?"
				if Modelo.alertas.has(id):
					texto += "\nnão parece agir"
				if Gemeo.pendente(id) != "":
					texto += " · aguardando"
		l.text = texto
		var parado := not Gemeo.fresco(id)
		if id == _destaque:
			l.modulate = Color("#ffd43b")
		elif Modelo.alertas.has(id) or Modelo.alertas.has("travado:" + id):
			l.modulate = Color("#ff8787")
		elif parado:
			l.modulate = Color("#ffa94d")
		elif Catalogo.atuador(id).size() > 0 and Gemeo.estado_atuador(id) == "ON":
			l.modulate = Color("#74c0fc")
		else:
			l.modulate = Color(1, 1, 1)
		if parado:
			l.text += "\nparado há %d s" % int(minf(Gemeo.idade(id), 99999.0))


func destacar(id: String) -> void:
	_destaque = id
	_atualizar_rotulos()


## Onde fica o rótulo de uma entidade (testes de clique)
func posicao_de(id: String) -> Vector3:
	return _rotulos[id].global_position if _rotulos.has(id) else Vector3.ZERO
