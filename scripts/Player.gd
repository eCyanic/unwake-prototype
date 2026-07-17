extends CharacterBody2D

var is_parrying = false
var is_attacking = false
var can_parry = true
var is_in_grace_period = false
var pending_hit_source = null # Keeps track of who hit us so we can parry them retroactively
var parry_charges: int = 0
const MAX_CHARGES: int = 3
var is_dashing = false
@export_category("Player Movement Settings")
@export var SPEED = 300.0
@export var DASH_SPEED = 900.0       # Snappy, high-velocity burst
@export var DASH_DURATION = 0.15     # Short duration so it feels responsive
@export_category("HITSTOP TUNING BENCH")
@export var slowmo_intensity = 0.05   # Lower = slower time (0.0 = total freeze)
@export var slowmo_duration = 0.12    # How long (in real seconds) the game stays slowed down

@onready var resource_ui = $CanvasLayer/ResourceUI # Adjust this path to match your scene tree!
@onready var parry_timer = $ParryWindowTimer
@onready var parry_cooldown_timer = $ParryCooldownTimer
@onready var visual_shape = $ColorRect
@onready var parry_area = $ParryArea
@onready var parry_collision = $ParryArea/ParryCollider

@onready var attack_area = $AttackArea
@onready var attack_duration_timer = $AttackDurationTimer

func _ready():
	parry_area.monitoring = false
	attack_area.monitoring = false
	attack_area.visible = false # Hide attack visual by default
	parry_cooldown_timer.timeout.connect(_on_cooldown_finished)
	attack_duration_timer.timeout.connect(_on_attack_finished)
	motion_mode = MOTION_MODE_GROUNDED # Explicitly tell Godot this is a top-down/grounded style body
	safe_margin = 0.16 # Slightly wider margin gives the engine breathing room to separate overlapping shapes

func _physics_process(delta):
	# If dashing, we let start_dash handle the velocity and just slide
	if is_dashing:
		move_and_slide()
		return

	# Movement (disabled while parrying, attacking, or in grace period)
	if not is_parrying and not is_attacking and not is_in_grace_period:
		var direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		velocity = direction * SPEED
		move_and_slide()

	# Trigger Parry (only if off cooldown)
	if Input.is_action_just_pressed("parry"):
		if is_in_grace_period:
			resolve_retroactive_parry()
		elif not is_parrying and can_parry:
			start_parry()
		
	# Trigger Attack
	if Input.is_action_just_pressed("light_atk") and not is_attacking and not is_parrying and not is_in_grace_period:
		start_attack()

	# NEW: Trigger Dash
	if Input.is_action_just_pressed("dash"):
		try_dash()

func start_parry():
	is_parrying = true
	can_parry = false
	visual_shape.color = Color.CYAN
	parry_area.monitoring = true
	parry_timer.start()
	queue_redraw()

func _on_parry_window_timer_timeout():
	is_parrying = false
	parry_area.monitoring = false
	queue_redraw()
	
	# Start the cooldown timer immediately after the parry window ends
	parry_cooldown_timer.start()
	visual_shape.color = Color.DARK_GRAY # Visual cue: Grey means on cooldown!

func _on_cooldown_finished():
	can_parry = true
	visual_shape.color = Color.WHITE # Back to active color

func start_attack():
	is_attacking = true
	attack_area.monitoring = true
	attack_area.visible = true
	attack_duration_timer.start()
	
	# Simple forward lunge during attack
	velocity = Vector2.LEFT * 100 # Adjust direction based on your facing later!
	
func _on_attack_finished():
	is_attacking = false
	attack_area.monitoring = false
	attack_area.visible = false

#func _draw():
#	if is_parrying:
#		var radius = parry_collision.shape.radius
#		draw_circle(Vector2.ZERO, radius, Color(0.0, 1.0, 1.0, 0.3))


func _on_attack_area_body_entered(body):
	if body.name == "Boss" and body.has_method("take_damage"):
		body.take_damage(global_position)

# Called by bullets or the boss instead of instant death
func receive_hit(enemy_source):
	if is_parrying or is_in_grace_period:
		return
		
	# 1. TRIGGER HITSTOP: Freeze time dramatically (2% speed)
	Engine.time_scale = 0.02
	is_in_grace_period = true
	pending_hit_source = enemy_source
	visual_shape.color = Color.RED # Flash red to show they got hit!
	
	# 2. THE 3-FRAME WINDOW: Wait 0.05 seconds of REAL-WORLD time
	# (We must set ignore_time_scale to 'true' so this timer ignores the 0.02 slow-mo)
	await get_tree().create_timer(0.05, true, false, true).timeout
	
	# 3. TIMEOUT: If they didn't parry in time, resolve the actual death
	if is_in_grace_period:
		resolve_death()

# Update your grace period rescue function to utilize it
func resolve_retroactive_parry():
	is_in_grace_period = false
	Engine.time_scale = 1.0 
	print("✨ RETROACTIVE PARRY!")
	
	if pending_hit_source:
		if pending_hit_source.has_method("trigger_parry_deflection"):
			pending_hit_source.trigger_parry_deflection()
		elif pending_hit_source.has_method("get_parried"):
			pending_hit_source.get_parried()
			
	pending_hit_source = null
	
	# Instead of a standard parry sequence, refresh them for the next hit
	reward_successful_parry()
	
	# Add this new function to handle a successful reward state
func reward_successful_parry():
	is_parrying = false
	is_in_grace_period = false
	can_parry = true # INSTANT REFRESH: Ready to parry the next combo hit!
	parry_cooldown_timer.stop() # Cancel the penalty cooldown
	visual_shape.color = Color.WHITE
	parry_area.monitoring = false
	queue_redraw()
	# NEW: Add a charge and update the screen
	gain_charge()
	
func gain_charge():
	if parry_charges < MAX_CHARGES:
		parry_charges += 1
		print("⚡ CHARGE GAINED! Current: ", parry_charges)
		if resource_ui:
			resource_ui.update_charges(parry_charges)
	
func try_dash():
	# Only dash if we have a charge and aren't locked in another state
	if parry_charges > 0 and not is_dashing and not is_parrying and not is_attacking and not is_in_grace_period:
		# Spend the charge & update UI
		parry_charges -= 1
		print("💨 DASH SPENT! Charges left: ", parry_charges)
		if resource_ui:
			resource_ui.update_charges(parry_charges)
			
		# Determine dash direction based on keys held
		var dash_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down").normalized()
		
		# If the player isn't pressing any direction, default to dashing forward/right
		if dash_dir == Vector2.ZERO:
			dash_dir = Vector2.RIGHT 
			
		start_dash(dash_dir)

func start_dash(direction: Vector2):
	# (We deleted the local slowmo declarations from here!)

	is_dashing = true
	velocity = direction * DASH_SPEED
	visual_shape.color = Color(0.0, 1.0, 1.0, 0.5) # Cyan flash
	
	var has_hit_this_dash = false 
	var duration_timer = 0.0
	
	while duration_timer < DASH_DURATION:
		var delta = get_process_delta_time()
		duration_timer += delta
		
		var collision_info = move_and_collide(velocity * delta)
		
		if collision_info and not has_hit_this_dash:
			var collider = collision_info.get_collider()
			
			if collider.name == "Boss" and collider.has_method("take_damage"):
				has_hit_this_dash = true
				
				collider.take_damage(global_position)
				
				if "current_state" in collider and collider.current_state != collider.State.SWINGING:
					if "knockback_velocity" in collider:
						collider.knockback_velocity = direction * 350.0 
				
				# Uses the exported variables from the top of the script now!
				Engine.time_scale = slowmo_intensity
				await get_tree().create_timer(slowmo_duration, true).timeout
				Engine.time_scale = 1.0
			
		await get_tree().process_frame

	is_dashing = false
	velocity = Vector2.ZERO
	visual_shape.color = Color.WHITE

func resolve_death():
	is_in_grace_period = false
	Engine.time_scale = 1.0 # Unfreeze time
	print("💀 YOU DIED")
	# queue_free() or reload the scene here
	
