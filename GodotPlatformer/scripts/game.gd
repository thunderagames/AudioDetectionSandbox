extends Node2D
# GodotPlatformer — recibe libnotemap por UDP (bridge) y mapea intervalos de la
# escala a controles del jugador. El layout (plataformas + bandera/meta) se
# construye desde game_config.json —edítalo para cambiar distancias y objetivo.

const HOST := "127.0.0.1"
const DATA_TIMEOUT_MS := 2000
const CONFIG_PATH := "res://config/game_config.json"
const COL_PLATFORM := Color(0.10, 0.68, 0.52)

@export var port: int = 9408
@export_range(0, 7) var interval_left: int = 0
@export_range(0, 7) var interval_right: int = 2
@export_range(0, 7) var interval_jump: int = 4
@export_range(0, 7) var interval_attack: int = 5

var udp := PacketPeerUDP.new()
var parameters := {}
var packets := 0
var last_seen_ms := 0
var goal_reached := false
var platforms_root: Node2D

@onready var player: CharacterBody2D = %Player
@onready var status_label: Label = %StatusLabel
@onready var mapping_label: Label = %MappingLabel
@onready var goal_label: Label = %GoalLabel


func _ready() -> void:
	_load_config()
	player.configure(parameters.get("player", {}))
	_build_level()

	if udp.bind(port, HOST) != OK:
		status_label.text = "ERROR: UDP :%d en uso. Cierra otra app Godot o cambia el puerto (@export port)." % port
	else:
		status_label.text = "Esperando datos… ejecuta:\n  python3 bridge/notemap_bridge.py --port %d --config ../AudioScaleDetector/configs/electric_guitar_hiz.json" % port
	mapping_label.text = "Controles → izq=%d · der=%d · salto=%d · ataque=%d — ¡llega a la bandera!" % [
		interval_left, interval_right, interval_jump, interval_attack,
	]


func _process(_delta: float) -> void:
	if goal_reached:
		return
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

	if goal_reached:
		player.set_control(false, false, false, false, false)
		return

	var is_held := func(i: int) -> bool: return i < helds.size() and bool(helds[i])
	var is_trig := func(i: int) -> bool: return i < trigs.size() and bool(trigs[i])

	player.set_control(
		is_held.call(interval_left),
		is_held.call(interval_right),
		is_trig.call(interval_jump),
		is_held.call(interval_jump),
		is_trig.call(interval_attack),
	)

	var seconds := Time.get_ticks_msec() / 1000.0
	status_label.text = "conectado (%d paq · t=%.0fs)  intervalo=%s nota=%s · ataques=%d" % [
		packets, seconds,
		str(d.get("interval", "-")),
		str(d.get("nota", "---")),
		player.get_attack_count(),
	]


# -- Nivel -------------------------------------------------------------------

func _build_level() -> void:
	platforms_root = Node2D.new()
	platforms_root.name = "Level"
	add_child(platforms_root)

	var level: Dictionary = parameters.get("level", {})
	for p in level.get("platforms", []):
		if not p is Dictionary:
			continue
		var size := Vector2(float(p.get("w", 140.0)), float(p.get("h", 26.0)))
		var body := StaticBody2D.new()
		body.position = Vector2(float(p.get("x", 200.0)), float(p.get("y", 400.0)))
		body.add_child(_rect_collider(size))
		body.add_child(_rect_visual(size, COL_PLATFORM))
		platforms_root.add_child(body)

	var flag_data: Dictionary = level.get("flag", {})
	_create_flag(Vector2(float(flag_data.get("x", 850.0)), float(flag_data.get("y", 110.0))),
		Vector2(float(flag_data.get("w", 60.0)), float(flag_data.get("h", 60.0))))


func _create_flag(position: Vector2, area: Vector2) -> void:
	var flag := Area2D.new()
	flag.name = "Flag"
	flag.position = position
	flag.add_child(_rect_collider(area))

	var visual := Node2D.new()
	visual.name = "Visual"
	var pole := Polygon2D.new()
	pole.color = Color(0.72, 0.72, 0.78)
	pole.polygon = PackedVector2Array([Vector2(-3, -area.y * 0.5), Vector2(3, -area.y * 0.5),
		Vector2(3, area.y * 0.5), Vector2(-3, area.y * 0.5)])
	var cloth := Polygon2D.new()
	cloth.color = Color(0.98, 0.75, 0.2)
	cloth.polygon = PackedVector2Array([Vector2(-3, -area.y * 0.5), Vector2(area.x * 0.6, -area.y * 0.3),
		Vector2(-3, -area.y * 0.15)])
	visual.add_child(pole)
	visual.add_child(cloth)
	flag.add_child(visual)

	flag.body_entered.connect(_on_flag_body_entered)
	platforms_root.add_child(flag)


func _on_flag_body_entered(body: Node) -> void:
	if goal_reached or body != player:
		return
	goal_reached = true
	goal_label.text = "¡META! 🏁"
	status_label.text = "¡Meta alcanzada! Reinicia la escena (F5) para volver a jugar."
	print("[game] ¡META alcanzada!")


func _rect_collider(size: Vector2) -> CollisionShape2D:
	var shape := RectangleShape2D.new()
	shape.size = size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	return collider


func _rect_visual(size: Vector2, color: Color) -> Polygon2D:
	var half := size / 2.0
	var visual := Polygon2D.new()
	visual.color = color
	visual.polygon = PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y),
		Vector2(half.x, half.y), Vector2(-half.x, half.y)])
	return visual


# -- Utilidades --------------------------------------------------------------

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