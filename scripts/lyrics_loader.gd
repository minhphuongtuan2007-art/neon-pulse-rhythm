class_name LyricsLoader
extends RefCounted

const MAX_ID3_READ_BYTES: int = 524288


static func parse_lrc(raw_text: String) -> Array:
	var txt: String = raw_text
	if txt.begins_with("\ufeff"):
		txt = txt.substr(1)
	txt = txt.replace("\r\n", "\n").replace("\r", "\n")

	var offset_sec: float = 0.0
	var parsed: Array = []
	var ts_re: RegEx = RegEx.new()
	ts_re.compile("\\[(\\d{1,3}):(\\d{2})(?:[.:](\\d{1,3}))?\\]")
	var off_re: RegEx = RegEx.new()
	off_re.compile("^\\[offset\\s*:\\s*([+-]?\\d+)\\s*\\]$")

	for raw_line in txt.split("\n"):
		var line: String = raw_line.strip_edges()
		if line.is_empty():
			continue
		var off_m: RegExMatch = off_re.search(line.to_lower())
		if off_m != null:
			offset_sec = float(off_m.get_string(1).to_int()) * 0.001
			continue

		var matches: Array[RegExMatch] = ts_re.search_all(line)
		if matches.is_empty():
			continue
		var lyric_text: String = ts_re.sub(line, "", true).strip_edges()
		if lyric_text.is_empty():
			continue
		for m in matches:
			var mins: int = m.get_string(1).to_int()
			var secs: int = m.get_string(2).to_int()
			var frac_str: String = m.get_string(3)
			var frac: float = 0.0
			if not frac_str.is_empty():
				if frac_str.length() == 1:
					frac = float(frac_str.to_int()) * 0.1
				elif frac_str.length() == 2:
					frac = float(frac_str.to_int()) * 0.01
				else:
					frac = float(frac_str.substr(0, 3).to_int()) * 0.001
			var t_sec: float = maxf(0.0, float(mins) * 60.0 + float(secs) + frac + offset_sec)
			parsed.append({"time": t_sec, "end": t_sec + 4.0, "text": lyric_text})

	return _finalize_lines(parsed)


static func parse_plain_lyrics(raw_text: String, duration: float) -> Array:
	var txt: String = raw_text
	if txt.begins_with("\ufeff"):
		txt = txt.substr(1)
	txt = txt.replace("\r\n", "\n").replace("\r", "\n")

	var raw_lines: Array[String] = []
	for line in txt.split("\n"):
		var s: String = line.strip_edges()
		if not s.is_empty():
			raw_lines.append(s)
	if raw_lines.is_empty():
		return []

	var start_t: float = maxf(1.5, duration * 0.05)
	var end_t: float = maxf(start_t + 6.0, duration - 2.5)
	var step: float = (end_t - start_t) / float(maxi(1, raw_lines.size()))
	var out: Array = []
	for i in range(raw_lines.size()):
		var t: float = start_t + float(i) * step
		out.append({"time": t, "end": t + clampf(step, 2.2, 5.5), "text": raw_lines[i]})
	return _finalize_lines(out)


static func _finalize_lines(entries: Array) -> Array:
	if entries.is_empty():
		return []
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("time", 0.0)) < float(b.get("time", 0.0))
	)
	var out: Array = []
	for i in range(entries.size()):
		var d: Dictionary = entries[i] as Dictionary
		var t: float = maxf(0.0, float(d.get("time", 0.0)))
		var txt: String = str(d.get("text", "")).strip_edges()
		if txt.is_empty():
			continue
		var end_t: float = t + 4.5
		if i + 1 < entries.size():
			var next_t: float = float((entries[i + 1] as Dictionary).get("time", t + 4.5))
			end_t = t + clampf(next_t - t, 1.8, 6.5)
		out.append({"time": t, "end": end_t, "text": txt})
	return out


static func _read_syncsafe_int(b: PackedByteArray, off: int) -> int:
	return ((int(b[off]) & 0x7F) << 21) | ((int(b[off + 1]) & 0x7F) << 14) | ((int(b[off + 2]) & 0x7F) << 7) | (int(b[off + 3]) & 0x7F)


static func _read_be_uint32(b: PackedByteArray, off: int) -> int:
	return (int(b[off]) << 24) | (int(b[off + 1]) << 16) | (int(b[off + 2]) << 8) | int(b[off + 3])


static func _decode_id3_string(data: PackedByteArray, encoding: int) -> String:
	if data.is_empty():
		return ""
	match encoding:
		3: # UTF-8
			return data.get_string_from_utf8()
		1: # UTF-16 with BOM
			if data.size() >= 2:
				var b0: int = int(data[0])
				var b1: int = int(data[1])
				var body: PackedByteArray = data.slice(2)
				if b0 == 0xFE and b1 == 0xFF:
					return _decode_utf16_be(body)
				elif b0 == 0xFF and b1 == 0xFE:
					return body.get_string_from_utf16()
			return data.get_string_from_utf16()
		2: # UTF-16BE without BOM
			return _decode_utf16_be(data)
		_: # Latin-1
			return _decode_latin1(data)


static func _decode_utf16_be(data: PackedByteArray) -> String:
	var swapped: PackedByteArray = PackedByteArray()
	swapped.resize(data.size() - (data.size() % 2))
	var i: int = 0
	while i + 1 < swapped.size():
		swapped[i] = data[i + 1]
		swapped[i + 1] = data[i]
		i += 2
	return swapped.get_string_from_utf16()


static func _decode_latin1(data: PackedByteArray) -> String:
	var out: String = ""
	for i in range(data.size()):
		var c: int = int(data[i])
		if c == 0:
			break
		out += String.chr(c)
	return out


static func _find_terminator(data: PackedByteArray, start_idx: int, encoding: int) -> int:
	if encoding == 1 or encoding == 2:
		var i: int = start_idx
		while i + 1 < data.size():
			if data[i] == 0 and data[i + 1] == 0:
				return i
			i += 2
		return -1
	for i in range(start_idx, data.size()):
		if data[i] == 0:
			return i
	return -1


static func _parse_sylt_frame(payload: PackedByteArray) -> Array:
	if payload.size() < 7:
		return []
	var enc: int = int(payload[0])
	var ts_fmt: int = int(payload[4])
	var term_len: int = 2 if (enc == 1 or enc == 2) else 1
	var desc_end: int = _find_terminator(payload, 6, enc)
	if desc_end < 0:
		return []
	var pos: int = desc_end + term_len
	var out: Array = []
	while pos < payload.size():
		var t_end: int = _find_terminator(payload, pos, enc)
		if t_end < 0 or t_end + term_len + 4 > payload.size():
			break
		var text_bytes: PackedByteArray = payload.slice(pos, t_end)
		var ts_off: int = t_end + term_len
		var raw_ts: int = _read_be_uint32(payload, ts_off)
		pos = ts_off + 4
		if ts_fmt != 2:
			continue
		var line_txt: String = _decode_id3_string(text_bytes, enc).replace("\n", " ").replace("\r", " ").strip_edges()
		if not line_txt.is_empty():
			var t_sec: float = maxf(0.0, float(raw_ts) * 0.001)
			out.append({"time": t_sec, "end": t_sec + 4.0, "text": line_txt})
	return _finalize_lines(out)


static func _parse_uslt_frame(payload: PackedByteArray, duration: float) -> Array:
	if payload.size() < 5:
		return []
	var enc: int = int(payload[0])
	var term_len: int = 2 if (enc == 1 or enc == 2) else 1
	var desc_end: int = _find_terminator(payload, 4, enc)
	if desc_end < 0:
		return []
	var body_start: int = desc_end + term_len
	if body_start >= payload.size():
		return []
	var body_text: String = _decode_id3_string(payload.slice(body_start), enc)
	var lrc_attempt: Array = parse_lrc(body_text)
	if lrc_attempt.size() >= 2:
		return lrc_attempt
	return parse_plain_lyrics(body_text, duration)


static func extract_mp3_embedded_lyrics(mp3_path: String, duration: float) -> Array:
	if mp3_path.is_empty() or not FileAccess.file_exists(mp3_path):
		return []
	var f: FileAccess = FileAccess.open(mp3_path, FileAccess.READ)
	if f == null:
		return []
	var flen: int = int(f.get_length())
	if flen < 10:
		f.close()
		return []
	var head: PackedByteArray = f.get_buffer(10)
	if head[0] != 0x49 or head[1] != 0x44 or head[2] != 0x33: # "ID3"
		f.close()
		return []
	var ver_major: int = int(head[3])
	if ver_major != 3 and ver_major != 4:
		f.close()
		return []
	var flags: int = int(head[5])
	var tag_size: int = _read_syncsafe_int(head, 6)
	var read_len: int = mini(tag_size, mini(flen - 10, MAX_ID3_READ_BYTES))
	if read_len <= 0:
		f.close()
		return []
	var body: PackedByteArray = f.get_buffer(read_len)
	f.close()

	var pos: int = 0
	if (flags & 0x40) != 0 and body.size() >= 4:
		var ext_size: int = _read_syncsafe_int(body, 0) if ver_major == 4 else _read_be_uint32(body, 0)
		pos = mini(body.size(), ext_size + (0 if ver_major == 4 else 4))

	var uslt_fallback: Array = []
	while pos + 10 <= body.size():
		if body[pos] == 0 and body[pos + 1] == 0 and body[pos + 2] == 0 and body[pos + 3] == 0:
			break
		var frame_id: String = body.slice(pos, pos + 4).get_string_from_ascii()
		var frame_sz: int = _read_syncsafe_int(body, pos + 4) if ver_major == 4 else _read_be_uint32(body, pos + 4)
		pos += 10
		if frame_sz <= 0 or pos + frame_sz > body.size():
			break
		var payload: PackedByteArray = body.slice(pos, pos + frame_sz)
		pos += frame_sz
		if frame_id == "SYLT":
			var sylt_lines: Array = _parse_sylt_frame(payload)
			if not sylt_lines.is_empty():
				return sylt_lines
		elif frame_id == "USLT" and uslt_fallback.is_empty():
			uslt_fallback = _parse_uslt_frame(payload, duration)
	return uslt_fallback


static func _read_text_file_auto_encoding(path: String) -> String:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return ""
	if bytes.size() >= 2:
		if bytes[0] == 0xFF and bytes[1] == 0xFE:
			return bytes.slice(2).get_string_from_utf16()
		if bytes[0] == 0xFE and bytes[1] == 0xFF:
			return _decode_utf16_be(bytes.slice(2))
	return bytes.get_string_from_utf8()


static func get_demo_lyrics() -> Array:
	return _finalize_lines([
		{"time": 0.80, "text": "SIGNAL LOCKED  //  NEON DRIVE"},
		{"time": 3.75, "text": "Step into the midnight grid"},
		{"time": 7.50, "text": "Four horizons closing in"},
		{"time": 11.25, "text": "Feel the pulse beneath your hands"},
		{"time": 15.00, "text": "Count the heartbeat  —  let it rise"},
		{"time": 18.75, "text": "BREAK THE SILENCE  //  DROP ONE"},
		{"time": 22.50, "text": "Chasing light across the sky"},
		{"time": 26.25, "text": "Hold the frequency inside"},
		{"time": 30.00, "text": "OVERDRIVE  //  SHATTER EVERY WAVE"},
		{"time": 33.75, "text": "Electric shadows fade to cyan"},
		{"time": 37.50, "text": "One last echo on the beat"},
		{"time": 40.50, "text": "PULSE BREAK 4"},
	])


static func load_for_track(mp3_path: String, chart: Dictionary, duration: float) -> Dictionary:
	# 1. Sibling .lrc file
	if not mp3_path.is_empty():
		var lrc_path: String = mp3_path.get_basename() + ".lrc"
		if FileAccess.file_exists(lrc_path):
			var lrc_txt: String = _read_text_file_auto_encoding(lrc_path)
			var lrc_lines: Array = parse_lrc(lrc_txt)
			if lrc_lines.is_empty():
				lrc_lines = parse_plain_lyrics(lrc_txt, duration)
			if not lrc_lines.is_empty():
				return {"lines": lrc_lines, "source": "lrc"}

	# 2. Inline "lyrics" array inside .beatmap.json
	var chart_lyrics: Variant = chart.get("lyrics", [])
	if typeof(chart_lyrics) == TYPE_ARRAY and not (chart_lyrics as Array).is_empty():
		var parsed_c: Array = []
		for item in (chart_lyrics as Array):
			if typeof(item) == TYPE_DICTIONARY:
				var ld: Dictionary = item as Dictionary
				var t_val: float = float(ld.get("time", 0.0))
				var s_val: String = str(ld.get("text", "")).strip_edges()
				if not s_val.is_empty():
					parsed_c.append({"time": t_val, "end": float(ld.get("end", t_val + 4.0)), "text": s_val})
		var fin_c: Array = _finalize_lines(parsed_c)
		if not fin_c.is_empty():
			return {"lines": fin_c, "source": "chart"}

	# 3. Embedded ID3v2 SYLT/USLT inside MP3 file
	if not mp3_path.is_empty():
		var id3_lines: Array = extract_mp3_embedded_lyrics(mp3_path, duration)
		if not id3_lines.is_empty():
			return {"lines": id3_lines, "source": "id3"}

	# 4. Built-in demo track lyrics
	if mp3_path.is_empty():
		return {"lines": get_demo_lyrics(), "source": "demo"}

	return {"lines": [], "source": "none"}
