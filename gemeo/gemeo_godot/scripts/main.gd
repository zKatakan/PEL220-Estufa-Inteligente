extends Node3D
## PEL 220 | Gêmeo digital da estufa - A CENA PRINCIPAL
##
## Junta as peças: a estufa em 3D, a câmera, a interface por cima e o clique nos dispositivos.
## O estado vem dos autoloads Config, Orion (HTTP), Gemeo (contexto e histórico) e Regras.
##
## Linha de comando (depois de "--"):
##   --orion=http://localhost:1026  --historico=http://localhost:8090   outra plataforma
##   --roteiro=teste      teste de ponta a ponta (dá para rodar com --headless)
##   --captura=<prefixo>  salva telas em <prefixo>_1_....png e sai

const Catalogo = preload("res://scripts/catalogo.gd")
const Interface = preload("res://scripts/interface.gd")
const Estufa3D = preload("res://scripts/estufa_3d.gd")
const CameraOrbita = preload("res://scripts/camera_orbita.gd")

var estufa: Estufa3D
var camera: CameraOrbita
var ui: Interface


func _ready() -> void:
	get_tree().auto_accept_quit = false
	estufa = Estufa3D.new()
	add_child(estufa)
	camera = CameraOrbita.new()
	add_child(camera)
	camera.make_current()
	camera.clique.connect(_ao_clicar)
	var camada := CanvasLayer.new()
	add_child(camada)
	ui = Interface.new()
	camada.add_child(ui)
	ui.dispositivo_escolhido.connect(estufa.destacar)
	Gemeo.contexto_atualizado.connect(estufa.atualizar)
	get_window().title = "Gêmeo digital da estufa · PEL 220 · %s" % Config.orion
	if Config.roteiro != "":
		# "teste" = o roteiro de ponta a ponta; outro valor = caminho de um script .gd de ensaio
		var roteiro: GDScript = load("res://scripts/teste.gd" if Config.roteiro == "teste" else Config.roteiro)
		if roteiro != null:
			add_child(roteiro.new())
	if Config.captura != "":
		_capturar()


func _notification(que: int) -> void:
	if que == NOTIFICATION_WM_CLOSE_REQUEST:
		encerrar()


## Fecha devolvendo ao repouso o que as regras ligaram (espera as requisições saírem)
func encerrar() -> void:
	Regras.encerrar()
	await get_tree().create_timer(1.5).timeout
	get_tree().quit()


func _ao_clicar(pos: Vector2) -> void:
	var de := camera.project_ray_origin(pos)
	var para := de + camera.project_ray_normal(pos) * 200.0
	var resultado := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de, para))
	if resultado.is_empty():
		ui.selecionar("")
		return
	var corpo = resultado["collider"]
	if corpo != null and corpo.has_meta("entidade"):
		ui.selecionar(str(corpo.get_meta("entidade")))


## Telas para conferir o gêmeo sem abrir o editor (usado na verificação do material)
func _capturar() -> void:
	await get_tree().create_timer(Config.captura_apos).timeout
	await _salvar("1_historico")
	ui.mostrar_aba(1)
	await _salvar("2_regras")
	ui.abrir_editor_modelo(5)
	await _salvar("3_editor")
	ui.mostrar_aba(3)
	ui.selecionar(Catalogo.SOLO_B)
	await _salvar("4_plataforma")
	ui.selecionar("")
	ui.mostrar_aba(2)
	camera.vista(Vector3(-0.3, 0.5, 0.2), 5.2, 62.0, 24.0)
	await _salvar("5_canteiros")
	camera.vista(Vector3(0, 0.9, 0), 10.5, 38.0, 30.0)
	ui.mostrar_aba(4)
	ui.escolher_cenario(1, 0, 0)
	await _salvar("6_modelo")
	get_tree().quit()


func _salvar(nome: String) -> void:
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	var caminho := "%s_%s.png" % [Config.captura, nome]
	get_viewport().get_texture().get_image().save_png(caminho)
	print("[gemeo] tela salva em ", caminho)
