extends Node2D

const PLAYER_IDLE_TEX := preload("res://Sprite-0003.png")
const PLAYER_HYPE_TEX := preload("res://Sprite-00003.png")
const TARGET_TEX := preload("res://Sprite-0005.png")
const HAZARD_TEX := preload("res://Sprite-0004.png")

@export var player_scale: Vector2 = Vector2(0.3, 0.3)
@export var base_item_scale: float = 0.16
@export var player_hit_width: float = 90.0
@export var player_hit_height: float = 80.0

@onready var bg_music: AudioStreamPlayer = $BGMusic
@onready var cam: Camera2D = $Camera2D
@onready var player: Node2D = $Player
@onready var player_sprite: Sprite2D = $Player/Sprite2D
@onready var spawner_container: Node2D = $SpawnerContainer
@onready var dial_knob: Control = get_node_or_null("HUD/Dial/DialBase/DialKnob")
@onready var dial_label: Label = $HUD/DialLabel
@onready var score_label: Label = $HUD/ScoreLabel
@onready var lives_label: Label = $HUD/LivesLabel
@onready var status_label: Label = $HUD/StatusLabel
@onready var game_over_overlay: Control = get_node_or_null("HUD/GameOverLabel")
@onready var go_title_label: Label = get_node_or_null("HUD/GameOverLabel/GameOverTitle")
@onready var go_stats_label: Label = get_node_or_null("HUD/GameOverLabel/StatsLabel")
@onready var go_retry_label: Label = get_node_or_null("HUD/GameOverLabel/RetryPromptLabel")

var dial_level: int = 1
var dial_timer: float = 0.0
var dial_step_time: float = 6.0

var spawn_timer: float = 0.0
var score: int = 0
var lives: int = 3
var is_game_over: bool = false
var shake_strength: float = 0.0

# at each entry: { "sprite": Sprite2D, "is_hazard": bool, "speed": float, "radius": float }
var falling_items: Array[Dictionary] = []


func _ready() -> void:
	if dial_knob:
		dial_knob.pivot_offset = dial_knob.size * 0.5
	randomize()
	cam.position = Vector2(640, 360)
	spawner_container.position = Vector2.ZERO
	player.position = Vector2(640.0, 620.0)

	if player_sprite:
		player_sprite.texture = PLAYER_IDLE_TEX
		player_sprite.scale = player_scale

	if game_over_overlay:
		game_over_overlay.visible = false

	_update_dial_visuals()
	_update_hud()


func _process(delta: float) -> void:
	if is_game_over:
		if Input.is_key_pressed(KEY_R):
			get_tree().reload_current_scene()
		return

	# crrank the dial from 1 -> 11
	if dial_level < 11:
		dial_timer += delta
		if dial_timer >= dial_step_time:
			dial_timer = 0.0
			dial_level += 1
			shake_strength = 12.0 + (dial_level * 1.5)
			_update_dial_visuals()
			_update_hud()

	# player movement which inverts at dial 9++
	var move_dir := Input.get_axis("ui_left", "ui_right")
	if Input.is_key_pressed(KEY_A):
		move_dir -= 1.0
	if Input.is_key_pressed(KEY_D):
		move_dir += 1.0
	move_dir = clampf(move_dir, -1.0, 1.0)

	if dial_level >= 9:
		move_dir *= -1.0

	var player_speed := 650.0 + (dial_level * 35.0)
	player.position.x = clampf(player.position.x + move_dir * player_speed * delta, 70.0, 1210.0)

	# spawning lightning targets & bomb hazards
	var spawn_interval := lerpf(0.85, 0.22, float(dial_level - 1) / 10.0)
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = spawn_interval
		_spawn_item()

	# move falling sprites & checking collisions
	var player_rect := Rect2(
		player.position.x - player_hit_width * 0.5,
		player.position.y - player_hit_height * 0.5,
		player_hit_width,
		player_hit_height
	)

	for i in range(falling_items.size() - 1, -1, -1):
		var item: Dictionary = falling_items[i]
		var spr: Sprite2D = item["sprite"]
		spr.position.y += item["speed"] * delta

		var r: float = item["radius"]
		var item_rect := Rect2(spr.position.x - r, spr.position.y - r, r * 2.0, r * 2.0)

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
			spr.queue_free()
			falling_items.remove_at(i)
		elif spr.position.y > 780.0:
			spr.queue_free()
			falling_items.remove_at(i)

	# cam shake!!
	var base_shake := float(max(0, dial_level - 6)) * 0.8
	var total_shake := maxf(shake_strength, base_shake)
	if total_shake > 0.1:
		cam.offset = Vector2(randf_range(-total_shake, total_shake), randf_range(-total_shake, total_shake))
		shake_strength = lerpf(shake_strength, 0.0, delta * 10.0)
	else:
		cam.offset = Vector2.ZERO


func _spawn_item() -> void:
	var is_hazard := randf() < lerpf(0.30, 0.58, float(dial_level - 1) / 10.0)
	var spr := Sprite2D.new()
	spr.texture = HAZARD_TEX if is_hazard else TARGET_TEX

	var s: float = base_item_scale + (dial_level - 1) * 0.008
	spr.scale = Vector2(s, s)
	spr.position = Vector2(randf_range(60.0, 1220.0), -50.0)
	spawner_container.add_child(spr)

	var fall_speed := randf_range(280.0, 380.0) + (dial_level * 48.0)
	falling_items.append({
		"sprite": spr,
		"is_hazard": is_hazard,
		"speed": fall_speed,
		"radius": 24.0 + dial_level * 1.2
	})


func _update_dial_visuals() -> void:
	# to rotate knob smoothly across a ~240-degree arc from Dial 1 -> 11
	if dial_knob:
		var t := float(dial_level - 1) / 10.0
		dial_knob.rotation_degrees = lerpf(-120.0, 120.0, t)

	# swaping player pose when controls invert at Dial 9+
	if player_sprite:
		player_sprite.texture = PLAYER_HYPE_TEX if dial_level >= 9 else PLAYER_IDLE_TEX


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
		status_label.text = "Catch Lightning | Dodge Bombs"
		dial_label.modulate = Color.WHITE


func _trigger_game_over() -> void:
	is_game_over = true
	cam.offset = Vector2.ZERO
	if bg_music and bg_music.playing:
		bg_music.stop()
	if go_title_label:
		go_title_label.text = "CRANKED OUT!"
	if go_stats_label:
		go_stats_label.text = "SCORE: %d   |   DIAL: %d / 11" % [score, dial_level]
	if go_retry_label:
		go_retry_label.text = "PRESS [R] TO RETRY"
	if game_over_overlay:
		game_over_overlay.visible = true
