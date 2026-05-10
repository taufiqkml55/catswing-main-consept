extends CharacterBody2D

# --- Nodes ---
@onready var animation_sprite_2d: AnimatedSprite2D = $AnimationSprite2D
@onready var camera_2d: Camera2D = $Camera2D

# --- Movement & Jumping ---
@export var SPEED: float = 150.0
@export var JUMP_VELOCITY: float = -250.0
@export var ground_slide_friction: float = 800.0

var jumpmax: int = 2
var jumpuse: int = 0
var was_in_air: bool = false
var air_jump_available: bool = false  # Bonus jump after swinging

# --- Swing Mechanics ---
@export var swing_acceleration: float = 4.0
@export var swing_max_speed: float = 12.0
@export var swing_ground_friction: float = 4.0
@export var rope_climb_speed: float = 50.0
@export var edge_jump_velocity: float = -250.0
@export var max_rope_length: float = 200.0
@export var swing_length_damping: float = 0.002
@export var short_rope_threshold: float = 40.0
@export var short_rope_damping: float = 15.0

var is_swinging: bool = false
var current_swing_point: Node2D = null
var swing_radius: float = 0.0

# --- Grappling Hook ---
@export var grapple_range: float = 200.0
@export var auto_grab_range: float = 200.0
@export var grapple_pull_speed: float = 400.0
@export var grab_pull_range: float = 10.0
var target_swing_radius: float = 0.0
@export var grapple_auto_retract: bool = true
@export var grapple_pull_duration: float = 3.0
var grapple_pull_timer: float = 0.0
var is_shooting_rope: bool = false
var visual_rope_slack: float = 0.0
var is_retracting_rope: bool = false
var is_retracting_from_success: bool = false
var rope_velocity: Vector2 = Vector2.ZERO
var rope_shoot_progress: float = 0.0
var rope_target_pos: Vector2 = Vector2.ZERO
var rope_start_pos: Vector2 = Vector2.ZERO
var target_swing_point: Node2D = null
var dynamic_swing_anchor: Node2D = null
var nearby_ropes: Array = []
var is_grapple_valid: bool = false

# --- Verlet Rope Physics ---
var rope_particles: PackedVector2Array = PackedVector2Array()
var rope_old_particles: PackedVector2Array = PackedVector2Array()
var rope_segment_count: int = 20

# --- Rope Appearance ---
@export var rope_color: Color = Color.WHITE
@export var rope_width: float = 0.9
@export var rope_flexibility: float = 2.0
@export var rope_retract_speed: float = 200.0
@export var rope_success_retract_speed: float = 3000.0
@export var rope_stiffness: int = 100
@export var rope_shoot_duration: float = 0.15 # Time it takes for the rope to reach the target
@export var anchor_texture: Texture2D = preload("res://aseet/ui/dot_small.png")
@export var anchor_scale: float = 0.7

# --- Rolling Animation ---
var is_rolling: bool = false
@export var max_spin_count: int = 1
var current_spin_angle: float = 0.0

# --- Camera Shake ---
@export var rope_grab_shake_intensity: float = 2.0
@export var rope_grab_shake_duration: float = 0.3
@export var rope_grab_shake_punch: float = 1.5
@export var rope_grab_shake_frequency: float = 12.0

var camera_shake_timer: float = 0.0
var rope_grab_direction: Vector2 = Vector2.ZERO

# --- Visual Effects & UI ---
@export var custom_cursor_enabled: bool = true
@export var cursor_texture: Texture2D = preload("res://aseet/ui/cursor.png")
@export var cursor_scale: float = 1.0
@export var grab_effect_scale: float = 5.0
@export var grab_effect_color: Color = Color.WHITE
@export var grab_effect_duration: float = 0.2

var show_grab_effect: bool = false
var grab_effect_timer: float = 0.0
var grab_effect_position: Vector2 = Vector2.ZERO
var was_mouse_pressed: bool = false

var _is_cursor_set: bool = false
var _cached_cursor_texture: Texture2D = null
var _cached_invalid_cursor_texture: Texture2D = null
var _last_cursor_state: bool = true

func _ready() -> void:
	animation_sprite_2d.animation_finished.connect(_on_anim_finished)

func _physics_process(delta: float) -> void:
	# Input Parsing
	var is_mouse_pressed: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var mouse_just_pressed: bool = is_mouse_pressed and not was_mouse_pressed
	was_mouse_pressed = is_mouse_pressed
	var direction := Input.get_axis("left", "right")

	# General Systems Updates
	_handle_camera_shake(delta)
	_update_nearby_ropes()
	_update_mouse_cursor()
	_handle_grab_effect(delta)
	_handle_indicators()
	
	var target_slack = 0.0
	if is_swinging and current_swing_point != null:
		var distance = global_position.distance_to(current_swing_point.global_position)
		if distance < swing_radius - 5.0:
			target_slack = (swing_radius - distance) / swing_radius
			
	visual_rope_slack = lerp(visual_rope_slack, target_slack, 10.0 * delta)
	
	queue_redraw()

	# State Machines
	if is_shooting_rope:
		_handle_rope_shooting(delta, mouse_just_pressed)
	elif is_retracting_rope:
		_handle_rope_retracting(delta)

	if is_swinging:
		_handle_swing_physics(delta, direction, mouse_just_pressed)
	else:
		_handle_normal_physics(delta, direction, mouse_just_pressed)

	move_and_slide()
	
	if is_swinging:
		_update_speed_meter()
		
	_update_verlet_rope(delta)

func _update_verlet_rope(delta: float) -> void:
	var is_active = is_swinging or is_shooting_rope or is_retracting_rope
	
	if not is_active:
		rope_particles.clear()
		rope_old_particles.clear()
		return
		
	var start_pos = global_position
	var end_pos = global_position
	var target_length = 10.0
	
	if is_swinging and is_instance_valid(current_swing_point):
		end_pos = current_swing_point.global_position
		target_length = swing_radius
	elif (is_shooting_rope or is_retracting_rope) and is_instance_valid(dynamic_swing_anchor):
		end_pos = dynamic_swing_anchor.global_position
		if is_shooting_rope:
			target_length = start_pos.distance_to(end_pos)
		else:
			target_length = start_pos.distance_to(end_pos) * 1.1 + 20.0
	else:
		return
		
	if rope_particles.size() != rope_segment_count:
		rope_particles.resize(rope_segment_count)
		rope_old_particles.resize(rope_segment_count)
		for i in range(rope_segment_count):
			var pos = start_pos.lerp(end_pos, float(i) / (rope_segment_count - 1))
			rope_particles[i] = pos
			rope_old_particles[i] = pos
			
	var space_state = get_world_2d().direct_space_state
	var gravity = get_gravity() * 1.0
	var segment_len = target_length / (rope_segment_count - 1)
	
	# Simulate physics
	for i in range(1, rope_segment_count - 1):
		var current = rope_particles[i]
		var old = rope_old_particles[i]
		var vel = (current - old) * 0.95
		
		# Only apply gravity if there is slack
		var is_slack = target_length > start_pos.distance_to(end_pos) + 2.0
		var next = current + vel
		if is_slack:
			next += gravity * delta * delta
		
		var query = PhysicsRayQueryParameters2D.create(current, next, 1)
		query.exclude = [self]
		var result = space_state.intersect_ray(query)
		
		rope_old_particles[i] = current
		if result:
			rope_particles[i] = result.position + result.normal * 1.0
		else:
			rope_particles[i] = next
			
	rope_particles[0] = start_pos
	rope_particles[rope_segment_count - 1] = end_pos
	
	# Satisfy constraints
	for iteration in range(rope_stiffness):
		for i in range(rope_segment_count - 1):
			var p1 = rope_particles[i]
			var p2 = rope_particles[i + 1]
			var dist = p1.distance_to(p2)
			
			if dist > 0:
				var error = dist - segment_len
				var dir = (p2 - p1) / dist
				var correction = dir * error * 0.5
				
				if i != 0:
					rope_particles[i] += correction
				if i + 1 != rope_segment_count - 1:
					rope_particles[i + 1] -= correction
					
	# Force endpoints again
	rope_particles[0] = start_pos
	rope_particles[rope_segment_count - 1] = end_pos

func _handle_normal_physics(delta: float, direction: float, mouse_just_pressed: bool) -> void:
	_hide_speed_meter()

	# Gravity and Floor Reset
	if not is_on_floor():
		velocity += get_gravity() * delta
		was_in_air = true
	else:
		jumpuse = 0
		air_jump_available = false
		is_rolling = false
		animation_sprite_2d.rotation = 0.0

	# Grabbing/Shooting Inputs
	if Input.is_action_just_pressed("grab"):
		_try_grab_swing_point()
	if mouse_just_pressed:
		_try_shoot_grapple()

	# Jumping
	if Input.is_action_just_pressed("jump"):
		if jumpuse < jumpmax:
			_perform_jump()
			jumpuse += 1
		elif air_jump_available:
			_perform_jump()
			air_jump_available = false

	# Horizontal Movement
	_apply_movement(delta, direction)

	# Update Animations
	_update_normal_animations(delta, direction)


func _handle_swing_physics(delta: float, direction: float, mouse_just_pressed: bool) -> void:
	if current_swing_point == null:
		_release_swing()
		return

	# Damping & Gravity
	var drag: float = swing_ground_friction if is_on_floor() else (0.3 + swing_radius * swing_length_damping)
	if not is_on_floor() and swing_radius < short_rope_threshold:
		var short_factor: float = 1.0 - (swing_radius / short_rope_threshold)
		drag += short_factor * short_rope_damping

	velocity *= max(0.0, 1.0 - drag * delta)
	velocity += get_gravity() * delta

	# Pumping Swing
	if direction != 0 and global_position.y > current_swing_point.global_position.y:
		var dir_to_anchor = (current_swing_point.global_position - global_position).normalized()
		var tangent = Vector2(dir_to_anchor.y, -dir_to_anchor.x)
		if tangent.x * direction < 0:
			tangent = -tangent
		velocity += tangent * (swing_acceleration * 150.0) * delta

	# Smooth Grapple Pull
	if grapple_pull_timer > 0.0:
		grapple_pull_timer -= delta
		var pull_dir = (current_swing_point.global_position - global_position).normalized()
		velocity += pull_dir * grapple_pull_speed * delta
		
		# Smoothly shorten the rope over the pull duration
		if swing_radius > target_swing_radius:
			if grapple_pull_duration > 0.0:
				var shorten_speed = grab_pull_range / grapple_pull_duration
				swing_radius = max(target_swing_radius, swing_radius - shorten_speed * delta)
			else:
				swing_radius = target_swing_radius

	# Maximum Swing Speed
	var max_speed: float = swing_max_speed * 60.0
	if velocity.length() > max_speed:
		velocity = velocity.normalized() * max_speed

	# Distance Constraint (Rope Length limit)
	var direction_to_anchor: Vector2 = current_swing_point.global_position - global_position
	var distance: float = direction_to_anchor.length()

	if grapple_auto_retract and grapple_pull_timer > 0.0 and distance < swing_radius:
		swing_radius = max(5.0, distance)

	if distance >= swing_radius:
		var normal: Vector2 = direction_to_anchor.normalized()
		global_position = current_swing_point.global_position - normal * swing_radius
		
		# Eliminate outward velocity to snap into an arc
		var outward_vel: float = -velocity.dot(normal)
		if outward_vel > 0:
			velocity += normal * outward_vel

	# Release Swing
	if Input.is_action_just_pressed("grab") or mouse_just_pressed:
		_release_swing()
		return

	# Rope Climbing
	if Input.is_action_pressed("jump") or Input.is_action_pressed("ui_up"):
		swing_radius = max(5.0, swing_radius - rope_climb_speed * delta)
		if swing_radius <= 5.0:
			velocity.y = edge_jump_velocity
			_release_swing()
			return

	# Rope Sliding Down
	if Input.is_action_pressed("ui_down") or Input.is_action_pressed("down"):
		if swing_radius < max_rope_length:
			swing_radius = min(max_rope_length, swing_radius + rope_climb_speed * delta)

	queue_redraw()

	# Animation & Direction
	if abs(velocity.x) > 10.0:
		animation_sprite_2d.flip_h = velocity.x < 0

	if velocity.y < 0:
		animation_sprite_2d.play("jump")
	else:
		animation_sprite_2d.play("mid air")

func _apply_movement(delta: float, direction: float) -> void:
	if direction != 0:
		animation_sprite_2d.flip_h = direction < 0

		if is_on_floor():
			# Slide if moving too fast, else walk normally
			if abs(velocity.x) > SPEED and sign(velocity.x) == sign(direction):
				velocity.x = move_toward(velocity.x, direction * SPEED, ground_slide_friction * delta)
			elif abs(velocity.x) > SPEED:
				# Hard brake
				velocity.x = move_toward(velocity.x, direction * SPEED, ground_slide_friction * 2.0 * delta)
			else:
				velocity.x = direction * SPEED
		else:
			# Air steering
			if (direction > 0 and velocity.x < SPEED) or (direction < 0 and velocity.x > -SPEED):
				velocity.x = move_toward(velocity.x, direction * SPEED, 1000.0 * delta)
	else:
		if is_on_floor():
			var friction = ground_slide_friction * delta if abs(velocity.x) > SPEED else SPEED
			velocity.x = move_toward(velocity.x, 0.0, friction)
		else:
			velocity.x = move_toward(velocity.x, 0.0, 100.0 * delta)

func _perform_jump() -> void:
	animation_sprite_2d.play("jump")
	velocity.y = JUMP_VELOCITY

func _update_normal_animations(delta: float, direction: float) -> void:
	if not is_on_floor():
		if velocity.y < 0:
			animation_sprite_2d.play("jump")
		else:
			animation_sprite_2d.play("mid air")

		# Mid-air rolling
		if is_rolling:
			var spin_dir = sign(velocity.x)
			if spin_dir == 0:
				spin_dir = -1.0 if animation_sprite_2d.flip_h else 1.0

			var max_angle: float = max_spin_count * TAU
			if current_spin_angle < max_angle:
				var step: float = 18.0 * delta
				if current_spin_angle + step > max_angle:
					step = max_angle - current_spin_angle
				current_spin_angle += step
				animation_sprite_2d.rotation = spin_dir * current_spin_angle
	else:
		if direction != 0:
			animation_sprite_2d.play("run")
		else:
			animation_sprite_2d.play("idle")

func _on_anim_finished() -> void:
	if animation_sprite_2d.animation == "jump":
		animation_sprite_2d.play("idle")

func _try_grab_swing_point() -> bool:
	if is_swinging or is_shooting_rope:
		return false

	if is_retracting_rope:
		is_retracting_rope = false

	if nearby_ropes.size() > 0:
		var swing_point = nearby_ropes[0]
		is_shooting_rope = true
		target_swing_point = swing_point
		rope_target_pos = swing_point.global_position
		rope_start_pos = global_position
		rope_shoot_progress = 0.0
		is_grapple_valid = true
		
		if is_instance_valid(dynamic_swing_anchor):
			dynamic_swing_anchor.queue_free()
		dynamic_swing_anchor = Node2D.new()
		dynamic_swing_anchor.global_position = global_position
		get_tree().current_scene.add_child(dynamic_swing_anchor)
		
		return true
		
	return false

func _try_shoot_grapple() -> bool:
	if is_swinging or is_shooting_rope:
		return false
		
	if is_retracting_rope:
		is_retracting_rope = false

	var space_state = get_world_2d().direct_space_state
	var mouse_pos = get_global_mouse_position()
	var direction = (mouse_pos - global_position).normalized()
	var dist_to_mouse = global_position.distance_to(mouse_pos)

	var query = PhysicsRayQueryParameters2D.create(global_position, global_position + direction * max_rope_length, 1)
	query.exclude = [self]

	var result = space_state.intersect_ray(query)
	var anchor_pos: Vector2

	if dist_to_mouse <= max_rope_length:
		is_grapple_valid = true
		if result and global_position.distance_to(result.position) <= dist_to_mouse:
			anchor_pos = result.position
		else:
			anchor_pos = mouse_pos
	else:
		if result and global_position.distance_to(result.position) <= max_rope_length:
			is_grapple_valid = true
			anchor_pos = result.position
		else:
			is_grapple_valid = false
			if result:
				anchor_pos = global_position + direction * min(global_position.distance_to(result.position), max_rope_length)
			else:
				anchor_pos = global_position + direction * max_rope_length

	is_shooting_rope = true

	if is_instance_valid(dynamic_swing_anchor):
		dynamic_swing_anchor.queue_free()

	dynamic_swing_anchor = Node2D.new()
	dynamic_swing_anchor.global_position = global_position
	get_tree().current_scene.add_child(dynamic_swing_anchor)

	target_swing_point = dynamic_swing_anchor
	rope_target_pos = anchor_pos
	rope_start_pos = global_position
	rope_shoot_progress = 0.0
	
	return true

func _handle_rope_shooting(delta: float, mouse_just_pressed: bool) -> void:
	if rope_shoot_duration > 0.0:
		rope_shoot_progress += delta / rope_shoot_duration 
	else:
		rope_shoot_progress = 1.0
	
	# Calculate real physics trajectory from player to target
	if is_instance_valid(dynamic_swing_anchor):
		var start_pos = rope_start_pos
		var end_pos = rope_target_pos
		var t = min(rope_shoot_progress, 1.0) * rope_shoot_duration
		var T = max(0.001, rope_shoot_duration)
		
		# Standard straight-line grappling hook trajectory
		var displacement = end_pos - start_pos
		var current_t = t / T
		
		# Current position at time t
		dynamic_swing_anchor.global_position = start_pos.lerp(end_pos, current_t)
		
		# Current velocity
		rope_velocity = displacement / T
	
	queue_redraw()

	if Input.is_action_just_pressed("jump") or (mouse_just_pressed and rope_shoot_progress > 0.05):
		# Cancel shoot mid-air, start retracting from current visual position
		is_shooting_rope = false
		is_retracting_rope = true
		is_retracting_from_success = false
		
		# Kill outward velocity because it hit the end of the rope!
		if is_instance_valid(dynamic_swing_anchor):
			var dir_to_anchor = (dynamic_swing_anchor.global_position - global_position).normalized()
			var outward_speed = rope_velocity.dot(dir_to_anchor)
			if outward_speed > 0:
				rope_velocity -= dir_to_anchor * outward_speed
				
		queue_redraw()
	elif rope_shoot_progress >= 1.0:
		is_shooting_rope = false
		
		if is_grapple_valid:
			# Snap exactly to final destination if successful
			if is_instance_valid(dynamic_swing_anchor):
				dynamic_swing_anchor.global_position = rope_target_pos
				
			# Connect rope
			_start_swing(target_swing_point)
	
			if is_instance_valid(target_swing_point):
				grab_effect_position = target_swing_point.global_position
				grab_effect_timer = grab_effect_duration
				show_grab_effect = true
		else:
			# Start Retracting if shot into thin air (preserve velocity for smooth physical arc!)
			is_retracting_rope = true
			is_retracting_from_success = false
			
			# Kill outward velocity because it hit the end of the rope limit!
			if is_instance_valid(dynamic_swing_anchor):
				var dir_to_anchor = (dynamic_swing_anchor.global_position - global_position).normalized()
				var outward_speed = rope_velocity.dot(dir_to_anchor)
				if outward_speed > 0:
					rope_velocity -= dir_to_anchor * outward_speed
					
			queue_redraw()

func _handle_rope_retracting(delta: float) -> void:
	if not is_instance_valid(dynamic_swing_anchor):
		is_retracting_rope = false
		target_swing_point = null
		return

	# Apply gravity to the anchor (so it falls smoothly)
	var gravity = get_gravity()
	rope_velocity += gravity * delta * 1.5 
	
	# Pull towards player
	var dir_to_player = global_position - dynamic_swing_anchor.global_position
	var dist = dir_to_player.length()
	
	# Ensure the pull force is significantly stronger than gravity so it ALWAYS comes back
	var base_retract_speed = rope_success_retract_speed if is_retracting_from_success else rope_retract_speed
	var pull_force = max(base_retract_speed * 15.0, gravity.length() * 3.0)
	rope_velocity += dir_to_player.normalized() * pull_force * delta
	
	# Add friction/drag to smooth the retraction
	rope_velocity *= max(0.0, 1.0 - 4.0 * delta)
	
	# Check for ground collision while falling/retracting
	var space_state = get_world_2d().direct_space_state
	var current_pos = dynamic_swing_anchor.global_position
	var next_pos = current_pos + rope_velocity * delta
	
	var query = PhysicsRayQueryParameters2D.create(current_pos, next_pos, 1)
	query.exclude = [self]
	var result = space_state.intersect_ray(query)
	
	if result:
		# Hit the ground! Stop falling, just drag along the ground towards the player
		dynamic_swing_anchor.global_position = result.position
		# Remove velocity going into the ground (bounce or slide)
		var normal = result.normal
		var penetration = rope_velocity.dot(normal)
		if penetration < 0:
			rope_velocity -= normal * penetration
			
			# Add ground friction to the anchor
			rope_velocity *= max(0.0, 1.0 - 15.0 * delta)
	else:
		dynamic_swing_anchor.global_position = next_pos
	
	# Destroy if it gets close enough to the player
	if dist < 40.0 or (rope_velocity.length() * delta > dist):
		is_retracting_rope = false
		dynamic_swing_anchor.queue_free()
		dynamic_swing_anchor = null
		target_swing_point = null

	queue_redraw()

func _start_swing(swing_point: Node2D) -> void:
	is_swinging = true
	is_rolling = false
	animation_sprite_2d.rotation = 0.0
	current_swing_point = swing_point
	
	var initial_distance = global_position.distance_to(swing_point.global_position)
	target_swing_radius = max(5.0, initial_distance - grab_pull_range)
	
	if grapple_pull_duration > 0.0:
		swing_radius = initial_distance
		grapple_pull_timer = grapple_pull_duration
	else:
		swing_radius = target_swing_radius
		grapple_pull_timer = 0.0
	camera_shake_timer = rope_grab_shake_duration

func _release_swing() -> void:
	if not is_swinging:
		return

	is_swinging = false
	is_rolling = true
	current_spin_angle = 0.0

	# Start retracting visually from the point we just released
	is_retracting_rope = true
	is_retracting_from_success = true
	rope_velocity = Vector2.ZERO
	
	if not is_instance_valid(dynamic_swing_anchor):
		dynamic_swing_anchor = Node2D.new()
		get_tree().current_scene.add_child(dynamic_swing_anchor)
		
	if is_instance_valid(current_swing_point):
		dynamic_swing_anchor.global_position = current_swing_point.global_position
		
	current_swing_point = null

	queue_redraw()

	jumpuse = jumpmax
	air_jump_available = true

func _update_nearby_ropes() -> void:
	nearby_ropes.clear()
	if not is_swinging and not is_shooting_rope:
		var swing_points = get_tree().get_nodes_in_group("swing_points")
		var max_dist_sq = auto_grab_range * auto_grab_range
		
		# Find the closest valid swing point within the grab pull range
		var closest_point = null
		var closest_dist_sq = max_dist_sq + 1.0
		
		for swing_point: Area2D in swing_points:
			if is_instance_valid(swing_point):
				var dist_sq = swing_point.global_position.distance_squared_to(global_position)
				# Distance check prevents grabbing ropes beyond auto_grab_range
				if dist_sq <= max_dist_sq and dist_sq < closest_dist_sq:
					closest_dist_sq = dist_sq
					closest_point = swing_point
					
		if closest_point != null:
			nearby_ropes.append(closest_point)

func _draw() -> void:
	if rope_particles.size() >= 2:
		var local_points = PackedVector2Array()
		for p in rope_particles:
			local_points.append(p - global_position)
		draw_polyline(local_points, rope_color, rope_width)
		
		if anchor_texture:
			var end_point = local_points[local_points.size() - 1]
			var angle = 0.0
			
			if is_shooting_rope and rope_velocity != Vector2.ZERO:
				angle = rope_velocity.angle() + PI/2.0
			elif is_retracting_rope and rope_velocity != Vector2.ZERO:
				angle = rope_velocity.angle() + PI/2.0
			elif is_swinging and current_swing_point != null:
				angle = (current_swing_point.global_position - global_position).angle() + PI/2.0
			else:
				var dir = end_point - local_points[local_points.size() - 2]
				if dir != Vector2.ZERO:
					angle = dir.angle() + PI/2.0
					
			draw_set_transform(end_point, angle, Vector2(anchor_scale, anchor_scale))
			draw_texture(anchor_texture, -anchor_texture.get_size() / 2.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if show_grab_effect and grab_effect_timer > 0.0:
		var progress = 1.0 - (grab_effect_timer / grab_effect_duration)
		var effect_pos = grab_effect_position - global_position
		var effect_scale = grab_effect_scale * (1.0 + progress * 2.0)
		var effect_alpha = grab_effect_color.a * (1.0 - progress)
		
		var effect_color = grab_effect_color
		effect_color.a = effect_alpha
		draw_circle(effect_pos, effect_scale, effect_color)

		var outline_color = grab_effect_color
		outline_color.a = effect_alpha * 2.0
		draw_arc(effect_pos, effect_scale, 0, TAU, 32, outline_color, 2.0)

func _handle_grab_effect(delta: float) -> void:
	if show_grab_effect:
		grab_effect_timer -= delta
		if grab_effect_timer <= 0.0:
			show_grab_effect = false
		queue_redraw()

func _handle_camera_shake(delta: float) -> void:
	if camera_shake_timer > 0.0:
		camera_shake_timer -= delta

		var shake_progress: float = camera_shake_timer / rope_grab_shake_duration
		var punch_power: float = shake_progress * rope_grab_shake_punch

		var time_elapsed: float = rope_grab_shake_duration - camera_shake_timer
		var oscillation: float = sin(time_elapsed * rope_grab_shake_frequency * PI * 2.0)
		var base_shake: float = shake_progress * rope_grab_shake_intensity

		var shake_offset: Vector2 = rope_grab_direction * (punch_power + oscillation * base_shake * 0.5)
		var perpendicular: Vector2 = Vector2(-rope_grab_direction.y, rope_grab_direction.x)
		shake_offset += perpendicular * (oscillation * base_shake * 0.3)

		camera_2d.offset = shake_offset
	else:
		camera_2d.offset = Vector2.ZERO

func _handle_indicators() -> void:
	var label = get_node_or_null("GrabIndicatorLabel")
	if label:
		if nearby_ropes.size() > 0 and not is_swinging:
			label.visible = true
			var time = Time.get_ticks_msec() / 1000.0
			label.position.y = -40.0 + sin(time * 6.0) * 3.0
		else:
			label.visible = false

func _update_speed_meter() -> void:
	var label = camera_2d.get_node_or_null("SpeedMeterLabel")
	if not label:
		return

	label.visible = true
	
	var rope_label = camera_2d.get_node_or_null("RopeLengthLabel")

	var velocity_magnitude: float = get_real_velocity().length()
	var speed_ms: float = (velocity_magnitude / 16.0) * 0.2
	
	if velocity_magnitude < 5.0:
		speed_ms = 0.0
		
	label.text = "%.2f m/s" % speed_ms
	
	if is_swinging:
		if rope_label:
			rope_label.visible = true
			var rope_length_m = (swing_radius / 16.0) * 0.2
			rope_label.text = "ROPE: %.1f m" % rope_length_m
	else:
		if rope_label:
			rope_label.visible = false

func _hide_speed_meter() -> void:
	var label = camera_2d.get_node_or_null("SpeedMeterLabel")
	if label:
		label.visible = false
	var rope_label = camera_2d.get_node_or_null("RopeLengthLabel")
	if rope_label:
		rope_label.visible = false

func _update_mouse_cursor() -> void:
	if not custom_cursor_enabled or cursor_texture == null:
		if _is_cursor_set:
			Input.set_custom_mouse_cursor(null)
			_is_cursor_set = false
		return

	# Determine if valid aim
	var is_valid_aim: bool = true
	if not is_swinging and not is_shooting_rope:
		var mouse_pos = get_global_mouse_position()
		var dist_to_mouse = global_position.distance_to(mouse_pos)
		
		if dist_to_mouse > max_rope_length:
			var direction = (mouse_pos - global_position).normalized()
			var query = PhysicsRayQueryParameters2D.create(global_position, global_position + direction * max_rope_length, 1)
			query.exclude = [self]
			var space_state = get_world_2d().direct_space_state
			var result = space_state.intersect_ray(query)
			
			if not result or global_position.distance_to(result.position) > max_rope_length:
				is_valid_aim = false

	if not _is_cursor_set or _last_cursor_state != is_valid_aim:
		if _cached_cursor_texture == null:
			var img: Image = cursor_texture.get_image()
			if cursor_scale != 1.0 and cursor_scale > 0.0:
				var new_size: Vector2 = Vector2(img.get_size()) * cursor_scale
				img.resize(int(new_size.x), int(new_size.y), Image.INTERPOLATE_NEAREST)
			_cached_cursor_texture = ImageTexture.create_from_image(img)
			
			var img_invalid: Image = img.duplicate()
			for y in range(img_invalid.get_height()):
				for x in range(img_invalid.get_width()):
					var c = img_invalid.get_pixel(x, y)
					c.g = 0.0
					c.b = 0.0
					img_invalid.set_pixel(x, y, c)
			_cached_invalid_cursor_texture = ImageTexture.create_from_image(img_invalid)
				
		var tex = _cached_cursor_texture if is_valid_aim else _cached_invalid_cursor_texture
		var hotspot: Vector2 = tex.get_size() / 2
		Input.set_custom_mouse_cursor(tex, Input.CURSOR_ARROW, hotspot)
		_is_cursor_set = true
		_last_cursor_state = is_valid_aim
