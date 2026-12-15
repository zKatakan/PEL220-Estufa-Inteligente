extends Camera3D
## PEL 220 | Gêmeo digital da estufa - CÂMERA EM ÓRBITA
##   arrastar (botão esquerdo ou direito): girar · Shift + arrastar ou botão do meio: deslocar
##   roda: aproximar · clique sem arrastar: escolher um dispositivo (sinal "clique")
##   teclas 1, 2, 3: vistas prontas (geral, de cima, canteiros)

signal clique(posicao: Vector2)

var alvo := Vector3(0, 0.9, 0)
var distancia := 10.5
var azimute := deg_to_rad(38.0)
var elevacao := deg_to_rad(30.0)
var _arrastando := false
var _botao := 0
var _moveu := 0.0


func _ready() -> void:
	fov = 50.0
	_posicionar()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var b := ev as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP and b.pressed:
			distancia = maxf(3.0, distancia * 0.9)
			_posicionar()
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN and b.pressed:
			distancia = minf(30.0, distancia * 1.1)
			_posicionar()
		elif b.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if b.pressed:
				_arrastando = true
				_botao = b.button_index
				_moveu = 0.0
			else:
				if _arrastando and b.button_index == MOUSE_BUTTON_LEFT and _moveu < 5.0:
					clique.emit(b.position)
				_arrastando = false
	elif ev is InputEventMouseMotion and _arrastando:
		var m := ev as InputEventMouseMotion
		if m.button_mask == 0:
			_arrastando = false             # o botão foi solto em cima de um painel
			return
		_moveu += m.relative.length()
		if _botao == MOUSE_BUTTON_MIDDLE or m.shift_pressed:
			var direita := global_transform.basis.x
			var frente := Vector3(-sin(azimute), 0, -cos(azimute))
			alvo += (-direita * m.relative.x + frente * m.relative.y) * distancia * 0.0015
			alvo.x = clampf(alvo.x, -8, 8)
			alvo.z = clampf(alvo.z, -8, 8)
		else:
			azimute -= m.relative.x * 0.008
			elevacao = clampf(elevacao + m.relative.y * 0.006, deg_to_rad(4), deg_to_rad(85))
		_posicionar()
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		match (ev as InputEventKey).keycode:
			KEY_1:
				vista(Vector3(0, 0.9, 0), 10.5, 38.0, 30.0)
			KEY_2:
				vista(Vector3(0, 0.5, 0), 9.0, 0.0, 80.0)
			KEY_3:
				vista(Vector3(0, 0.5, 0), 5.0, 70.0, 22.0)


func vista(novo_alvo: Vector3, nova_distancia: float, azimute_graus: float, elevacao_graus: float) -> void:
	alvo = novo_alvo
	distancia = nova_distancia
	azimute = deg_to_rad(azimute_graus)
	elevacao = deg_to_rad(elevacao_graus)
	_posicionar()


func _posicionar() -> void:
	var d := Vector3(cos(elevacao) * sin(azimute), sin(elevacao), cos(elevacao) * cos(azimute))
	position = alvo + d * distancia
	h_offset = distancia * 0.1           # a estufa aparece no meio do espaço entre os painéis
	if is_inside_tree():
		look_at(alvo, Vector3.UP)
