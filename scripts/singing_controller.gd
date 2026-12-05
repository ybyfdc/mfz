extends Node3D
## Local, push-to-talk singing prototype. No recording file or network transport.
const TARGET_SECONDS: float = 4.0
const REWARD: int = 2
const TASK_COOLDOWN: float = 45.0
const PRESETS: Array[String] = ["鸭嗓", "低音", "怪腔"]
const SCALES: Array[float] = [1.45, 0.72, 1.12]
var game
var stage_position := Vector3.ZERO
var progress: float = 0.0
var cooldown: float = 0.0
var microphone_enabled: bool = false
var recording: bool = false
var monitor: bool = false
var preset: int = 0
var level_db: float = -80.0
var voiced: bool = false
var completed: int = 0
var _bus: int = -1
var _capture: AudioEffectCapture
var _pitch: AudioEffectPitchShift
var _distortion: AudioEffectDistortion
var _output_gain: AudioEffectAmplify
var _mic: AudioStreamPlayer
var _last_beat: int = -1
var _silence: float = 0.0
var _read_time: float = 0.0
var _marker: Node3D
var _npc_note: float = 0.0

func setup(root) -> void:
	game = root
	# Use an existing collision-free navigation point near the public event area.
	var wanted: Vector3 = game.prize_sites[0]["position"]
	var nearest: float = INF
	for point: Vector3 in game.nav_points:
		var distance: float = point.distance_to(wanted)
		if distance < nearest and game._walk_clear(point, point + Vector3.RIGHT * 0.05):
			nearest = distance
			stage_position = point
	_marker = Node3D.new()
	_marker.position = stage_position
	add_child(_marker)
	var mesh := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 1.25
	ring.outer_radius = 1.4
	ring.rings = 32
	ring.ring_segments = 6
	mesh.mesh = ring
	mesh.position.y = 0.06
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("e6bd62")
	mesh.material_override = mat
	_marker.add_child(mesh)
	var label := Label3D.new()
	label.text = "开麦摸鱼台\n点跟拍 / 动作菜单演唱"
	label.position.y = 2.3
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 28
	label.pixel_size = 0.0045
	label.modulate = Color("ffe8b4")
	_marker.add_child(label)
	visible = false

func near_stage() -> bool:
	return game._flat_distance(game.player.position, stage_position) <= 2.4 and game._line_clear(game.player.position + Vector3.UP, stage_position + Vector3.UP)

func toggle_microphone() -> void:
	microphone_enabled = not microphone_enabled
	if not microphone_enabled:
		interrupt()
	game.ui.show_notice("麦克风已启用，按住 T 才采集。F9 切换音色。" if microphone_enabled else "麦克风已关闭。可在台前按 H 跟拍。", 3.5)

func cycle_preset() -> void:
	preset = (preset + 1) % PRESETS.size()
	if _pitch != null:
		_pitch.pitch_scale = SCALES[preset]
		_distortion.drive = 0.35 if preset == 2 else 0.0
	game.ui.show_notice("变声音色：%s" % PRESETS[preset], 2.0)

func toggle_monitor() -> void:
	monitor = not monitor
	if _output_gain != null:
		_output_gain.volume_db = -12.0 if monitor else -80.0
	game.ui.show_notice("变声试听已开，请使用耳机避免啸叫。" if monitor else "变声试听已关闭。", 3.5)

func _ensure_audio() -> void:
	if _mic != null:
		return
	_bus = AudioServer.get_bus_index("MFZVoice")
	if _bus < 0:
		AudioServer.add_bus()
		_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bus, "MFZVoice")
		AudioServer.set_bus_send(_bus, "Master")
	_pitch = AudioEffectPitchShift.new()
	_pitch.fft_size = AudioEffectPitchShift.FFT_SIZE_1024
	_pitch.pitch_scale = SCALES[preset]
	_distortion = AudioEffectDistortion.new()
	_distortion.mode = AudioEffectDistortion.MODE_LOFI
	_distortion.drive = 0.35 if preset == 2 else 0.0
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 0.3
	_output_gain = AudioEffectAmplify.new()
	_output_gain.volume_db = -12.0 if monitor else -80.0
	AudioServer.add_bus_effect(_bus, _pitch)
	AudioServer.add_bus_effect(_bus, _distortion)
	AudioServer.add_bus_effect(_bus, _capture)
	AudioServer.add_bus_effect(_bus, _output_gain)
	_mic = AudioStreamPlayer.new()
	_mic.name = "LocalMicrophone"
	_mic.stream = AudioStreamMicrophone.new()
	_mic.bus = "MFZVoice"
	add_child(_mic)

func tick(delta: float, held: bool) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	_npc_note = maxf(0.0, _npc_note - delta)
	visible = game.started and not game.player.out_of_round
	var eligible: bool = held and microphone_enabled and near_stage() and cooldown <= 0.0 and game.player.stagger_time <= 0.0 and not game.player.guarding and game.player.move_intent.length() <= 0.1
	if not eligible:
		if recording:
			interrupt()
		level_db = maxf(-80.0, level_db - delta * 50.0)
		voiced = false
		return
	if not recording:
		_ensure_audio()
		_capture.clear_buffer()
		_mic.play()
		recording = true
		_silence = 0.0
		_read_time = 0.0
	_read_time += delta
	var frames: PackedVector2Array = _capture.get_buffer(_capture.get_frames_available())
	voiced = false
	if not frames.is_empty():
		level_db = sample_level(frames)
		voiced = level_db >= -38.0 and level_db <= -1.0
	if voiced:
		_silence = 0.0
		# Credit actual audio duration, never a stale buffer or a large game delta.
		var audio_seconds: float = float(frames.size()) / AudioServer.get_mix_rate()
		progress += minf(delta, audio_seconds)
	else:
		_silence += delta
		if _silence > 2.0:
			progress = maxf(0.0, progress - delta)
	game.player.react("sing", 0.2)
	if progress >= TARGET_SECONDS:
		_complete()
	elif _read_time >= 4.0 and level_db < -65.0:
		game.ui.show_notice("没有检测到声音：检查系统默认麦克风和权限，或松开 T 后按 H 跟拍。", 4.0)
		_read_time = 0.0

static func sample_level(frames: PackedVector2Array) -> float:
	if frames.is_empty():
		return -80.0
	var mean: float = 0.0
	for frame in frames:
		mean += (frame.x + frame.y) * 0.5
	mean /= frames.size()
	var energy: float = 0.0
	for frame in frames:
		var mono: float = (frame.x + frame.y) * 0.5 - mean
		energy += mono * mono
	var rms: float = sqrt(energy / frames.size())
	return clampf(linear_to_db(maxf(rms, 0.00001)), -80.0, 0.0)

func tap_rhythm() -> bool:
	if not game._running() or not near_stage() or cooldown > 0.0 or game.player.stagger_time > 0.0 or recording or game.player.guarding:
		return false
	var beat: int = int(floor(game.elapsed))
	var phase: float = fmod(game.elapsed, 1.0)
	if beat == _last_beat or (phase > 0.22 and phase < 0.78):
		return false
	_last_beat = beat
	progress += 1.0
	game.player.react("sing", 0.45, 0.15)
	play_note(game.player.position)
	if progress >= TARGET_SECONDS:
		_complete()
	return true

func _complete() -> void:
	game.score += REWARD
	game.player.health = mini(100, game.player.health + 10)
	completed += 1
	cooldown = TASK_COOLDOWN
	interrupt()
	game.ui.show_notice("摸鱼小调完成！积分 +2，血量 +10；45 秒后可再领任务。", 4.0)

func interrupt() -> void:
	recording = false
	voiced = false
	progress = 0.0
	level_db = -80.0
	if _mic != null:
		_mic.stop()
	if _capture != null:
		_capture.clear_buffer()

func assign_npc_song(state: Dictionary) -> bool:
	if game.elapsed < float(state.get("song_next", 15.0)) or game.rng.randf() > 0.14:
		return false
	var target: Vector3 = stage_position + Vector3(game.rng.randf_range(-0.8, 0.8), 0.0, game.rng.randf_range(-0.8, 0.8))
	if not game._bot_slot_available(target, state["actor"]):
		return false
	var route: Array[Vector3] = game._find_path(state["actor"].position, target)
	if route.is_empty():
		return false
	state["kind"] = "song"
	state["target"] = target
	state["phase"] = "move"
	state["actor"].follow_path(route)
	return true

func play_note(at: Vector3) -> void:
	var sound := AudioStreamPlayer3D.new()
	sound.position = at
	sound.max_distance = 13.0
	sound.volume_db = -15.0
	var data := PackedByteArray()
	var rate: int = 16000
	data.resize(3200 * 2)
	var frequency: float = 330.0 + float(int(game.elapsed) % 4) * 55.0
	for i in range(3200):
		var envelope: float = sin(PI * float(i) / 3200.0)
		var value: int = int(sin(TAU * frequency * float(i) / rate) * 5000.0 * envelope)
		data.encode_s16(i * 2, value)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	sound.stream = stream
	game.add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()

func stop_audio() -> void:
	interrupt()
	for child in game.get_children():
		if child is AudioStreamPlayer3D:
			child.stop()
			child.queue_free()

func _exit_tree() -> void:
	interrupt()
	if _bus >= 0 and AudioServer.get_bus_index("MFZVoice") >= 0:
		AudioServer.remove_bus(AudioServer.get_bus_index("MFZVoice"))

