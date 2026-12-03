extends Node2D
# GodotPlatformer — recibe libnotemap por UDP (bridge) y mapea intervalos de la
# escala a controles del jugador: mover(izq/der), saltar, atacar. La asignación
# se define en el inspector (export) y queda fijada como los "controles".

const HOST := "127.0.0.1"
const MAX_TRACKED_INTERVALS := 8

@export var port: int = 9408
@export_range(0, 7) var interval_left: int = 0
@export_range(0, 7) var interval_right: int = 2
@export_range(0, 7) var interval_jump: int = 4
@export_range(0, 7) var interval_attack: int = 5

var udp := PacketPeerUDP.new()

@onready var player: CharacterBody2D = %Player
@onready var status_label: Label = %StatusLabel
@onready var mapping_label: Label = %MappingLabel


func _ready() -> void:
	if udp.bind(port, HOST) != OK:
		status_label.text = "ERROR: no se pudo escuchar UDP :%d" % port
	else:
		status_label.text = "Esperando libnotemap (UDP %s:%d)…" % [HOST, port]
	mapping_label.text = "Controles → izq=%d · der=%d · salto=%d · ataque=%d" % [
		interval_left, interval_right, interval_jump, interval_attack,
	]


func _process(_delta: float) -> void:
	while udp.get_available_packet_count() > 0:
		apply(JSON.parse_string(udp.get_packet().get_string_from_utf8()))


func apply(data: Variant) -> void:
	if data == null or not data is Dictionary:
		return
	var d: Dictionary = data
	var helds: Array = d.get("helds", [])
	var trigs: Array = d.get("trigs", [])

	var is_held := func(i: int) -> bool: return i < helds.size() and bool(helds[i])
	var is_trig := func(i: int) -> bool: return i < trigs.size() and bool(trigs[i])

	player.set_control(
		is_held.call(interval_left),
		is_held.call(interval_right),
		is_trig.call(interval_jump),
		is_trig.call(interval_attack),
	)

	status_label.text = "intervalo=%s nota=%s · held[%s] trig[%s] · ataques=%d" % [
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


func _exit_tree() -> void:
	udp.close()