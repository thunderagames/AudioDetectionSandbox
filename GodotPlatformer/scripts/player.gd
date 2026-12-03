extends CharacterBody2D
# Jugador del plataformero: movimiento/salto/ataque empujados por game.gd desde
# los intervalos; física simple (gravedad, move_and_slide) y ataque con flash.

const SPEED := 260.0
const JUMP_VELOCITY := -520.0

var gravity := 980.0

var _left := false
var _right := false
var _jump := false
var _attack := false
var _attack_cd := 0.0
var _attack_count := 0

@onready var body: Polygon2D = $Body
@onready var hitbox: Area2D = $AttackHitbox

const COLOR_NORMAL := Color(0.25, 0.45, 0.90)
const COLOR_ATTACK := Color(1.00, 0.50, 0.10)


func set_control(left: bool, right: bool, jump: bool, attack: bool) -> void:
	_left = left
	_right = right
	_jump = jump
	_attack = attack


func get_attack_count() -> int:
	return _attack_count


func _ready() -> void:
	gravity = ProjectSettings.get_setting("physics/2d/default_gravity", 980.0)
	hitbox.monitoring = false


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta

	var direction := 0.0
	# Fallback: flechas del teclado (para probar el juego sin libnotemap).
	if _left or Input.is_action_pressed("ui_left"):
		direction -= 1.0
	if _right or Input.is_action_pressed("ui_right"):
		direction += 1.0
	velocity.x = direction * SPEED

	if _jump or Input.is_action_just_pressed("ui_up"):
		velocity.y = JUMP_VELOCITY

	move_and_slide()

	if _attack_cd > 0.0:
		_attack_cd = maxf(0.0, _attack_cd - delta)
		if _attack_cd == 0.0:
			_body_idle()

	if _attack and _attack_cd == 0.0:
		_attack_cd = 0.18
		_attack_count += 1
		body.color = COLOR_ATTACK
		hitbox.monitoring = true


func _body_idle() -> void:
	body.color = COLOR_NORMAL
	hitbox.monitoring = false