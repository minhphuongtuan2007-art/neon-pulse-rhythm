class_name SynthAudio
extends RefCounted

const SAMPLE_RATE: int = 22050


static func build_demo_track() -> AudioStreamWAV:
	var bpm: float = 128.0
	var beat_sec: float = 60.0 / bpm # 0.46875s
	var block_sec: float = beat_sec * 8.0 # 2 bars = 3.75s
	var block_samples: int = int(round(block_sec * float(SAMPLE_RATE)))

	# 12 blocks = 24 bars = 45.0 seconds
	var schedule: Array[String] = [
		"intro", "intro",
		"verse", "verse",
		"buildup",
		"drop", "drop",
		"breakdown",
		"drop", "drop",
		"outro", "outro",
	]

	var cache: Dictionary = {}
	var total_samples: int = block_samples * schedule.size()
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(total_samples * 2)

	var write_offset: int = 0
	for mode in schedule:
		if not cache.has(mode):
			cache[mode] = _synth_section_block(mode, block_samples, beat_sec)
		var chunk: PackedByteArray = cache[mode] as PackedByteArray
		for i in range(chunk.size()):
			pcm[write_offset + i] = chunk[i]
		write_offset += chunk.size()

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = pcm
	return wav


static func _synth_section_block(mode: String, num_samples: int, beat_sec: float) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(num_samples * 2)

	# A minor synthwave chord progression frequencies (Hz)
	var bass_roots: Array[float] = [55.0, 55.0, 43.65, 49.0] # A1, A1, F1, G1
	var arp_notes: Array[float] = [
		220.0, 261.63, 329.63, 440.0,
		174.61, 220.0, 261.63, 349.23,
		196.0, 246.94, 293.66, 392.0,
		220.0, 329.63, 392.0, 523.25,
	]
	# Distinct melodic lead hook per 8-beat block (aligns 1:1 with BeatmapData.generate_demo_chart)
	var lead_intro: Array[float] = [440.0, 523.25, 659.25, 659.25, 587.33, 523.25, 440.0, 392.0]
	var lead_verse: Array[float] = [440.0, 523.25, 587.33, 523.25, 659.25, 659.25, 587.33, 523.25]
	var lead_drop: Array[float] = [880.0, 783.99, 659.25, 587.33, 659.25, 783.99, 880.0, 1046.5]
	var lead_break: Array[float] = [523.25, 523.25, 659.25, 587.33, 440.0, 440.0, 392.0, 329.63]

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var step_sec: float = beat_sec * 0.25 # 16th note
	var bass_phase: float = 0.0
	var lead_phase: float = 0.0
	var mel_phase: float = 0.0
	var pad_phase: float = 0.0
	var rng_state: int = 1234567

	var has_kick: bool = mode != "breakdown"
	var has_snare: bool = mode == "verse" or mode == "buildup" or mode == "drop"
	var has_hat: bool = mode != "intro"
	var has_arp: bool = mode != "outro"
	var bass_gain: float = 0.24 if mode == "drop" else (0.16 if mode == "verse" or mode == "buildup" else 0.10)
	var arp_gain: float = 0.11 if mode == "drop" else (0.09 if mode == "buildup" or mode == "breakdown" else 0.06)

	for i in range(num_samples):
		var t: float = float(i) * inv_sr
		var beat_f: float = t / beat_sec
		var beat_idx: int = int(beat_f)
		var beat_local: float = (beat_f - float(beat_idx)) * beat_sec
		var bar_half_idx: int = (beat_idx / 2) % bass_roots.size()
		var step_idx: int = int(t / step_sec)
		var step_local: float = t - float(step_idx) * step_sec

		var sample: float = 0.0

		# Kick drum on every quarter note (4-on-the-floor)
		if has_kick and beat_local < 0.22:
			var kick_env: float = exp(-beat_local * 19.0)
			var kick_pitch: float = 48.0 + 130.0 * exp(-beat_local * 38.0)
			sample += sin(TAU * kick_pitch * beat_local) * kick_env * (0.48 if mode == "drop" else 0.36)

		# Snare on beats 2 & 4 (indices 1, 3, 5, 7) and rising roll on buildup end
		var is_snare_hit: bool = (beat_idx % 2 == 1)
		if mode == "buildup" and beat_idx >= 6:
			is_snare_hit = true
		if has_snare and is_snare_hit:
			var sn_t: float = beat_local if not (mode == "buildup" and beat_idx >= 6) else fmod(beat_local, beat_sec * 0.5)
			if sn_t < 0.14:
				rng_state = (rng_state * 1103515245 + 12345) & 0x7fffffff
				var noise: float = (float(rng_state) / 1073741824.0) - 1.0
				var sn_env: float = exp(-sn_t * 28.0)
				sample += (noise * 0.65 + sin(TAU * 195.0 * sn_t) * 0.35) * sn_env * 0.24

		# Drop downbeat crash + bright synth stab on beat 0 of every drop block
		if mode == "drop" and beat_idx == 0 and beat_local < 0.55:
			rng_state = (rng_state * 1103515245 + 12345) & 0x7fffffff
			var cr_noise: float = (float(rng_state) / 1073741824.0) - 1.0
			var cr_env: float = exp(-beat_local * 6.5)
			var stab: float = (sin(TAU * 440.0 * beat_local) + sin(TAU * 523.25 * beat_local) + sin(TAU * 659.25 * beat_local)) * 0.33
			sample += (cr_noise * 0.14 + stab * 0.22) * cr_env

		# Crisp hi-hat on off-beat 8ths (or 16ths in drop)
		if has_hat:
			var hat_period: float = beat_sec * (0.25 if mode == "drop" else 0.5)
			var hat_t: float = fmod(t, hat_period)
			if hat_t < 0.045:
				rng_state = (rng_state * 1103515245 + 12345) & 0x7fffffff
				var h_noise: float = (float(rng_state) / 1073741824.0) - 1.0
				sample += h_noise * exp(-hat_t * 95.0) * (0.09 if mode == "drop" else 0.06)

		# Synthwave pulsing bass (filtered saw approximation + sub sine)
		var bass_freq: float = bass_roots[bar_half_idx]
		bass_phase = fmod(bass_phase + bass_freq * inv_sr, 1.0)
		var saw: float = (bass_phase * 2.0 - 1.0)
		var sidechain: float = clampf(beat_local / 0.16, 0.25, 1.0) if has_kick else 1.0
		var bass_wave: float = saw * 0.55 + sin(TAU * bass_phase) * 0.45
		sample += bass_wave * sidechain * bass_gain

		# Neon arpeggio (16th notes in drop/buildup, 8th notes otherwise)
		if has_arp:
			var arp_freq: float = arp_notes[step_idx % arp_notes.size()]
			if mode == "drop" and (step_idx % 8 == 7):
				arp_freq *= 2.0
			lead_phase = fmod(lead_phase + arp_freq * inv_sr, 1.0)
			var sq: float = 1.0 if lead_phase < 0.5 else -1.0
			var tri: float = 1.0 - 4.0 * absf(lead_phase - 0.5)
			var arp_env: float = exp(-step_local * (14.0 if mode == "drop" else 9.0))
			if mode == "intro" or mode == "verse":
				if step_idx % 2 == 1:
					arp_env *= 0.2
			sample += (sq * 0.35 + tri * 0.65) * arp_env * arp_gain

		# Clear beat-locked melodic lead hook (makes note rhythm unmistakable)
		var b_mod: int = beat_idx % 8
		var mel_freq: float = 0.0
		if mode == "intro" or mode == "outro":
			mel_freq = lead_intro[b_mod]
		elif mode == "verse" or mode == "buildup":
			mel_freq = lead_verse[b_mod]
		elif mode == "drop":
			mel_freq = lead_drop[b_mod]
		else:
			mel_freq = lead_break[b_mod]
		mel_phase = fmod(mel_phase + mel_freq * inv_sr, 1.0)
		var mel_wave: float = sin(TAU * mel_phase) * 0.65 + (1.0 - 4.0 * absf(mel_phase - 0.5)) * 0.35
		var is_hold_beat: bool = (
			((mode == "intro" or mode == "outro") and b_mod == 2)
			or ((mode == "verse") and b_mod == 4)
			or ((mode == "breakdown") and (b_mod == 0 or b_mod == 4))
		)
		var mel_env: float = exp(-beat_local * (1.8 if is_hold_beat else 6.8))
		var mel_gain: float = 0.17 if mode == "drop" else (0.14 if is_hold_beat else 0.11)
		sample += mel_wave * mel_env * mel_gain

		# Sustained warm pad shimmer on hold-note beats
		if is_hold_beat:
			pad_phase = fmod(pad_phase + (mel_freq * 0.5) * inv_sr, 1.0)
			var pad_env: float = exp(-beat_local * 1.45)
			sample += (sin(TAU * pad_phase) * 0.7 + sin(TAU * pad_phase * 1.5) * 0.3) * pad_env * 0.11

		# Soft clip limiter and pack signed 16-bit LE
		var clamped: float = clampf(tanh(sample * 1.15), -0.98, 0.98)
		var pcm_i: int = int(round(clamped * 32767.0))
		bytes.encode_s16(i * 2, pcm_i)

	return bytes


static func build_sfx_shoot() -> AudioStreamWAV:
	var dur: float = 0.095
	var n: int = int(round(dur * float(SAMPLE_RATE)))
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(n * 2)
	var phase: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 34.0)
		var freq: float = 340.0 + 1480.0 * exp(-t * 42.0)
		phase = fmod(phase + freq / float(SAMPLE_RATE), 1.0)
		var val: float = (sin(TAU * phase) * 0.7 + (1.0 - 4.0 * absf(phase - 0.5)) * 0.3) * env * 0.62
		bytes.encode_s16(i * 2, int(round(clampf(val, -0.98, 0.98) * 32767.0)))
	return _wrap_wav(bytes)


static func build_sfx_hit() -> AudioStreamWAV:
	var dur: float = 0.12
	var n: int = int(round(dur * float(SAMPLE_RATE)))
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 26.0)
		var s1: float = sin(TAU * 880.0 * t)
		var s2: float = sin(TAU * 1318.5 * t) * 0.6
		var s3: float = sin(TAU * 1760.0 * t) * 0.35
		var val: float = (s1 + s2 + s3) * 0.28 * env
		bytes.encode_s16(i * 2, int(round(clampf(val, -0.98, 0.98) * 32767.0)))
	return _wrap_wav(bytes)


static func build_sfx_miss() -> AudioStreamWAV:
	var dur: float = 0.17
	var n: int = int(round(dur * float(SAMPLE_RATE)))
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(n * 2)
	var phase: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 14.0)
		var freq: float = maxf(68.0, 165.0 - t * 480.0)
		phase = fmod(phase + freq / float(SAMPLE_RATE), 1.0)
		var saw: float = phase * 2.0 - 1.0
		var sq: float = 1.0 if phase < 0.5 else -1.0
		var val: float = (saw * 0.55 + sq * 0.45) * env * 0.48
		bytes.encode_s16(i * 2, int(round(clampf(val, -0.98, 0.98) * 32767.0)))
	return _wrap_wav(bytes)


static func build_sfx_countdown(high: bool) -> AudioStreamWAV:
	var dur: float = 0.14 if high else 0.11
	var n: int = int(round(dur * float(SAMPLE_RATE)))
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(n * 2)
	var freq: float = 880.0 if high else 523.25
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 18.0)
		var val: float = (sin(TAU * freq * t) * 0.8 + sin(TAU * freq * 2.0 * t) * 0.2) * env * 0.45
		bytes.encode_s16(i * 2, int(round(clampf(val, -0.98, 0.98) * 32767.0)))
	return _wrap_wav(bytes)


static func _wrap_wav(bytes: PackedByteArray) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = bytes
	return wav


static func load_mp3_file(path: String) -> AudioStreamMP3:
	if not FileAccess.file_exists(path):
		return null
	var data: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if data.is_empty():
		return null
	var stream: AudioStreamMP3 = AudioStreamMP3.new()
	stream.data = data
	stream.loop = false
	return stream
