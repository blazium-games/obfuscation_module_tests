extends AutoworkTest

var _temp_dir: String = ""


func _before_each() -> void:
	_temp_dir = OS.get_user_data_dir().path_join("aw_obf_id_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_temp_dir)
	if OS.has_feature("editor"):
		Obfuscation.clear_identity()


func _after_each() -> void:
	if OS.has_feature("editor"):
		Obfuscation.clear_identity()
	_remove_dir_recursive(_temp_dir)
	_temp_dir = ""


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


func _is_all_zero(bytes: PackedByteArray) -> bool:
	for b in bytes:
		if b != 0:
			return false
	return true


func test_identity_lifecycle_generate_load_clear() -> void:
	assert_false(Obfuscation.has_identity(), "Identity should be empty after clear_identity")
	assert_null(Obfuscation.get_public_key(), "Public key should be null without identity")

	var zero_owner := Obfuscation.get_owner_id()
	assert_eq(zero_owner.size(), 16, "Owner ID should always be 16 bytes")
	assert_true(_is_all_zero(zero_owner), "Owner ID should be all zeros without identity")

	var err := Obfuscation.generate_identity("blazium_pub", "blazium_proj")
	assert_eq(err, OK, "generate_identity should succeed")
	assert_true(Obfuscation.has_identity(), "has_identity should be true after generate_identity")
	assert_eq(Obfuscation.get_project_id(), "blazium_proj")
	assert_not_null(Obfuscation.get_public_key())

	var owner_id := Obfuscation.get_owner_id()
	assert_eq(owner_id.size(), 16)
	assert_false(_is_all_zero(owner_id), "Generated owner_id should be non-zero")

	var reload_err := Obfuscation.load_identity()
	assert_eq(reload_err, OK, "load_identity should reload saved identity from user://obfuscation")
	assert_true(Obfuscation.has_identity())
	assert_eq(Obfuscation.get_owner_id(), owner_id, "Reloaded owner_id should match")
	assert_eq(Obfuscation.get_project_id(), "blazium_proj")

	if OS.has_feature("editor"):
		Obfuscation.clear_identity()
		assert_false(Obfuscation.has_identity(), "has_identity should be false after clear_identity")
		assert_ne(Obfuscation.load_identity(), OK, "load_identity should fail after clear_identity removes files")


func test_export_and_import_public_key() -> void:
	var pub_path := _temp_dir.path_join("exported_public.key")
	assert_ne(Obfuscation.export_public_key(pub_path), OK, "export_public_key should fail without identity")

	assert_eq(Obfuscation.generate_identity("pub_exp", "proj_exp"), OK)
	var expected_owner := Obfuscation.get_owner_id()
	assert_eq(Obfuscation.export_public_key(pub_path), OK, "export_public_key should succeed")
	assert_file_exists(pub_path)
	assert_file_not_empty(pub_path)

	if OS.has_feature("editor"):
		Obfuscation.clear_identity()
		assert_false(Obfuscation.has_identity())

	assert_eq(Obfuscation.import_public_key(pub_path), OK, "import_public_key should load exported PEM")
	assert_true(Obfuscation.has_identity(), "has_identity should be true after importing public key")
	assert_eq(Obfuscation.get_owner_id(), expected_owner, "Imported public key owner_id should match original")


func test_import_public_key_rejects_invalid_paths() -> void:
	assert_ne(Obfuscation.import_public_key(_temp_dir.path_join("missing.key")), OK)

	var bad_path := _temp_dir.path_join("not_a_key.pem")
	var f := FileAccess.open(bad_path, FileAccess.WRITE)
	f.store_string("not a valid pem key")
	f.close()
	assert_ne(Obfuscation.import_public_key(bad_path), OK, "Garbage file should be rejected by import_public_key")


func test_seal_generate_save_decode_and_verify() -> void:
	assert_eq(Obfuscation.generate_identity("seal_pub", "seal_proj"), OK)
	var owner_id := Obfuscation.get_owner_id()
	var pub_key := Obfuscation.get_public_key()

	var seal := Obfuscation.generate_seal_image()
	assert_not_null(seal, "generate_seal_image should return an Image")
	assert_eq(seal.get_width(), 256)
	assert_eq(seal.get_height(), 256)

	var claim := Obfuscation.decode_seal_image(seal)
	assert_not_null(claim)
	assert_eq(claim.magic, "OBF1")
	assert_eq(claim.version, 1)
	assert_eq(claim.owner_id, owner_id)
	assert_eq(claim.project_id.length(), 32, "Claim project_id is 16-byte SHA-256 hex digest")
	assert_gt(claim.issued_unix, 0)
	assert_not_null(claim.public_key)
	assert_eq(claim.copyright_hash.size(), 32)
	assert_true(claim.signature_valid, "Freshly generated seal signature should verify")

	assert_true(Obfuscation.verify_seal(seal), "verify_seal with embedded public key should return true")
	assert_true(Obfuscation.verify_seal(seal, pub_key), "verify_seal with explicit matching public key should return true")

	var seal_path := _temp_dir.path_join("claimkey.png")
	assert_eq(Obfuscation.save_seal_image(seal_path), OK)
	assert_file_exists(seal_path)
	var file_claim := Obfuscation.decode_seal_file(seal_path)
	assert_not_null(file_claim)
	assert_eq(file_claim.magic, "OBF1")
	assert_true(file_claim.signature_valid)
	assert_eq(file_claim.owner_id, owner_id)


func test_seal_rejects_wrong_key_tampering_and_invalid_inputs() -> void:
	assert_eq(Obfuscation.generate_identity("pub_a", "proj_a"), OK)
	var seal := Obfuscation.generate_seal_image()
	assert_true(Obfuscation.verify_seal(seal))

	var crypto := Crypto.new()
	var wrong_key := crypto.generate_rsa(2048)
	assert_false(Obfuscation.verify_seal(seal, wrong_key), "verify_seal must reject a different RSA public key")

	var blank := Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
	blank.fill(Color(0.5, 0.5, 0.5, 1.0))
	var blank_claim := Obfuscation.decode_seal_image(blank)
	assert_not_null(blank_claim)
	assert_eq(blank_claim.magic, "", "Blank image should not decode as OBF1")
	assert_false(blank_claim.signature_valid)
	assert_false(Obfuscation.verify_seal(blank))

	var tampered: Image = seal.duplicate()
	tampered.fill(Color(0.1, 0.2, 0.3, 1.0))
	assert_false(Obfuscation.verify_seal(tampered), "Overwritten seal image must fail verification")

	var missing_claim := Obfuscation.decode_seal_file(_temp_dir.path_join("does_not_exist.png"))
	assert_not_null(missing_claim)
	assert_eq(missing_claim.magic, "")
	assert_false(missing_claim.signature_valid)

	var null_claim := Obfuscation.decode_seal_image(null)
	assert_not_null(null_claim)
	assert_false(null_claim.signature_valid)
	assert_false(Obfuscation.verify_seal(null))
