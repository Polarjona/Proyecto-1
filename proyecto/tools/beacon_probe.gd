extends SceneTree

## Sonda manual del anuncio de salas por UDP (el buscador del panel LAN).
## Arranca dos procesos: el anfitrión anuncia una sala y el invitado la busca
## sin escribir ninguna IP.
##
##   godot --headless --path . -s res://tools/beacon_probe.gd -- --role=host --room=S1
##   godot --headless --path . -s res://tools/beacon_probe.gd -- --role=client --room=S1
##
## El puerto de la sala (17998) no choca con la partida normal.

const PORT := 17998

## Esperas en segundos, no en fotogramas: sin ventana el juego corre a miles de
## fotogramas por segundo y una espera corta en fotogramas no deja salir el aviso.
const HOST_WAIT := 12.0

const CLIENT_WAIT := 12.0

var _failures: int = 0

var _role: String = "host"

var _lan: Node

## Nombre de la sala. El lanzador pasa uno distinto en cada prueba: una sonda
## anterior que aún no ha cerrado su sala no debe contar como duplicado.
var _room_name: String = "SalaSonda"


func _initialize() -> void:
	_role = _arg("--role", "host")
	_room_name = _arg("--room", "SalaSonda")
	_lan = root.get_node("LanSession")
	_run()


func _arg(key: String, fallback: String) -> String:
	for value in OS.get_cmdline_user_args():
		if value.begins_with(key + "="):
			return value.substr(key.length() + 1)
	return fallback


## Salas anunciadas que son esta misma prueba.
func _matching() -> Array:
	var mine: Array = []
	for host: Dictionary in _lan.discovered_hosts():
		if String(host.get("name", "")) == _room_name:
			mine.append(host)
	return mine


func _check(condition: bool, label: String) -> void:
	if condition:
		print("OK:   ", label)
	else:
		print("FAIL: ", label)
		_failures += 1


func _run() -> void:
	await process_frame
	if _role == "host":
		var error: String = _lan.host_game(_room_name, PORT)
		_check(error.is_empty(), "El anfitrión crea la sala")
		# El aviso se manda cada segundo; se deja tiempo a varios envíos.
		await create_timer(HOST_WAIT).timeout
		_lan.leave()
	else:
		_lan.scan_hosts(true)
		var mine := _matching()
		var deadline := Time.get_ticks_msec() + int(CLIENT_WAIT * 1000.0)
		while Time.get_ticks_msec() < deadline and mine.is_empty():
			await create_timer(0.1).timeout
			mine = _matching()
		_check(not mine.is_empty(), "La sala aparece en el buscador")
		if not mine.is_empty():
			var host: Dictionary = mine[0]
			print("     sala: ", host)
			_check(int(host.get("port", 0)) == PORT, "El puerto anunciado es el de la sala")
			# El aviso sale por varias direcciones: la sala debe salir una vez.
			await create_timer(4.0).timeout
			_check(_matching().size() == 1, "La sala no se duplica en la lista")
		_lan.scan_hosts(false)
	print("RESULT: %d fallos (%s)" % [_failures, _role])
	quit(1 if _failures > 0 else 0)
