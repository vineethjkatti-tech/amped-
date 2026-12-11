extends Node2D

@onready var cam: Camera2D = $Camera2D
@onready var player: ColorRect = $Player
@onready var spawner_container: Node2D = $SpawnerContainer
@onready var dial_label: Label = $HUD/DialLabel
@onready var score_label: Label = $HUD/ScoreLabel
@onready var lives_label: Label = $HUD/LivesLabel
@onready var status_label: Label = $HUD/StatusLabel
@onready var game_over_label: Label = $HUD/GameOverLabel

var dial_level: int = 1          # 1 to 11
var dial_timer: float = 0.0
var dial_step_time: float = 6.0  # Ticks up every 6 seconds

var spawn_timer: float = 0.0
var score: int = 0
var lives: int = 3
var is_game_over: bool = false
var shake_strength: float = 0.0

var falling_items: Array[Dictionary] = [] # { "node": ColorRect, "is_hazard": bool, "speed": float }


func _ready() -> void:
	randomize()
	cam.position = Vector2(640, 360)
	game_over_label.visible = false
	_update_hud()


func _process(delta: float) -> void:
	if is_game_over:
		if Input.is_key_pressed(KEY_R):
			get_tree().reload_current_scene()
		return

	# 1. Crank the dial from 1 -> 11
	if dial_level < 11:
		dial_timer += delta
		if dial_timer >= dial_step_time:
			dial_timer = 0.0
			dial_level += 1
			shake_strength = 12.0 + (dial_level * 1.5)
			_update_hud()

	# 2. Player movement (inverts at Dial 9+!)
	var move_dir := Input.get_axis("ui_left", "ui_right")
	if Input.is_key_pressed(KEY_A):
		move_dir -= 1.0
	if Input.is_key_pressed(KEY_D):
		move_dir += 1.0
	move_dir = clampf(move_dir, -1.0, 1.0)

	if dial_level >= 9:
		move_dir *= -1.0 # Chaos twist: inverted controls!

	var player_speed := 650.0 + (dial_level * 35.0)
	player.position.x = clampf(player.position.x + move_dir * player_speed * delta, 20.0, 1260.0 - player.size.x)

	# 3. Spawn targets (Gold) & hazards (Red) faster as dial rises
	var spawn_interval := lerpf(0.85, 0.22, float(dial_level - 1) / 10.0)
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = spawn_interval
		_spawn_item()

	# 4. Move falling items & check collisions
	var player_rect := Rect2(player.position, player.size)
	for i in range(falling_items.size() - 1, -1, -1):
		var item: Dictionary = falling_items[i]
		var box: ColorRect = item["node"]
		box.position.y += item["speed"] * delta

		var item_rect := Rect2(box.position, box.size)
		if player_rect.intersects(item_rect):
			if item["is_hazard"]:
				lives -= 1
				shake_strength = 22.0
				if lives <= 0:
					_trigger_game_over()
			else:
				score += 10 * dial_level
				shake_strength = 6.0
			_update_hud()
			box.queue_free()
			falling_items.remove_at(i)
		elif box.position.y > 760.0:
			box.queue_free()
			falling_items.remove_at(i)

	# 5. Camera shake (gets crazier at higher dial levels)
	var base_shake := float(max(0, dial_level - 6)) * 0.8
	var total_shake := maxf(shake_strength, base_shake)
	if total_shake > 0.1:
		cam.offset = Vector2(randf_range(-total_shake, total_shake), randf_range(-total_shake, total_shake))
		shake_strength = lerpf(shake_strength, 0.0, delta * 10.0)
	else:
		cam.offset = Vector2.ZERO


func _spawn_item() -> void:
	var is_hazard := randf() < lerpf(0.30, 0.58, float(dial_level - 1) / 10.0)
	var box := ColorRect.new()
	var item_size := 34.0 + (dial_level * 1.5)
	box.size = Vector2(item_size, item_size)
	box.position = Vector2(randf_range(40.0, 1240.0 - item_size), -40.0)
	box.color = Color("#ff3b5c") if is_hazard else Color("#ffbe0b") # Red hazard vs Gold target
	spawner_container.add_child(box)

	var fall_speed := randf_range(280.0, 380.0) + (dial_level * 48.0)
	falling_items.append({
		"node": box,
		"is_hazard": is_hazard,
		"speed": fall_speed
	})


func _update_hud() -> void:
	dial_label.text = "DIAL: %d / 11" % dial_level
	score_label.text = "SCORE: %d" % score
	lives_label.text = "LIVES: %d" % maxi(lives, 0)

	if dial_level >= 11:
		status_label.text = "CRANKED OUT!! CONTROLS INVERTED!"
		dial_label.modulate = Color("#ff3b5c")
	elif dial_level >= 9:
		status_label.text = "WARNING: CONTROLS INVERTED!"
		dial_label.modulate = Color("#ffbe0b")
	elif dial_level >= 6:
		status_label.text = "TURNING UP THE HEAT!"
		dial_label.modulate = Color.WHITE
	else:
		status_label.text = "Catch Gold | Dodge Red"
		dial_label.modulate = Color.WHITE


func _trigger_game_over() -> void:
	is_game_over = true
	cam.offset = Vector2.ZERO
	game_over_label.text = "CRANKED OUT!\nFinal Score: %d\nPress [R] to Retry" % score
	game_over_label.visible = true
