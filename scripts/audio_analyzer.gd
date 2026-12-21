class_name AudioAnalyzer
extends RefCounted

const HOP_SIZE: int = 1024
const MAX_ANALYSIS_SEC: float = 600.0
const MIN_BPM: float = 75.0
const MAX_BPM: float = 175.0


static func analyze_stream(stream: AudioStream, bpm_override: float = 0.0) -> Dictionary:
	if stream == null:
		return {"ok": false, "bpm": 128.0, "phase_sec": 0.0, "duration": 0.0, "sections": [], "onsets": []}

	var raw_len: float = stream.get_length()
	if raw_len < 1.0:
		return {"ok": false, "bpm": 128.0, "phase_sec": 0.0, "duration": raw_len, "sections": [], "onsets": []}
	var duration: float = minf(raw_len, MAX_ANALYSIS_SEC)

	var mix_rate: float = AudioServer.get_mix_rate()
	if mix_rate <= 8000.0:
		mix_rate = 44100.0

	var pb: AudioStreamPlayback = stream.instantiate_playback()
	if pb == null:
		return {"ok": false, "bpm": 128.0, "phase_sec": 0.0, "duration": duration, "sections": [], "onsets": []}

	pb.start(0.0)

	# Decimate by 2 inside each hop for fast, accurate 4-band crossover analysis
	var sr_eff: float = mix_rate * 0.5
	var inv_sr: float = 1.0 / sr_eff
	var a1: float = 1.0 - exp(-TAU * 180.0 * inv_sr)   # Bass vs Low-Mid
	var a2: float = 1.0 - exp(-TAU * 700.0 * inv_sr)   # Low-Mid vs High-Mid
	var a3: float = 1.0 - exp(-TAU * 2400.0 * inv_sr)  # High-Mid vs Treble
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0

	var hop_sec: float = float(HOP_SIZE) / mix_rate
	var target_frames: int = int(duration * mix_rate)
	var total_frames: int = 0

	var total_rms: PackedFloat32Array = PackedFloat32Array()
	var b0_rms: PackedFloat32Array = PackedFloat32Array()
	var b1_rms: PackedFloat32Array = PackedFloat32Array()
	var b2_rms: PackedFloat32Array = PackedFloat32Array()
	var b3_rms: PackedFloat32Array = PackedFloat32Array()

	while total_frames < target_frames:
		var chunk: PackedVector2Array = pb.mix_audio(1.0, HOP_SIZE)
		if chunk.is_empty():
			break
		var n: int = chunk.size()
		total_frames += n

		var s_tot: float = 0.0
		var s0: float = 0.0
		var s1: float = 0.0
		var s2: float = 0.0
		var s3: float = 0.0
		var cnt: int = 0
		var i: int = 0
		while i < n:
			var v: Vector2 = chunk[i]
			var x: float = (v.x + v.y) * 0.5
			lp1 += a1 * (x - lp1)
			lp2 += a2 * (x - lp2)
			lp3 += a3 * (x - lp3)
			var b0: float = lp1
			var b1: float = lp2 - lp1
			var b2: float = lp3 - lp2
			var b3: float = x - lp3
			s_tot += x * x
			s0 += b0 * b0
			s1 += b1 * b1
			s2 += b2 * b2
			s3 += b3 * b3
			cnt += 1
			i += 2

		if cnt > 0:
			var inv_c: float = 1.0 / float(cnt)
			total_rms.append(sqrt(s_tot * inv_c))
			b0_rms.append(sqrt(s0 * inv_c))
			b1_rms.append(sqrt(s1 * inv_c))
			b2_rms.append(sqrt(s2 * inv_c))
			b3_rms.append(sqrt(s3 * inv_c))

	var num_hops: int = total_rms.size()
	if num_hops < 20:
		return {"ok": false, "bpm": 128.0, "phase_sec": 0.0, "duration": duration, "sections": [], "onsets": []}

	# Compute 4-band half-wave-rectified log-energy onset flux
	var flux: PackedFloat32Array = PackedFloat32Array()
	var f0: PackedFloat32Array = PackedFloat32Array()
	var f1: PackedFloat32Array = PackedFloat32Array()
	var f2: PackedFloat32Array = PackedFloat32Array()
	var f3: PackedFloat32Array = PackedFloat32Array()
	flux.resize(num_hops)
	f0.resize(num_hops)
	f1.resize(num_hops)
	f2.resize(num_hops)
	f3.resize(num_hops)

	for k in range(1, num_hops):
		var d0: float = maxf(0.0, log(1.0 + 24.0 * b0_rms[k]) - log(1.0 + 24.0 * b0_rms[k - 1]))
		var d1: float = maxf(0.0, log(1.0 + 24.0 * b1_rms[k]) - log(1.0 + 24.0 * b1_rms[k - 1]))
		var d2: float = maxf(0.0, log(1.0 + 24.0 * b2_rms[k]) - log(1.0 + 24.0 * b2_rms[k - 1]))
		var d3: float = maxf(0.0, log(1.0 + 24.0 * b3_rms[k]) - log(1.0 + 24.0 * b3_rms[k - 1]))
		f0[k] = d0
		f1[k] = d1
		f2[k] = d2
		f3[k] = d3
		flux[k] = d0 * 1.30 + d1 * 1.10 + d2 * 1.00 + d3 * 0.65

	# Compute median RMS for silence gating
	var rms_sorted: Array[float] = []
	rms_sorted.resize(num_hops)
	for k in range(num_hops):
		rms_sorted[k] = total_rms[k]
	rms_sorted.sort()
	var median_rms: float = rms_sorted[num_hops / 2]
	var silence_floor: float = maxf(0.012, median_rms * 0.18)

	# Normalize per-band flux so bass doesn't dominate every lane
	var b_scale0: float = _percentile_pos(f0, 0.90)
	var b_scale1: float = _percentile_pos(f1, 0.90)
	var b_scale2: float = _percentile_pos(f2, 0.90)
	var b_scale3: float = _percentile_pos(f3, 0.90)

	# Estimate BPM via autocorrelation (or honor user override)
	var bpm: float = bpm_override if bpm_override >= 50.0 else _estimate_bpm(flux, hop_sec)
	var beat_sec: float = 60.0 / maxf(bpm, 40.0)
	var phase_sec: float = _estimate_phase(flux, hop_sec, beat_sec)

	# Build ~4s energy sections normalized to [0.15..1.0]
	var sections: Array = _build_sections(total_rms, hop_sec, duration)

	# Adaptive local peak-picking
	var win: int = 13
	var min_sep_hops: int = maxi(2, int(round(0.095 / hop_sec)))
	var onsets: Array = []
	var last_peak: int = -min_sep_hops * 2
	var raw_strengths: Array[float] = []

	for k in range(1, num_hops - 1):
		var v: float = flux[k]
		if v <= 0.008 or total_rms[k] < silence_floor:
			continue
		if v < flux[k - 1] or v <= flux[k + 1]:
			continue
		if k - last_peak < min_sep_hops:
			continue

		var lo: int = maxi(0, k - win)
		var hi: int = mini(num_hops - 1, k + win)
		var sum_w: float = 0.0
		var sum_sq: float = 0.0
		var cnt_w: int = hi - lo + 1
		for j in range(lo, hi + 1):
			var wv: float = flux[j]
			sum_w += wv
			sum_sq += wv * wv
		var mean_w: float = sum_w / float(cnt_w)
		var var_w: float = maxf(0.0, (sum_sq / float(cnt_w)) - mean_w * mean_w)
		var std_w: float = sqrt(var_w)
		var thresh: float = mean_w + 0.55 * std_w
		if v < thresh:
			continue

		last_peak = k
		var raw_t: float = float(k) * hop_sec
		# Subtle snap to beat / half-beat grid when within ±32ms so rhythm feels locked
		var half_beat: float = beat_sec * 0.5
		var grid_idx: float = roundf((raw_t - phase_sec) / half_beat)
		var grid_t: float = phase_sec + grid_idx * half_beat
		var snapped_t: float = grid_t if absf(grid_t - raw_t) <= 0.032 and grid_t >= 0.0 else raw_t
		var on_beat: bool = absf(fmod(absf(snapped_t - phase_sec), beat_sec)) < 0.055 or absf(beat_sec - fmod(absf(snapped_t - phase_sec), beat_sec)) < 0.055

		# Pick primary & secondary lane from normalized 4-band flux around peak
		var nb0: float = maxf(f0[k], f0[k - 1] * 0.6) / b_scale0
		var nb1: float = maxf(f1[k], f1[k - 1] * 0.6) / b_scale1
		var nb2: float = maxf(f2[k], f2[k - 1] * 0.6) / b_scale2
		var nb3: float = maxf(f3[k], f3[k - 1] * 0.6) / b_scale3
		var scores: Array[float] = [nb0, nb1, nb2, nb3]
		var primary: int = 0
		for bi in range(1, 4):
			if scores[bi] > scores[primary]:
				primary = bi
		var secondary: int = (primary + 1) % 4
		var sec_best: float = -1.0
		for bi in range(4):
			if bi != primary and scores[bi] > sec_best:
				sec_best = scores[bi]
				secondary = bi

		# Estimate how long the note sustains for Hold placement
		var onset_rms: float = total_rms[k]
		var hold_thresh: float = onset_rms * 0.52
		var sus_hops: int = 0
		var max_sus_hops: int = int(round(2.0 / hop_sec))
		var sk: int = k + 1
		while sk < num_hops and sus_hops < max_sus_hops:
			if total_rms[sk] >= hold_thresh:
				sus_hops += 1
				sk += 1
			else:
				break

		var strength: float = v / maxf(mean_w + 0.001, 0.01)
		raw_strengths.append(strength)
		onsets.append({
			"time": snappedf(snapped_t, 0.001),
			"strength": strength,
			"rms": onset_rms,
			"sustain_sec": snappedf(float(sus_hops) * hop_sec, 0.001),
			"primary_lane": primary + 1,
			"secondary_lane": secondary + 1,
			"on_beat": on_beat,
		})

	# Normalize onset strengths into [0..1] relative to 95th percentile
	if not raw_strengths.is_empty():
		raw_strengths.sort()
		var p95: float = maxf(0.1, raw_strengths[mini(raw_strengths.size() - 1, int(float(raw_strengths.size()) * 0.95))])
		for item in onsets:
			var od: Dictionary = item as Dictionary
			od["strength"] = clampf(float(od["strength"]) / p95, 0.0, 1.5)

	return {
		"ok": not onsets.is_empty(),
		"bpm": snappedf(bpm, 0.1),
		"phase_sec": snappedf(phase_sec, 0.001),
		"duration": snappedf(duration, 0.001),
		"sections": sections,
		"onsets": onsets,
	}


static func _percentile_pos(arr: PackedFloat32Array, q: float) -> float:
	var pos_vals: Array[float] = []
	for i in range(arr.size()):
		if arr[i] > 0.001:
			pos_vals.append(arr[i])
	if pos_vals.is_empty():
		return 1.0
	pos_vals.sort()
	var idx: int = clampi(int(float(pos_vals.size() - 1) * q), 0, pos_vals.size() - 1)
	return maxf(0.01, pos_vals[idx])


static func _estimate_bpm(flux: PackedFloat32Array, hop_sec: float) -> float:
	var n: int = flux.size()
	var lag_min: int = maxi(4, int(floor(60.0 / (MAX_BPM * hop_sec))))
	var lag_max: int = mini(n / 3, int(ceil(60.0 / (MIN_BPM * hop_sec))))
	if lag_max <= lag_min:
		return 128.0

	var best_lag: int = lag_min
	var best_score: float = -1.0
	var scores: PackedFloat32Array = PackedFloat32Array()
	scores.resize(lag_max + 1)

	for lag in range(lag_min, lag_max + 1):
		var sum_ac: float = 0.0
		var cnt: int = n - lag
		var step: int = 1 if n < 6000 else 2 # keep long songs under ~150ms
		var used: int = 0
		var k: int = 0
		while k < cnt:
			sum_ac += flux[k] * flux[k + lag]
			used += 1
			k += step
		var ac: float = sum_ac / maxf(1.0, float(used))
		# Soft Gaussian preference centered around 122 BPM to discourage half/double-time errors
		var cand_bpm: float = 60.0 / (float(lag) * hop_sec)
		var prior: float = exp(-pow((cand_bpm - 122.0) / 48.0, 2.0))
		var sc: float = ac * (0.78 + 0.22 * prior)
		scores[lag] = sc
		if sc > best_score:
			best_score = sc
			best_lag = lag

	# Parabolic refinement around best_lag
	var refined_lag: float = float(best_lag)
	if best_lag > lag_min and best_lag < lag_max:
		var s_l: float = scores[best_lag - 1]
		var s_c: float = scores[best_lag]
		var s_r: float = scores[best_lag + 1]
		var denom: float = (s_l - 2.0 * s_c + s_r)
		if absf(denom) > 1e-6:
			refined_lag += clampf(0.5 * (s_l - s_r) / denom, -0.5, 0.5)

	var est_bpm: float = 60.0 / maxf(0.05, refined_lag * hop_sec)
	while est_bpm < 90.0:
		est_bpm *= 2.0
	while est_bpm > 165.0:
		est_bpm *= 0.5
	return clampf(est_bpm, 75.0, 175.0)


static func _estimate_phase(flux: PackedFloat32Array, hop_sec: float, beat_sec: float) -> float:
	var n: int = flux.size()
	var steps: int = 32
	var best_phase: float = 0.0
	var best_score: float = -1.0
	var duration: float = float(n) * hop_sec
	for s in range(steps):
		var ph: float = beat_sec * (float(s) / float(steps))
		var sc: float = 0.0
		var t: float = ph
		var beat_i: int = 0
		while t < duration - hop_sec:
			var hi: int = clampi(int(round(t / hop_sec)), 0, n - 1)
			sc += flux[hi] * (1.0 if (beat_i % 2 == 0) else 0.55)
			t += beat_sec * 0.5
			beat_i += 1
		if sc > best_score:
			best_score = sc
			best_phase = ph
	return best_phase


static func _build_sections(total_rms: PackedFloat32Array, hop_sec: float, duration: float) -> Array:
	var n: int = total_rms.size()
	var bucket_sec: float = 4.0
	var num_buckets: int = maxi(1, int(ceil(duration / bucket_sec)))
	var b_energies: Array[float] = []
	var max_e: float = 0.001

	for bi in range(num_buckets):
		var t0: float = float(bi) * bucket_sec
		var t1: float = minf(duration, t0 + bucket_sec)
		var i0: int = clampi(int(t0 / hop_sec), 0, n - 1)
		var i1: int = clampi(int(t1 / hop_sec), i0 + 1, n)
		var s: float = 0.0
		for i in range(i0, i1):
			s += total_rms[i]
		var avg_e: float = s / maxf(1.0, float(i1 - i0))
		b_energies.append(avg_e)
		if avg_e > max_e:
			max_e = avg_e

	var sections: Array = []
	for bi in range(num_buckets):
		var t0: float = float(bi) * bucket_sec
		var t1: float = minf(duration, t0 + bucket_sec)
		var norm_e: float = clampf(b_energies[bi] / max_e, 0.15, 1.0)
		var lbl: String = "verse"
		if bi == 0:
			lbl = "intro"
		elif bi == num_buckets - 1:
			lbl = "outro"
		elif norm_e >= 0.80:
			lbl = "drop"
		elif norm_e >= 0.65:
			lbl = "buildup"
		elif norm_e <= 0.42:
			lbl = "breakdown"
		sections.append({
			"start": snappedf(t0, 0.01),
			"end": snappedf(t1, 0.01),
			"label": lbl,
			"energy": snappedf(norm_e, 0.01),
		})
	return sections
