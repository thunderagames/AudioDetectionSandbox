extends CharacterBody2D
# Jugador del plataformero.
#  - Salto SOLO sobre suelo sólido (is_on_floor()).
#  - Salto "a medida": mientras sostengas la nota se mantiene el empuje hacia
#    arriba hasta el límite jump_max_hold_s; soltar antes = salto corto.
#  - Ataque con flash + hitbox breve.

const CONFIG_DEFAULT := {
	"speed": 260.0,
	"jump_initial_velocity": -380.0,
	"jump_hold_velocity": -220.0,
	"jump_max_hold_s": 0.25,
	"gravity": 980.0,
	"attack_duration_s": 0.18,
}

var speed := 260.0
var jump_initial_velocity := -380.0
var jump_hold_velocity := -220.0
var jump_max_hold_s := 0.25
var gravity := 980.0
var attack_duration_s := 0.18

var _left := false
var _right := false
var _jump_trigger := false
var _jump_held := false
var _attack := false

var _jump_active := false
var _hold_timer := 0.0
var _attack_cd := 0.0
var _attack_count := 0

@onready var body: Polygon2D = $Body
@onready var hitbox: Area2D = $AttackHitbox

const COLOR_NORMAL := Color(0.25, 0.45, 0.90)
const COLOR_ATTACK := Color(1.0, 0.5, 0.1)


func configure(parameters: Dictionary) -> void:
	speed = parameters.get("speed", CONFIG_DEFAULT.speed)
	jump_initial_velocity = parameters.get("jump_initial_velocity", CONFIG_DEFAULT.jump_initial_velocity)
	jump_hold_velocity = parameters.get("jump_hold_velocity", CONFIG_DEFAULT.jump_hold_velocity)
	jump_max_hold_s = parameters.get("jump_max_hold_s", CONFIG_DEFAULT.jump_max_hold_s)
	gravity = parameters.get("gravity", CONFIG_DEFAULT.gravity)
	attack_duration_s = parameters.get("attack_duration_s", CONFIG_DEFAULT.attack_duration_s)


func set_control(left: bool, right: bool, jump_trigger: bool, jump_held: bool, attack: bool) -> void:
	_left = left
	_right = right
	_jump_trigger = jump_trigger
	_jump_held = jump_held
	_attack = attack


func get_attack_count() -> int:
	return _attack_count


func _ready() -> void:
	hitbox.monitoring = false


func _physics_process(delta: float) -> void:
	var direction := 0.0
	if _left or Input.is_action_pressed("ui_left"):
		direction -= 1.0
	if _right or Input.is_action_pressed("ui_right"):
		direction += 1.0
	velocity.x = direction * speed

	# Fallback del teclado para depurar sin libnotemap.
	var jump_now := _jump_trigger or Input.is_action_just_pressed("ui_up")
	var jump_hold := _jump_held or Input.is_action_pressed("ui_up")

	if is_on_floor() and not jump_now:
		_jump_active = false
		_hold_timer = 0.0

	# Saltar SOLO sobre suelo sólido.
	if jump_now and is_on_floor():
		_jump_active = true
		_hold_timer = 0.0
		velocity.y = jump_initial_velocity

	if _jump_active and not is_on_floor():
		_hold_timer += delta
		if jump_hold and _hold_timer <= jump_max_hold_s:
			velocity.y = jump_hold_velocity  # sostener la nota alarga el salto
		else:
			_jump_active = false
	elif not is_on_floor():
		velocity.y += gravity * delta

	move_and_slide()

	# Ataque (flash + hitbox breve).
	if _attack_cd > 0.0:
		_attack_cd = maxf(0.0, _attack_cd - delta)
		if _attack_cd == 0.0:
			body.color = COLOR_NORMAL
			hitbox.monitoring = false

	if _attack and _attack_cd == 0.0:
		_attack_cd = attack_duration_s
		_attack_count += 1
		body.color = COLOR_ATTACK
		hitbox.monitoring = true