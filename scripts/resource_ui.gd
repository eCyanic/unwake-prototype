extends Control

var current_charges: int = 0
var max_charges: int = 3

@export var circle_radius: float = 15.0
@export var spacing: float = 45.0
@export var start_position: Vector2 = Vector2(40, 40)

# Colors
var empty_color = Color(0.2, 0.2, 0.2, 0.8) # Dark Slate Gray
var filled_color = Color(0.0, 1.0, 1.0, 1.0) # Electric Cyan
var border_color = Color(0.6, 0.6, 0.6, 0.5) # Light Gray Outline

func update_charges(new_charges: int):
	current_charges = clamp(new_charges, 0, max_charges)
	queue_redraw() # Tells Godot to redraw the circles

func _draw():
	for i in range(max_charges):
		var pos = start_position + Vector2(i * spacing, 0)
		
		# Draw the background/empty circle
		draw_circle(pos, circle_radius, empty_color)
		
		# Draw the filled circle if the player has this charge
		if i < current_charges:
			draw_circle(pos, circle_radius - 2.0, filled_color)
			
		# Draw a clean outer border ring
		draw_arc(pos, circle_radius, 0, TAU, 32, border_color, 1.5)
