extends Node
## Experimental, push-to-talk voice for trusted rooms. Audio is never stored.
## All peers must instantiate this node as Match/NetworkVoice before play starts.
signal voiced_frame(sender_id: int, seconds: float)
const RATE: int=16000
const FRAME_SAMPLES: int=640
const MAX_DISTANCE: float=12.0
const SCALES: Array[float]=[1.45,0.72,1.12]
const NAMES: Array[String]=["鸭嗓","低音","怪腔"]
const FRAME_SECONDS: float=float(FRAME_SAMPLES)/float(RATE)
var game
var room
var microphone_enabled: bool=false
var recording: bool=false
var monitor: bool=false
var listening: bool=true
var preset: int=0
var level_db: float=-80.0
var muted_peers: Dictionary={}
var sent_frames: int=0
var accepted_frames: int=0
var received_frames: int=0
var rejected_frames: int=0
var _sequence: int=0
var _last_upload: Dictionary={}
var _last_receive: Dictionary={}
var _limits: Dictionary={}
var _speakers: Dictionary={}
var _input_bus: int=-1
var _mic: AudioStreamPlayer
var _capture: AudioEffectCapture
var _pitch: AudioEffectPitchShift
var _distortion: AudioEffectDistortion
var _output_gain: AudioEffectAmplify
var _resample_accumulator: float=0.0
var _filtered: float=0.0
var _pending:=PackedByteArray()

func setup(root, network_room) -> void:
	game=root
	room=network_room
	name="NetworkVoice"

func toggle_microphone() -> bool:
	microphone_enabled=not microphone_enabled
	if not microphone_enabled:
		stop_voice()
	return microphone_enabled

func cycle_preset() -> String:
	preset=(preset+1)%SCALES.size()
	if is_instance_valid(_pitch):
		_pitch.pitch_scale=SCALES[preset]
		_distortion.drive=0.35 if preset==2 else 0.0
	return NAMES[preset]

func toggle_monitor() -> bool:
	monitor=not monitor
	if is_instance_valid(_output_gain):
		_output_gain.volume_db=-12.0 if monitor else -80.0
	return monitor

func set_listening(enabled: bool) -> void:
	listening=enabled
	if not enabled:
		_clear_all_speakers()

func set_peer_muted(peer_id: int, muted: bool) -> void:
	if muted:
		muted_peers[peer_id]=true
		_remove_speaker(peer_id)
	else:
		muted_peers.erase(peer_id)

func tick(_delta: float, held: bool) -> void:
	# Capture is lazy and opt-in: do not even instantiate AudioStreamMicrophone
	# until the player enabled the microphone and is actively holding the key.
	if not microphone_enabled or not held or room.phase!="playing" or not game._running() or game.player.out_of_round:
		if recording:
			stop_voice()
		return
	if not recording:
		_ensure_input()
		_capture.clear_buffer()
		_mic.play()
		recording=true
	var available: int=mini(_capture.get_frames_available(),int(AudioServer.get_mix_rate()*0.12))
	if available<=0:
		return
	var samples: PackedVector2Array=_capture.get_buffer(available)
	if samples.is_empty():
		return
	level_db=_level(samples)
	_append_resampled(samples,AudioServer.get_mix_rate())
	# At most 6 packets in a burst; stale audio is discarded, never queued forever.
	var count: int=0
	while _pending.size()>=FRAME_SAMPLES and count<6:
		var packet: PackedByteArray=_pending.slice(0,FRAME_SAMPLES)
		_pending=_pending.slice(FRAME_SAMPLES)
		_send_voice_frame(packet)
		count+=1
	if _pending.size()>FRAME_SAMPLES*6:
		_pending.clear()

func stop_voice() -> void:
	recording=false
	level_db=-80.0
	_pending.clear()
	_resample_accumulator=0.0
	_filtered=0.0
	if is_instance_valid(_mic):
		_mic.stop()
	if is_instance_valid(_capture):
		_capture.clear_buffer()

func _ensure_input() -> void:
	if is_instance_valid(_mic):
		return
	AudioServer.add_bus()
	_input_bus=AudioServer.bus_count-1
	AudioServer.set_bus_name(_input_bus,"BYYA_NetworkVoice")
	AudioServer.set_bus_send(_input_bus,"Master")
	_pitch=AudioEffectPitchShift.new()
	_pitch.fft_size=AudioEffectPitchShift.FFT_SIZE_1024
	_pitch.pitch_scale=SCALES[preset]
	_distortion=AudioEffectDistortion.new()
	_distortion.mode=AudioEffectDistortion.MODE_LOFI
	_distortion.drive=0.35 if preset==2 else 0.0
	_capture=AudioEffectCapture.new()
	_capture.buffer_length=0.2
	_output_gain=AudioEffectAmplify.new()
	_output_gain.volume_db=-12.0 if monitor else -80.0
	# The captured network signal has already passed through the pitch effect.
	AudioServer.add_bus_effect(_input_bus,_pitch)
	AudioServer.add_bus_effect(_input_bus,_distortion)
	AudioServer.add_bus_effect(_input_bus,_capture)
	AudioServer.add_bus_effect(_input_bus,_output_gain)
	_mic=AudioStreamPlayer.new()
	_mic.stream=AudioStreamMicrophone.new()
	_mic.bus="BYYA_NetworkVoice"
	add_child(_mic)

func _append_resampled(frames: PackedVector2Array, mix_rate: float) -> void:
	if mix_rate<=0.0:
		return
	# Simple low-pass and fractional-rate conversion. Speech quality is modest;
	# this keeps the raw prototype dependency-free rather than claiming Opus.
	for frame in frames:
		var mono: float=clampf((frame.x+frame.y)*0.5,-1.0,1.0)
		_filtered+=0.55*(mono-_filtered)
		_resample_accumulator+=RATE
		while _resample_accumulator>=mix_rate:
			_resample_accumulator-=mix_rate
			_pending.append(encode_sample(_filtered))

static func encode_sample(value: float) -> int:
	if not is_finite(value):
		value=0.0
	var pcm: int=int(clampf(value,-1.0,1.0)*32767.0)
	var sign: int=0x80 if pcm<0 else 0
	pcm=mini(absi(pcm),32635)+132
	var exponent: int=7
	var mask: int=0x4000
	while exponent>0 and (pcm & mask)==0:
		exponent-=1
		mask>>=1
	var mantissa: int=(pcm>>(exponent+3)) & 0x0f
	return (~(sign | (exponent<<4) | mantissa)) & 0xff

static func decode_sample(value: int) -> float:
	var code: int=(~value) & 0xff
	var magnitude: int=(((code & 0x0f)<<3)+132)<<((code>>4)&7)
	magnitude-=132
	return clampf(float(-magnitude if (code & 0x80)!=0 else magnitude)/32767.0,-1.0,1.0)

static func decode_packet(packet: PackedByteArray) -> PackedVector2Array:
	var result:=PackedVector2Array()
	result.resize(packet.size())
	for i in range(packet.size()):
		var sample: float=decode_sample(packet[i])
		result[i]=Vector2(sample,sample)
	return result

static func _level(frames: PackedVector2Array) -> float:
	if frames.is_empty():
		return -80.0
	var mean: float=0.0
	for frame in frames:
		mean+=(frame.x+frame.y)*0.5
	mean/=frames.size()
	var energy: float=0.0
	for frame in frames:
		var sample: float=(frame.x+frame.y)*0.5-mean
		energy+=sample*sample
	return clampf(linear_to_db(maxf(sqrt(energy/frames.size()),0.00001)),-80.0,0.0)

static func is_voiced_packet(packet: PackedByteArray) -> bool:
	if packet.size()!=FRAME_SAMPLES:
		return false
	var level: float=_level(decode_packet(packet))
	return level>=-38.0 and level<=-1.0

func _send_voice_frame(packet: PackedByteArray) -> void:
	if packet.size()!=FRAME_SAMPLES or room.phase!="playing":
		return
	_sequence+=1
	sent_frames+=1
	if room.is_host():
		_route(1,_sequence,packet)
	else:
		_upload.rpc_id(1,_sequence,packet)

@rpc("any_peer","call_remote","unreliable",0)
func _upload(sequence: int, packet: PackedByteArray) -> void:
	if room.is_host() and room.phase=="playing":
		_route(multiplayer.get_remote_sender_id(),sequence,packet)

func _route(sender: int, sequence: int, packet: PackedByteArray) -> void:
	if not room.is_host() or not game._running() or not game.humans.has(sender) or not room.members.has(sender):
		return
	var state: Dictionary=game.humans[sender]
	var actor=state["actor"]
	if actor.out_of_round or sequence<=int(_last_upload.get(sender,-1)) or packet.size()!=FRAME_SAMPLES:
		rejected_frames+=1
		return
	var now: float=Time.get_ticks_msec()/1000.0
	var limit: Dictionary=_limits.get(sender,{"at":now,"tokens":5.0})
	limit["tokens"]=minf(5.0,float(limit["tokens"])+maxf(0.0,now-float(limit["at"]))*27.5)
	limit["at"]=now
	_limits[sender]=limit
	if float(limit["tokens"])<1.0:
		rejected_frames+=1
		return
	limit["tokens"]-=1.0
	_last_upload[sender]=sequence
	accepted_frames+=1
	var stage: bool=game._flat_distance(actor.position,game.singing.stage_position)<=2.4 and game._line_clear(actor.position+Vector3.UP,game.singing.stage_position+Vector3.UP)
	if stage and is_voiced_packet(packet):
		voiced_frame.emit(sender,FRAME_SECONDS)
	# Sender does not decide the stage flag, listener list, score, or positions.
	for id in game.humans:
		if id==sender or game.humans[id]["actor"].out_of_round:
			continue
		var listener=game.humans[id]["actor"]
		if stage or game._flat_distance(actor.position,listener.position)<=MAX_DISTANCE:
			if id==1:
				_play_frame(sender,sequence,packet,stage)
			else:
				_deliver.rpc_id(id,sender,sequence,packet,stage)

@rpc("authority","call_remote","unreliable",0)
func _deliver(sender: int, sequence: int, packet: PackedByteArray, stage: bool) -> void:
	if room.phase=="playing" and not room.is_host() and game._running():
		_play_frame(sender,sequence,packet,stage)

func _play_frame(sender: int, sequence: int, packet: PackedByteArray, stage: bool) -> void:
	if not listening or muted_peers.has(sender) or not game.humans.has(sender) or sequence<=int(_last_receive.get(sender,-1)) or packet.size()!=FRAME_SAMPLES:
		return
	_last_receive[sender]=sequence
	var actor=game.humans[sender]["actor"]
	if not is_instance_valid(actor):
		return
	var key: String="%d_%s"%[sender,"stage" if stage else "local"]
	if not _speakers.has(key) or not is_instance_valid(_speakers[key]):
		var generator:=AudioStreamGenerator.new()
		generator.mix_rate=RATE
		generator.buffer_length=0.18
		var speaker
		if stage:
			speaker=AudioStreamPlayer.new()
			add_child(speaker)
		else:
			speaker=AudioStreamPlayer3D.new()
			speaker.max_distance=MAX_DISTANCE
			actor.add_child(speaker)
		speaker.stream=generator
		speaker.volume_db=-3.0
		speaker.play()
		_speakers[key]=speaker
	var playback: AudioStreamGeneratorPlayback=_speakers[key].get_stream_playback()
	if playback==null:
		return
	var frames: PackedVector2Array=decode_packet(packet)
	if not playback.can_push_buffer(frames.size()):
		playback.clear_buffer()
	if playback.can_push_buffer(frames.size()):
		playback.push_buffer(frames)
		received_frames+=1

func remove_peer(id: int) -> void:
	_last_upload.erase(id)
	_last_receive.erase(id)
	_limits.erase(id)
	muted_peers.erase(id)
	_remove_speaker(id)

func _remove_speaker(id: int) -> void:
	for suffix in ["_stage","_local"]:
		var key: String=str(id)+suffix
		if _speakers.has(key):
			if is_instance_valid(_speakers[key]):
				_speakers[key].queue_free()
			_speakers.erase(key)

func _clear_all_speakers() -> void:
	for speaker in _speakers.values():
		if is_instance_valid(speaker):
			speaker.queue_free()
	_speakers.clear()

func _exit_tree() -> void:
	stop_voice()
	_clear_all_speakers()
	if _input_bus>=0 and _input_bus<AudioServer.bus_count and AudioServer.get_bus_name(_input_bus)=="BYYA_NetworkVoice":
		AudioServer.remove_bus(_input_bus)
