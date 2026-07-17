extends Area2D

const SPEED = 400.0
var direction = Vector2.LEFT
var has_been_parried = false

func _physics_process(delta):
	# Move the bullet
	position += direction * SPEED * delta
	
	# IF THE PLAYER IS PARRIING: Check if this bullet is caught inside their shield
	if not has_been_parried:
		# Get all areas currently overlapping with this bullet right now
		var overlapping_areas = get_overlapping_areas()
		for area in overlapping_areas:
			if area.name == "ParryArea":
				var player_node = area.get_parent()
				if player_node and player_node.is_parrying:
					trigger_parry_deflection()
					return # Exit early so we don't trigger damage

func _on_body_entered(body):
	if has_been_parried:
		return
	if body.name == "Player":
		# If the player is parrying when the body gets touched, trigger a successful parry!
		if body.is_parrying:
			trigger_parry_deflection()
		else:
			# Instead of queue_freeing instantly, send the bullet to the hitstop queue
			body.receive_hit(self)

func trigger_parry_deflection():
	has_been_parried = true
	print("🛡️ PARRY SUCCESSFUL!")
	$ColorRect.color = Color.CYAN
	direction = Vector2(1.0, randf_range(-0.6, 0.6)).normalized()
	get_tree().create_timer(1.0).timeout.connect(queue_free)
