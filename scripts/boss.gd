extends CharacterBody2D

enum State { IDLE, TELEGRAPHING, SWINGING, RECOVERY }
var current_state = State.IDLE

@export_category("Colors")
@export var base_color: Color = Color("e06666")

@export_category("Telegraph & Wind-up")
@export var windup_duration: float = 0.6
@export var blink_duration: float = 0.12
@export var windup_angle_degrees: float = -75.0

@export_category("Attack Settings")
@export var swing_speed: float = 18.0           # Snappy swing!
@export var swing_duration: float = 0.18         # Active collision window

@onready var body_visual = $BodyVisual
@onready var pivot = $Pivot
@onready var weapon_area = $Pivot/BossWeapon
@onready var attack_timer = $AttackTimer

var current_swing_speed = 0.0
var knockback_velocity = Vector2.ZERO

func _ready():
	weapon_area.monitoring = false
	weapon_area.visible = true 
	weapon_area.area_entered.connect(_on_weapon_hit_player_shield)
	weapon_area.body_entered.connect(_on_weapon_hit_player_body)
	attack_timer.timeout.connect(_start_attack_sequence)
	body_visual.color = base_color
	#Below is to make sure we don't get glued together if player collides from bottom collision.
	motion_mode = MOTION_MODE_GROUNDED
	safe_margin = 0.16

func _physics_process(delta):
# Handle body knockback decay
	knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, 500 * delta)
	velocity = knockback_velocity
	# ONLY move_and_slide if the boss actually has a reason to move!
	# This stops the boss from aggressively 'shoving' back against the player when idle
	if velocity != Vector2.ZERO or current_state == State.SWINGING:
		move_and_slide()

	match current_state:
		State.IDLE:
			# Smoothly ease the weapon back to rest
			pivot.rotation = lerp_angle(pivot.rotation, 0.0, 10.0 * delta)
			
		State.TELEGRAPHING:
			# Eases the weapon into its pull-back stance
			var target_angle = deg_to_rad(windup_angle_degrees)
			pivot.rotation = lerp_angle(pivot.rotation, target_angle, 6.0 * delta)
			
		State.SWINGING:
				pivot.rotation += current_swing_speed * delta

func _start_attack_sequence():
	# Only start a combo if we are resting peacefully in IDLE state
	if current_state != State.IDLE:
		return
		
	# Disable the automatic timer so combos don't overlap with themselves
	attack_timer.stop()

	# HIT 1: Standard pull-back (left-to-right swing)
	await execute_single_combo_hit(-75.0, 18.0)
	await get_tree().create_timer(0.2).timeout # Pause between swings (Rhythm)
	
	# HIT 2: Reverse pull-back (right-to-left swing)
	# (Flips the wind-up angle to the positive side, and swings negative)
	await execute_single_combo_hit(75.0, -18.0)
	await get_tree().create_timer(0.2).timeout
	
	# HIT 3: Final heavy swing
	await execute_single_combo_hit(-90.0, 20.0)
	
	# Combo finished completely! Go to recovery, then back to idle
	current_state = State.RECOVERY
	body_visual.color = base_color
	
	# Rest for a second before starting the 3-second attack clock again
	await get_tree().create_timer(1.0).timeout
	current_state = State.IDLE
	attack_timer.start()

func execute_single_combo_hit(target_windup_angle_deg: float, target_swing_speed: float):
	current_state = State.TELEGRAPHING
	windup_angle_degrees = target_windup_angle_deg
	body_visual.color = base_color
	
	# 1. Antici... pation! Pull weapon back
	var pull_back_time = max(0.01, windup_duration - blink_duration)
	await get_tree().create_timer(pull_back_time).timeout
	
	# 2. THE PARRY SIGNAL: Flash yellow
	if current_state == State.TELEGRAPHING:
		body_visual.color = Color.YELLOW
		await get_tree().create_timer(blink_duration).timeout
		
		# 3. SWING PHASE
		if current_state == State.TELEGRAPHING:
			current_state = State.SWINGING
			body_visual.color = base_color
			current_swing_speed = target_swing_speed
			weapon_area.monitoring = true # Activate hitbox
			
			# Keep the swing moving for its set duration
			await get_tree().create_timer(swing_duration).timeout
			
			# Clean up hitbox immediately at the end of this swing
			weapon_area.monitoring = false

# FEEDBACK: Boss weapon gets parried
# FEEDBACK: Boss weapon gets parried
func get_parried():
	print("🛡️ BOSS: My attack was parried!")
	weapon_area.set_deferred("monitoring", false) # Safely turn off weapon collider
	# Push the physical boss body back slightly (no weapon rotation freeze/jumpcut)
	knockback_velocity = Vector2.RIGHT * 200.0

func take_damage(attacker_position: Vector2):
	body_visual.color = Color.WHITE
	var push_direction = (global_position - attacker_position).normalized()
	knockback_velocity = push_direction * 250.0
	await get_tree().create_timer(0.1).timeout
	body_visual.color = base_color

func _on_weapon_hit_player_shield(area):
	if area.name == "ParryArea":
		var player = area.get_parent()
		if player and player.is_parrying:
			player.reward_successful_parry()
			get_parried()

func _on_weapon_hit_player_body(body):
	if body.name == "Player" and current_state == State.SWINGING:
		if not body.is_parrying:
			body.receive_hit(self)
