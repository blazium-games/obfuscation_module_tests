extends AutoworkTest

var _temp_dir: String = ""


func _before_all() -> void:
	Obfuscation.generate_identity("media_pub", "media_proj")


func _before_each() -> void:
	_temp_dir = OS.get_user_data_dir().path_join("aw_obf_media_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_temp_dir)


func _after_each() -> void:
	_remove_dir_recursive(_temp_dir)
	_temp_dir = ""


func _after_all() -> void:
	if OS.has_feature("editor"):
		Obfuscation.clear_identity()


func _remove_dir_recursive(path: String) -> void:
	if path.is_empty() or not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var full := path.path_join(entry)
			if dir.current_is_dir():
				_remove_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


func _make_pattern_image(w: int, h: int) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			img.set_pixel(x, y, Color((x % 16) / 15.0, (y % 16) / 15.0, 0.4, 1.0))
	return img


func _make_float32_sine_pcm(mix_rate: int, duration_sec: float = 1.0) -> PackedByteArray:
	var sample_count := int(mix_rate * duration_sec)
	var pcm := PackedByteArray()
	pcm.resize(sample_count * 4)
	for i in range(sample_count):
		pcm.encode_float(i * 4, sin(float(i) * 0.05) * 0.4)
	return pcm


func _make_wav_stream(mix_rate: int, duration_sec: float = 1.0) -> AudioStreamWAV:
	var sample_count := int(mix_rate * duration_sec)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var s := int(clampf(sin(float(i) * 0.05) * 0.4, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


func test_image_watermark_and_scan_image() -> void:
	var small := _make_pattern_image(32, 32)
	assert_false(Obfuscation.can_watermark_image(small), "32x32 image should be below default min_size")
	assert_false(Obfuscation.can_watermark_image(null))

	var img := _make_pattern_image(256, 256)
	assert_true(Obfuscation.can_watermark_image(img))

	var marked := Obfuscation.watermark_image(img)
	assert_not_null(marked)
	assert_eq(marked.get_width(), 256)
	assert_eq(marked.get_height(), 256)

	var extracted := Obfuscation.extract_image_watermark(marked)
	assert_eq(extracted, Obfuscation.get_owner_id(), "Default image watermark should recover owner_id")

	var custom_payload := PackedByteArray()
	custom_payload.resize(16)
	for i in range(16):
		custom_payload[i] = 0xB0 + i
	var custom_marked := Obfuscation.watermark_image(img, custom_payload)
	assert_eq(Obfuscation.extract_image_watermark(custom_marked), custom_payload)

	var non_pow2 := _make_pattern_image(300, 280)
	var marked_np2 := Obfuscation.watermark_image(non_pow2)
	assert_eq(marked_np2.get_width(), 300)
	assert_eq(marked_np2.get_height(), 280)

	var scan := Obfuscation.scan_image(marked)
	assert_not_null(scan)
	assert_ge(scan.total, 1)
	assert_ge(scan.matched, 1)
	assert_gt(scan.score, 0.0)
	assert_eq(int(scan.marks[0]["kind"]), Obfuscation.MARK_IMAGE_DWT)
	assert_true(bool(scan.marks[0]["matched"]))

	var seal := Obfuscation.generate_seal_image()
	var seal_scan := Obfuscation.scan_image(seal)
	assert_not_null(seal_scan.seal)
	assert_true(seal_scan.signature_valid)
	assert_eq(seal_scan.owner_id, Obfuscation.get_owner_id())


func test_audio_watermark_spectrogram_and_scan_stream() -> void:
	var mix_rate := 44100
	var pcm := _make_float32_sine_pcm(mix_rate, 1.0)
	var payload := PackedByteArray()
	payload.resize(16)
	for i in range(16):
		payload[i] = i + 1

	var marked_pcm := Obfuscation.watermark_pcm(pcm, mix_rate, 1, payload)
	assert_eq(marked_pcm.size(), pcm.size())
	var extracted := Obfuscation.extract_pcm_watermark(marked_pcm, mix_rate, 1)
	assert_eq(extracted.size(), 16)
	var byte_matches := 0
	for i in range(16):
		if extracted[i] == payload[i]:
			byte_matches += 1
	assert_ge(byte_matches, 12, "At least 12/16 PCM watermark bytes should match")

	var wav := _make_wav_stream(mix_rate, 1.0)
	var marked_stream := Obfuscation.watermark_stream(wav)
	assert_not_null(marked_stream)
	var stream_wm := Obfuscation.extract_stream_watermark(marked_stream)
	assert_eq(stream_wm.size(), 16)

	var stream_scan := Obfuscation.scan_stream(marked_stream)
	assert_not_null(stream_scan)
	assert_eq(stream_scan.total, 1)
	assert_eq(int(stream_scan.marks[0]["kind"]), Obfuscation.MARK_AUDIO)

	var spectro_img := _make_pattern_image(64, 64)
	var spectro_pcm := Obfuscation.embed_spectrogram(pcm, mix_rate, spectro_img)
	assert_gt(spectro_pcm.size(), 0)
	var preview := Obfuscation.preview_spectrogram(spectro_pcm, mix_rate, 64)
	assert_not_null(preview)
	assert_gt(preview.get_width(), 0)
	assert_gt(preview.get_height(), 0)


func test_scan_script() -> void:
	var path := "res://scripts/scanner_target.gd"
	var plain := "extends Node\nfunc _ready() -> void:\n\tpass\n"
	var plain_scan := Obfuscation.scan_script(plain, path)
	assert_eq(plain_scan.total, 0)
	assert_almost_eq(plain_scan.score, 0.0, 0.0001)

	var injected := Obfuscation.inject_script_source(plain, path)
	var ok_scan := Obfuscation.scan_script(injected, path)
	assert_ge(ok_scan.total, 1)
	assert_ge(ok_scan.matched, 1)
	assert_gt(ok_scan.score, 0.0)

	var wrong_path_scan := Obfuscation.scan_script(injected, "res://scripts/other_file.gd")
	assert_ge(wrong_path_scan.total, 1)
	assert_eq(wrong_path_scan.matched, 0, "Seed bound to a different path should not match")


func test_write_obfuscated_tree_scan_path_and_write_evidence() -> void:
	var src_dir := _temp_dir.path_join("src_proj")
	var out_dir := _temp_dir.path_join("out_proj")
	DirAccess.make_dir_recursive_absolute(src_dir.path_join("scripts"))

	var proj_file := FileAccess.open(src_dir.path_join("project.godot"), FileAccess.WRITE)
	proj_file.store_string("config_version=5\n\n[application]\nconfig/name=\"MiniTest\"\n")
	proj_file.close()

	var script_file := FileAccess.open(src_dir.path_join("scripts/main.gd"), FileAccess.WRITE)
	script_file.store_string("extends Node\nvar my_score := 0\nfunc _ready() -> void:\n\tmy_score += 1\n")
	script_file.close()

	var tex := _make_pattern_image(256, 256)
	assert_eq(tex.save_png(src_dir.path_join("icon.png")), OK)

	assert_eq(Obfuscation.write_obfuscated_tree("", ""), ERR_INVALID_PARAMETER)
	assert_eq(Obfuscation.write_obfuscated_tree(src_dir, out_dir), OK, "write_obfuscated_tree should succeed")

	var scan := Obfuscation.scan_path(out_dir)
	assert_not_null(scan)
	assert_not_null(scan.seal, "scan_path should decode the injected claim seal")
	assert_true(scan.signature_valid, "Tree scan seal signature should verify")
	assert_eq(scan.owner_id, Obfuscation.get_owner_id())
	assert_gt(scan.total, 0)
	assert_gt(scan.matched, 0)
	assert_gt(scan.score, 0.0)

	var json_path := _temp_dir.path_join("evidence.json")
	var md_path := _temp_dir.path_join("evidence.md")
	assert_eq(Obfuscation.write_evidence(null, json_path), ERR_INVALID_PARAMETER)
	assert_eq(Obfuscation.write_evidence(scan, json_path), OK)
	assert_eq(Obfuscation.write_evidence(scan, md_path), OK)
	assert_file_exists(json_path)
	assert_file_not_empty(json_path)
	assert_file_exists(md_path)
	assert_file_not_empty(md_path)

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	assert_typeof(parsed, TYPE_DICTIONARY)
	assert_true(bool(parsed["signature_valid"]))
	assert_gt(int(parsed["matched"]), 0)

	var missing_scan := Obfuscation.scan_path(_temp_dir.path_join("does_not_exist"))
	assert_not_null(missing_scan)
	assert_eq(missing_scan.total, 0)
	assert_false(missing_scan.signature_valid)
