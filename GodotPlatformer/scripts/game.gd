extends Node2D
# GodotPlatformer — recibe libnotemap por UDP (bridge) y mapea intervalos de la
# escala a controles del jugador. Incluye DIAGNÓSTICO en la HUD para saber si el
# puente envía datos (y si va la versión nueva con helds/trigs).

const HOST := "127.0.0.1"
const MAX_TRACKED_INTERVALS := 8
const DATA_TIMEOUT_MS := 2000
const CONFIG_PATH := "res://config/game_config.json"

@export var port: int = 9408
@export_range(0, 7) var interval_left: int = 0
@export_range(0, 7) var interval_right: int = 2
@export_range(0, 7) var interval_jump: int = 4
@export_range(0, 7) var interval_attack: int = 5

var udp := PacketPeerUDP.new()
var parameters := {}
var packets := 0
var last_seen_ms := 0

@onready var player: CharacterBody2D = %Player
@onready var status_label: Label = %StatusLabel
@onready var mapping_label: Label = %MappingLabel


func _ready() -> void:
	_load_config()
	player.configure(parameters.get("player", {}))
	if udp.bind(port, HOST) != OK:
		status_label.text = "ERROR: UDP :%d en uso. Cierra otra app Godot o cambia el puerto (@export port)." % port
	else:
		status_label.text = "Esperando datos… ejecuta:\n  python3 bridge/notemap_bridge.py --port %d --config ../AudioScaleDetector/configs/electric_guitar_hiz.json" % port
	mapping_label.text = "Controles → izq=%d · der=%d · salto=%d · ataque=%d" % [
		interval_left, interval_right, interval_jump, interval_attack,
	]


func _process(_delta: float) -> void:
	while udp.get_available_packet_count() > 0:
		apply(JSON.parse_string(udp.get_packet().get_string_from_utf8()))

	var now: int = Time.get_ticks_msec()
	if last_seen_ms != 0 and now - last_seen_ms > DATA_TIMEOUT_MS:
		status_label.text = "SIN DATOS >%d s — ¿puente corriendo con --port %d?\n  python3 bridge/notemap_bridge.py --port %d --config ../AudioScaleDetector/configs/electric_guitar_hiz.json" % [
			DATA_TIMEOUT_MS / 1000, port, port,
		]


func apply(data: Variant) -> void:
	if data == null or not data is Dictionary:
		return
	var d: Dictionary = data
	var helds: Array = d.get("helds", [])
	var trigs: Array = d.get("trigs", [])
	packets += 1
	last_seen_ms = Time.get_ticks_msec()
	if packets == 1:
		print("[UDP] primer datagrama recibido en :%d" % port)

	if helds.is_empty() and trigs.is_empty():
		status_label.text = "⚠ puente SIN helds/trigs (versión vieja).\nReinicia con: python3 bridge/notemap_bridge.py --port %d" % port
		return

	var is_held := func(i: int) -> bool: return i < helds.size() and bool(helds[i])
	var is_trig := func(i: int) -> bool: return i < trigs.size() and bool(trigs[i])

	player.set_control(
		is_held.call(interval_left),
		is_held.call(interval_right),
		is_trig.call(interval_jump),   # dispara el salto
		is_held.call(interval_jump),   # sostener la nota alarga el salto
		is_trig.call(interval_attack),
	)

	var seconds := Time.get_ticks_msec() / 1000.0
	status_label.text = "conectado (%d paq · t=%.0fs)  intervalo=%s nota=%s · held[%s] trig[%s] · ataques=%d" % [
		packets, seconds,
		str(d.get("interval", "-")),
		str(d.get("nota", "---")),
		_idx_summary(helds),
		_idx_summary(trigs),
		player.get_attack_count(),
	]


func _idx_summary(array: Array) -> String:
	var out := PackedStringArray()
	for i in array.size():
		if bool(array[i]):
			out.append(str(i))
	return ",".join(out)


func _load_config() -> void:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		print("[game] no se encontró %s; usando defaults" % CONFIG_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		parameters = parsed


func _exit_tree() -> void:
	udp.close()