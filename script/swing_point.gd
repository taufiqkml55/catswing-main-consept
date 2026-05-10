class_name SwingPoint
extends Area2D

@export var swing_radius: float = 200.0
@export var show_grab_area: bool = true
@export var grab_area_color: Color = Color(0.2, 0.8, 0.3, 0.15)
@export var grab_area_line_color: Color = Color(0.2, 0.8, 0.3, 0.4)
@export var grab_area_line_width: float = 2.0

func _ready() -> void:
	add_to_group("swing_points")
	area_entered.connect(_on_area_entered)
	queue_redraw()

func _draw() -> void:
	if show_grab_area:
		# Draw filled circle (transparent)
		draw_circle(Vector2.ZERO, swing_radius, grab_area_color)
		# Draw circle outline
		draw_arc(Vector2.ZERO, swing_radius, 0, TAU, 64, grab_area_line_color, grab_area_line_width)

func _on_area_entered(_area: Area2D) -> void:
	# Signal to player that they entered swing zone
	pass
