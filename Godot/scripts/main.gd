extends Control
# Godot monitor (sandbox) de libnotemap: recibe JSON por UDP del puente y lo
# muestra con medidores: barra dBFS, LEDs de estado, valores fijos y teclas de
# intervalo que se iluminan al sostener. La UI se construye en _build_ui().

const HOST := "127.0.0.1"
const COL_ON   := Color(0.15, 0.85, 0.30)
const COL_OFF  := Color(0.25, 0.25, 0.28)
const COL_OOS  := Color(0.95, 0.60, 0.10)
const COL_BG   := Color(0.08, 0.08, 0.10)
const COL_TEXT := Color(0.92, 0.92, 0.95)

const MAX_LOG_LINES := 400

@export var port: int = 9407

var udp := PacketPeerUDP.new()
var log_buffer: PackedStringArray = []

var db_meter: ProgressBar
var db_value: Label
var gate_led: ColorRect
var gate_text: Label
var f0_value: Label
var cents_value: Label
var nota_value: Label
var interval_value: Label
var held_led: ColorRect
var held_text: Label
var oos_led: ColorRect
var oos_text: Label
var retr_value: Label
var oos_key: ColorRect
var interval_keys: Array[ColorRect] = []
var console: RichTextLabel


func _ready() -> void:
	_build_ui()
	if udp.bind(port, HOST) != OK:
		append_log("ERROR: no se pudo escuchar UDP :%d" % port)
		return
	append_log("Escuchando libnotemap en UDP %s:%d" % [HOST, port])
	append_log("Ejecuta en otra terminal:  python3 bridge/notemap_bridge.py")


func _process(_delta: float) -> void:
	while udp.get_available_packet_count() > 0:
		var packet: PackedByteArray = udp.get_packet()
		parse_and_render(packet.get_string_from_utf8())


func parse_and_render(line: String) -> void:
	var data: Dictionary = JSON.parse_string(line)
	if data == null or data.is_empty():
		return

	var rms := float(data.get("rms", 0.0))
	var f0 := float(data.get("f0", 0.0))
	var cents := float(data.get("cents", 0.0))
	var nota := str(data.get("nota", "---"))
	var interval := int(data.get("interval", -2))
	var gate := int(data.get("gate", 0)) != 0
	var held := int(data.get("held", 0)) != 0
	var oos := int(data.get("oos", 0)) != 0
	var retr := int(data.get("retr", 0))

	# Barra dBFS (rango -60..0) + valor.
	db_meter.value = clampf(rms, db_meter.min_value, db_meter.max_value)
	db_value.text = "%+6.1f" % rms

	gate_led.color = COL_ON if gate else COL_OFF
	gate_text.text = "OPEN" if gate else "close"

	f0_value.text = "%.1f" % f0
	cents_value.text = "%+.2f" % cents
	nota_value.text = nota

	var interval_text := str(interval) if interval >= 0 else ("OOS" if oos else "--")
	interval_value.text = interval_text

	held_led.color = COL_ON if held else COL_OFF
	held_text.text = "held" if held else "-"
	oos_led.color = COL_OOS if oos else COL_OFF
	oos_text.text = "out" if oos else "in"
	retr_value.text = str(retr)

	# Teclas de intervalo: se iluminan al sostener.
	for i in interval_keys.size():
		interval_keys[i].color = COL_ON if (held and interval == i) else COL_OFF
	oos_key.color = COL_OOS if oos else COL_OFF

	append_log(line)


# -- UI ---------------------------------------------------------------------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var header := Label.new()
	header.text = "MonitorConsole — libnotemap"
	header.add_theme_font_size_override("font_size", 20)
	header.add_theme_color_override("font_color", Color(0.42, 0.78, 1.0))
	vbox.add_child(header)

	# Medidor dBFS.
	var meter_row := HBoxContainer.new()
	meter_row.add_theme_constant_override("separation", 8)
	vbox.add_child(meter_row)
	var meter_label := _cell_label("dBFS")
	meter_label.custom_minimum_size.x = 50
	meter_row.add_child(meter_label)
	db_meter = ProgressBar.new()
	db_meter.min_value = -60.0
	db_meter.max_value = 0.0
	db_meter.show_percentage = false
	db_meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	db_meter.custom_minimum_size.y = 18
	meter_row.add_child(db_meter)
	db_value = Label.new()
	db_value.custom_minimum_size.x = 64
	db_value.text = "-00.0"
	meter_row.add_child(db_value)

	# Medidores fijos (campo : valor).
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(grid)

	var row1: Array = _add_led_row(grid, "Gate")
	gate_led = row1[0]
	gate_text = row1[1]

	f0_value = _add_text_row(grid, "f0 (Hz)")
	cents_value = _add_text_row(grid, "Centavos")
	nota_value = _add_text_row(grid, "Nota")
	interval_value = _add_text_row(grid, "Intervalo")

	var row2: Array = _add_led_row(grid, "Held")
	held_led = row2[0]
	held_text = row2[1]

	var row3: Array = _add_led_row(grid, "Fuera de escala")
	oos_led = row3[0]
	oos_text = row3[1]

	retr_value = _add_text_row(grid, "Re-triggers")

	# Teclas de intervalo iluminables.
	var key_row := HBoxContainer.new()
	key_row.add_theme_constant_override("separation", 6)
	vbox.add_child(key_row)
	key_row.add_child(_cell_label("Intervalos"))
	for i in 8:
		var key := ColorRect.new()
		key.color = COL_OFF
		key.custom_minimum_size = Vector2(26, 26)
		key_row.add_child(key)
		interval_keys.append(key)
	oos_key = ColorRect.new()
	oos_key.color = COL_OFF
	oos_key.custom_minimum_size = Vector2(26, 26)
	key_row.add_child(oos_key)
	key_row.add_child(_cell_label("OOS"))

	# Consola (historial).
	console = RichTextLabel.new()
	console.scroll_following = true
	console.size_flags_vertical = Control.SIZE_EXPAND_FILL
	console.custom_minimum_size.y = 140
	console.add_theme_color_override("default_color", COL_TEXT)
	vbox.add_child(console)


func _cell_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.65, 0.68, 0.72))
	return label


func _add_text_row(grid: GridContainer, label_text: String) -> Label:
	grid.add_child(_cell_label(label_text))
	var value := Label.new()
	value.custom_minimum_size.x = 200
	value.add_theme_font_size_override("font_size", 18)
	grid.add_child(value)
	return value


func _add_led_row(grid: GridContainer, label_text: String) -> Array:
	grid.add_child(_cell_label(label_text))
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var led := ColorRect.new()
	led.color = COL_OFF
	led.custom_minimum_size = Vector2(14, 14)
	box.add_child(led)
	var value_label := Label.new()
	value_label.add_theme_font_size_override("font_size", 16)
	box.add_child(value_label)
	grid.add_child(box)
	return [led, value_label]


func append_log(text: String) -> void:
	log_buffer.append(text)
	while log_buffer.size() > MAX_LOG_LINES:
		log_buffer.remove_at(0)
	console.text = "\n".join(log_buffer)


func _exit_tree() -> void:
	udp.close()