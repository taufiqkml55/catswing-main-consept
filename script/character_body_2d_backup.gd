extends CharacterBody2D

@onready var animation_sprite_2d: AnimatedSprite2D = $AnimationSprite2D

@export var SPEED: float = 150.0
@export var JUMP_VELOCITY: float = -250.0
@export var swing_acceleration: float = 4.0
@export var swing_max_speed: float = 12.0
@export var rope_climb_speed: float = 50.0
@export var max_rope_length: float = 150.0
@export var ground_slide_friction: float = 800.0

# Camera shake variables
@export var rope_grab_shake_intensity: float = 2.0
@export var rope_grab_shake_duration: float = 0.3
@export var rope_grab_shake_punch: float = 1.5  # Initial impact intensity
@export var rope_grab_shake_frequency: float = 12.0  # Oscillation speed

# Indicator variables
var was_near_ropes: bool = false

# Dynamic Grapple variables
@export var grapple_range: float = 150.0
var dynamic_swing_anchor: Node2D = null
var was_mouse_pressed: bool = false

var jumpmax: int = 2
var jumpuse: int = 0
var was_in_air: bool = false
var air_jump_available: bool = false  # Can jump once after swinging
var camera_shake_timer: float = 0.0
var rope_grab_direction: Vector2 = Vector2.ZERO  # Direction to rope when grabbed
var nearby_ropes: Array = []  # Ropes currently in grab range

# Rope appearance variables
@export var rope_color: Color = Color.DARK_GOLDENROD
@export var rope_width: float = 1.0
@export var rope_flexibility: float = 1.5 # Controls how much the rope sags when slack

# Swing variables
var is_swinging: bool = false
var is_rolling: bool = false
@export var max_spin_count: int = 1
var current_spin_angle: float = 0.0
var current_swing_point: Node2D = null
var swing_angle: float = 0.0
var swing_angular_velocity: float = 0.0
var swing_radius: float = 0.0
var swing_points: Array = []

# Rope shoot delay variables
# Mouse cursor and effects variables
@export var custom_cursor_enabled: bool = true
@export var grab_effect_scale: float = 5.0
@export var grab_effect_color: Color = Color.WEB_GREEN
@export var grab_effect_duration: float = 0.2
var grab_effect_timer: float = 0.0
var grab_effect_position: Vector2 = Vector2.ZERO
var show_grab_effect: bool = false
var is_shooting_rope: bool = false
var target_swing_point: Node2D = null
var rope_shoot_progress: float = 0.0

func _ready() -> void:
	$AnimationSprite2D.animation_finished.connect(_on_anim_finished)
	

func _physics_process(delta: float) -> void:
	var is_mouse_pressed: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var mouse_just_pressed: bool = is_mouse_pressed and not was_mouse_pressed
	
	# Update camera shake
	if camera_shake_timer > 0.0:
		camera_shake_timer -= delta
		_apply_camera_shake()
	else:
		# Reset camera offset when shake ends
		$Camera2D.offset = Vector2.ZERO
	
	was_near_ropes = nearby_ropes.size() > 0
	# Update nearby ropes for indicator display
	_update_nearby_ropes()
	
	# Update custom mouse cursor
	_update_mouse_cursor()
	
	# Update grab effect
	if show_grab_effect:
		grab_effect_timer -= delta
		if grab_effect_timer <= 0.0:
			show_grab_effect = false
		queue_redraw()
	
	# Update floating text indicator node
	if has_node("GrabIndicatorLabel"):
		if nearby_ropes.size() > 0 and not is_swinging:
			$GrabIndicatorLabel.visible = true
			var time = Time.get_ticks_msec() / 1000.0
			var bob = sin(time * 6.0) * 3.0
			$GrabIndicatorLabel.position.y = -40.0 + bob
		else:
			$GrabIndicatorLabel.visible = false
	
	# Handle rope shooting progress
	if is_shooting_rope:
		rope_shoot_progress += delta / 0.15 # 0.15 seconds delay
		queue_redraw()
		
		# Allow canceling the shoot early
		if Input.is_action_just_pressed("jump") or (mouse_just_pressed and rope_shoot_progress > 0.05):
			is_shooting_rope = false
			if is_instance_valid(dynamic_swing_anchor):
				dynamic_swing_anchor.queue_free()
				dynamic_swing_anchor = null
			target_swing_point = null
			queue_redraw()
		elif rope_shoot_progress >= 1.0:
			is_shooting_rope = false
			_start_swing(target_swing_point)
			# Trigger grab effect at anchor position
			if target_swing_point != null:
				grab_effect_position = target_swing_point.global_position
				grab_effect_timer = grab_effect_duration
				show_grab_effect = true

	# Handle swinging
	if is_swinging:
		_update_swing(delta, mouse_just_pressed)
		
		# Allow player to look left/right while swinging based on movement keys
		var swing_direction := Input.get_axis("left", "right")
		if swing_direction != 0:
			$AnimationSprite2D.flip_h = swing_direction < 0
			
		# Play jumping/falling animation while swinging
		if velocity.y < 0:
			$AnimationSprite2D.play("jump")
		else:
			$AnimationSprite2D.play("mid air")
		
		# Update speed meter while swinging
		_update_speed_meter()
	else:
		# Hide speed meter when not swinging
		if $Camera2D.has_node("SpeedMeterLabel"):
			$Camera2D/SpeedMeterLabel.visible = false
		
		# Add the gravity.
		if not is_on_floor():
			velocity += get_gravity() * delta
		else:
			jumpuse = 0
			air_jump_available = false  # Reset air jump when landing
		
		# Track if player is in air
		if not is_on_floor():
			was_in_air = true
			
		# Handle jump - try to grab swing point
		if Input.is_action_just_pressed("grab"):
			_try_grab_swing_point()
			
		if mouse_just_pressed:
			_try_shoot_grapple()
			
		# Normal jump if no swing point grabbed
		if Input.is_action_just_pressed("jump"):
			# Standard jump and double jump
			if jumpuse < jumpmax:
				$AnimationSprite2D.play("jump")
				velocity.y = JUMP_VELOCITY
				jumpuse += 1
			# Check for bonus air jump after swinging
			elif air_jump_available:
				$AnimationSprite2D.play("jump")
				velocity.y = JUMP_VELOCITY
				air_jump_available = false
			
		var direction := Input.get_axis("left", "right")
		
		# Handle movement direction
		if direction != 0:
			# Face the direction of movement regardless of ground state
			$AnimationSprite2D.flip_h = direction < 0
			
			if is_on_floor():
				# If we are going faster than walk SPEED, keep sliding instead of snapping
				if abs(velocity.x) > SPEED and sign(velocity.x) == sign(direction):
					velocity.x = move_toward(velocity.x, direction * SPEED, ground_slide_friction * delta)
				elif abs(velocity.x) > SPEED:
					# Sliding but trying to walk the other way (brake harder)
					velocity.x = move_toward(velocity.x, direction * SPEED, ground_slide_friction * 2.0 * delta)
				else:
					velocity.x = direction * SPEED
			else:
				# In air: allow steering but DON'T kill fast momentum
				if (direction > 0 and velocity.x < SPEED) or (direction < 0 and velocity.x > -SPEED):
					velocity.x = move_toward(velocity.x, direction * SPEED, 1000 * delta)
		else:
			if is_on_floor():
				# If we are going faster than walk SPEED, slide to a stop
				if abs(velocity.x) > SPEED:
					velocity.x = move_toward(velocity.x, 0, ground_slide_friction * delta)
				else:
					velocity.x = move_toward(velocity.x, 0, SPEED)
			else:
				# In air: slowly lose momentum if not pressing anything
				velocity.x = move_toward(velocity.x, 0, 100 * delta)
		
		# Prioritize animation states: Jump > Mid-air > Run/Idle
		if not is_on_floor():
			# In air - check if actively jumping (moving upward) or falling
			if velocity.y < 0:
				# Moving upward - play jump animation
				$AnimationSprite2D.play("jump")
			else:
				# Falling - play mid-air animation (force switch from jump)
				$AnimationSprite2D.play("mid air")
				
			if is_rolling:
				var spin_dir = sign(velocity.x)
				if spin_dir == 0:
					spin_dir = -1.0 if $AnimationSprite2D.flip_h else 1.0
					
				var max_angle: float = max_spin_count * TAU
				if current_spin_angle < max_angle:
					var step: float = 18.0 * delta
					if current_spin_angle + step > max_angle:
						step = max_angle - current_spin_angle
					current_spin_angle += step
					$AnimationSprite2D.rotation = spin_dir * current_spin_angle
		else:
			is_rolling = false
			$AnimationSprite2D.rotation = 0.0
			# On ground - play run or idle
			if direction != 0:
				$AnimationSprite2D.play("run")
			else:
				$AnimationSprite2D.play("idle")

	move_and_slide()
	was_mouse_pressed = is_mouse_pressed
	
func _on_anim_finished() -> void:
	if $AnimationSprite2D.animation == "jump":
		$AnimationSprite2D.play("idle")

# Swing mechanics
func _try_grab_swing_point() -> bool:
	if is_swinging or is_shooting_rope:
		return false
	
	# Fetch swing points dynamically so it always finds them
	swing_points = get_tree().get_nodes_in_group("swing_points")
	
	# Check if any swing point overlaps with the player
	for swing_point: Area2D in swing_points:
		if swing_point.overlaps_body(self):
			is_shooting_rope = true
			target_swing_point = swing_point
			rope_shoot_progress = 0.0
			return true
	
	return false

func _update_nearby_ropes() -> void:
	# Update list of ropes in grab range for indicator display
	nearby_ropes.clear()
	swing_points = get_tree().get_nodes_in_group("swing_points")
	
	if not is_swinging and not is_shooting_rope:
		for swing_point: Area2D in swing_points:
			if is_instance_valid(swing_point) and swing_point.overlaps_body(self):
				nearby_ropes.append(swing_point)

func _start_swing(swing_point: Node2D) -> void:
	is_swinging = true
	is_rolling = false
	$AnimationSprite2D.rotation = 0.0
	current_swing_point = swing_point
	swing_radius = global_position.distance_to(swing_point.global_position)
	
	jumpuse = jumpmax  # Prevent double jumping while swinging
	# Removed $AnimationSprite2D.play("run")
	
	# Trigger camera shake on rope grab - capture direction to rope
	rope_grab_direction = (swing_point.global_position - global_position).normalized()
	camera_shake_timer = rope_grab_shake_duration

func _update_swing(delta: float, mouse_just_pressed: bool = false) -> void:
	if not is_swinging or current_swing_point == null:
		is_swinging = false
		return
	
	# 1. Damping (decreases swing speed over time to simulate friction)
	velocity *= (1.0 - 0.3 * delta)
	
	# 2. Apply gravity naturally
	velocity += get_gravity() * delta
	
	# 3. Get input for pumping the swing
	var pump_input: float = Input.get_axis("left", "right")
	
	# Add pump acceleration ONLY when below the anchor (bottom 180 degrees)
	if pump_input != 0 and global_position.y > current_swing_point.global_position.y:
		velocity.x += pump_input * (swing_acceleration * 150.0) * delta
	
	# 4. Limit maximum speed
	var max_speed: float = swing_max_speed * 60.0
	if velocity.length() > max_speed:
		velocity = velocity.normalized() * max_speed
	
	# 5. Rope distance constraint (makes it act like a rope, not a stick)
	var direction_to_anchor: Vector2 = current_swing_point.global_position - global_position
	var distance: float = direction_to_anchor.length()
	
	# If we hit the end of the rope length, snap back and redirect velocity
	if distance >= swing_radius:
		var normal: Vector2 = direction_to_anchor.normalized()
		
		# Pull position exactly to the boundary of the rope radius
		global_position = current_swing_point.global_position - normal * swing_radius
		
		# Remove any velocity moving OUTWARD from the anchor (snaps to a tangential arc)
		var outward_vel: float = -velocity.dot(normal)
		if outward_vel > 0:
			velocity += normal * outward_vel
			
	# Handle release from swing
	if Input.is_action_just_pressed("grab") or mouse_just_pressed:
		_release_swing()
		
	# Handle climbing rope (shortening length)
	if Input.is_action_pressed("jump") or Input.is_action_pressed("ui_up"):
		swing_radius = max(30.0, swing_radius - rope_climb_speed * delta)  # Climb up, min length 30
		
	# Handle sliding down rope (lengthening)
	if Input.is_action_pressed("ui_down") or Input.is_action_pressed("down"):
		swing_radius = min(max_rope_length, swing_radius + rope_climb_speed * delta)  # Climb down, max length max_rope_length
	
	# Request frame redraw for the rope
	queue_redraw()

func _release_swing() -> void:
	if not is_swinging:
		return
	
	is_swinging = false
	is_rolling = true
	current_spin_angle = 0.0
	current_swing_point = null
	
	if is_instance_valid(dynamic_swing_anchor):
		dynamic_swing_anchor.queue_free()
		dynamic_swing_anchor = null
		
	queue_redraw()
	
	# Prevent standard double jumps while falling from rope
	jumpuse = jumpmax
	air_jump_available = true  # Grant exactly one bonus air jump after swinging

func _try_shoot_grapple() -> bool:
	if is_swinging or is_shooting_rope:
		return false
		
	var space_state = get_world_2d().direct_space_state
	var mouse_pos = get_global_mouse_position()
	var direction = (mouse_pos - global_position).normalized()
	
	var query = PhysicsRayQueryParameters2D.create(global_position, global_position + direction * grapple_range, 1)
	query.exclude = [self]
	
	var result = space_state.intersect_ray(query)
	var anchor_pos: Vector2
	
	if result:
		anchor_pos = result.position
	else:
		var dist = min(global_position.distance_to(mouse_pos), grapple_range)
		anchor_pos = global_position + direction * dist
		
	is_shooting_rope = true
	
	# Clean up any existing dynamic anchor
	if is_instance_valid(dynamic_swing_anchor):
		dynamic_swing_anchor.queue_free()
		
	dynamic_swing_anchor = Node2D.new()
	dynamic_swing_anchor.global_position = anchor_pos
	get_tree().current_scene.add_child(dynamic_swing_anchor)
	
	target_swing_point = dynamic_swing_anchor
	rope_shoot_progress = 0.0
	return true

func _draw() -> void:
	if is_swinging and current_swing_point != null:
		var direction_to_anchor: Vector2 = current_swing_point.global_position - global_position
		var distance: float = direction_to_anchor.length()
		
		if distance < swing_radius - 5.0:
			# Slack rope - draw with a realistic droop/curve
			var points = PackedVector2Array()
			var segments = 12
			var end_point = direction_to_anchor
			
			# Calculate the drop amount based on slack and flexibility
			var slack = max(0.0, swing_radius - distance)
			var drop_amount = slack * 0.8 * rope_flexibility
			
			# Use a quadratic bezier curve for realistic gravity sagging
			# Control point is between player and anchor, pulled down by gravity (drop_amount)
			var control_point = end_point / 2.0 + Vector2(0, drop_amount)
			
			for i in range(segments + 1):
				var t = float(i) / segments
				var q0 = Vector2.ZERO.lerp(control_point, t)
				var q1 = control_point.lerp(end_point, t)
				var curve_point = q0.lerp(q1, t)
				points.append(curve_point)
				
			draw_polyline(points, rope_color, rope_width)
		else:
			# Taut rope - straight line
			draw_line(Vector2.ZERO, direction_to_anchor, rope_color, rope_width)
			
	elif is_shooting_rope and target_swing_point != null:
		var end_point = (target_swing_point.global_position - global_position) * rope_shoot_progress
		draw_line(Vector2.ZERO, end_point, rope_color, rope_width)
	
	# Draw grab effect at anchor point
	if show_grab_effect and grab_effect_timer > 0.0:
		var progress = 1.0 - (grab_effect_timer / grab_effect_duration)
		var effect_pos = grab_effect_position - global_position
		var effect_scale = grab_effect_scale * (1.0 + progress * 2.0)  # Grows outward
		var effect_alpha = grab_effect_color.a * (1.0 - progress)  # Fades out
		var effect_color = grab_effect_color
		effect_color.a = effect_alpha
		
		# Draw expanding circle
		draw_circle(effect_pos, effect_scale, effect_color)
		# Draw bright outline
		var outline_color = grab_effect_color
		outline_color.a = effect_alpha * 2.0
		draw_arc(effect_pos, effect_scale, 0, TAU, 32, outline_color, 2.0)



func _apply_camera_shake() -> void:
	# Calculate progress (1.0 at start, 0.0 at end)
	var shake_progress: float = camera_shake_timer / rope_grab_shake_duration
	
	# Initial punch impact that fades quickly
	var punch_power: float = shake_progress * rope_grab_shake_punch
	
	# Oscillating wave component for dynamic effect
	var time_elapsed: float = rope_grab_shake_duration - camera_shake_timer
	var oscillation: float = sin(time_elapsed * rope_grab_shake_frequency * PI * 2.0)
	
	# Base shake that decays over time
	var base_shake: float = shake_progress * rope_grab_shake_intensity
	
	# Combine punch (directional) and oscillation (perpendicular) for dynamic effect
	var shake_offset: Vector2 = rope_grab_direction * (punch_power + oscillation * base_shake * 0.5)
	
	# Add perpendicular oscillation for more dynamic feel
	var perpendicular: Vector2 = Vector2(-rope_grab_direction.y, rope_grab_direction.x)
	shake_offset += perpendicular * (oscillation * base_shake * 0.3)
	
	$Camera2D.offset = shake_offset


func _update_speed_meter() -> void:
	if not $Camera2D.has_node("SpeedMeterLabel"):
		return
	
	# Show the speed meter
	$Camera2D/SpeedMeterLabel.visible = true
	
	# Calculate current velocity magnitude in m/s
	# Assuming 16 pixels = 1 meter (standard platformer scale)
	var velocity_magnitude: float = velocity.length()
	var speed_ms: float = (velocity_magnitude / 16.0) * 0.2
	
	# Update the label text
	$Camera2D/SpeedMeterLabel.text = "%.2f m/s" % speed_ms

func _update_mouse_cursor() -> void:
	if not custom_cursor_enabled:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	
	# Check if mouse is over any nearby rope
	var mouse_over_rope: bool = false
	
	for rope in nearby_ropes:
		if rope != null and is_instance_valid(rope):
			var distance = global_position.distance_to(rope.global_position)
			# Check if mouse is near the rope position (rough approximation)
			var screen_pos = get_canvas_transform() * rope.global_position
			var mouse_pos = get_global_mouse_position()
			if mouse_pos.distance_to(rope.global_position) < 40.0:
				mouse_over_rope = true
				break
	
	# Set custom cursor based on state
	if mouse_over_rope:
		# Crosshair cursor when hovering over rope
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		# You can add a custom cursor image here later
		# Input.set_custom_mouse_cursor(crosshair_image, Input.CURSOR_CROSS)
	else:
		# Normal cursor
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
