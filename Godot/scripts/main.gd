extends Control
# Consola Godot sanbox: muestra en tiempo real las métricas que publica
# bridge/notemap_bridge.py por UDP (JSON por datagrama).

const HOST := "127.0.0.1"
@export var port: int = 9407

var udp := PacketPeerUDP.new()
var max_log_lines := 300
var log_buffer: PackedStringArray = []

@onready var status_label: Label = $Panel/VBox/Status
@onready var console_label: RichTextLabel = $Panel/VBox/Console

func _ready() -> void:
	if udp.bind(port, HOST) != OK:
		append_log("ERROR: no se pudo escuchar UDP :%d" % port)
		return
	append_log("Escuchando libnotemap en UDP %s:%d" % [HOST, port])
	append_log("Arranca el puente en otra terminal:")
	append_log("  python3 bridge/notemap_bridge.py [--config <json>]")

func _process(_delta: float) -> void:
	while udp.get_available_packet_count() > 0:
		var packet: PackedByteArray = udp.get_packet()
		var line := packet.get_string_from_utf8()
		parse_and_render(line)

func parse_and_render(line: String) -> void:
	var data: Dictionary = JSON.parse_string(line)
	if data.is_empty():
		return
	var interval := int(data.get("interval", -2))
	var interval_text := str(interval) if interval >= 0 else ("OOS" if int(data.get("oos", 0)) else "--")
	status_label.text = "gate=%s | %+6.1f dBFS | f0=%7.1f Hz (%6.2f c) | nota=%-4s | int=%3s %s | retr=%d" % [
		"open" if int(data.get("gate", 0)) else "close",
		float(data.get("rms", 0.0)),
		float(data.get("f0", 0.0)),
		float(data.get("cents", 0.0)),
		str(data.get("nota", "---")),
		interval_text,
		"H" if int(data.get("held", 0)) else " ",
		int(data.get("retr", 0)),
	]
	append_log(line)

func _exit_tree() -> void:
	udp.close()

func append_log(text: String) -> void:
	log_buffer.append(text)
	while log_buffer.size() > max_log_lines:
		log_buffer.remove_at(0)
	console_label.text = "\n".join(log_buffer)