extends AutoworkTest

const SETTING_DEFAULTS := {
	"obfuscation/enabled": true,
	"obfuscation/project_id": "",
	"obfuscation/publisher_id": "",
	"obfuscation/copyright/text": "",
	"obfuscation/copyright/author": "",
	"obfuscation/copyright/license": "",
	"obfuscation/copyright/shard_count": 8,
	"obfuscation/textures/dwt": true,
	"obfuscation/textures/gutter": false,
	"obfuscation/textures/overlay": false,
	"obfuscation/textures/min_size": 256,
	"obfuscation/audio/spread_spectrum": true,
	"obfuscation/audio/spectro_path": "",
	"obfuscation/scripts/inject_ck": true,
	"obfuscation/scripts/inject_copyright": true,
	"obfuscation/scripts/minify": true,
	"obfuscation/scripts/comment_lattice": true,
	"obfuscation/scripts/comment_decoys": 8,
	"obfuscation/pack/inject_seal": true,
	"obfuscation/pack/scramble_names": false,
	"obfuscation/scripts/rename_identifiers": false,
}

var _saved_enabled: Variant = true


func _before_each() -> void:
	_saved_enabled = ProjectSettings.get_setting("obfuscation/enabled")


func _after_each() -> void:
	ProjectSettings.set_setting("obfuscation/enabled", _saved_enabled)


func test_singleton_and_classes_registered() -> void:
	assert_true(Engine.has_singleton("Obfuscation"), "Obfuscation singleton should be registered")
	assert_not_null(Engine.get_singleton("Obfuscation"), "Engine.get_singleton('Obfuscation') should not be null")

	for cls_name in ["Obfuscation", "ObfuscationClaim", "ObfuscationScan", "ObfuscationKey"]:
		assert_true(ClassDB.class_exists(cls_name), "Class %s should exist in ClassDB" % cls_name)

	assert_eq(String(ClassDB.get_parent_class("Obfuscation")), "Object")
	assert_eq(String(ClassDB.get_parent_class("ObfuscationClaim")), "Resource")
	assert_eq(String(ClassDB.get_parent_class("ObfuscationScan")), "Resource")
	assert_eq(String(ClassDB.get_parent_class("ObfuscationKey")), "Resource")


func test_mark_kind_enum_constants() -> void:
	assert_eq(Obfuscation.MARK_SEAL, 0)
	assert_eq(Obfuscation.MARK_IMAGE_DWT, 1)
	assert_eq(Obfuscation.MARK_IMAGE_GUTTER, 2)
	assert_eq(Obfuscation.MARK_AUDIO, 3)
	assert_eq(Obfuscation.MARK_SPECTRO, 4)
	assert_eq(Obfuscation.MARK_SEED, 5)
	assert_eq(Obfuscation.MARK_COPYRIGHT, 6)
	assert_eq(Obfuscation.MARK_MANIFEST, 7)
	assert_eq(Obfuscation.MARK_CTEX_TRAILER, 8)


func test_resource_defaults() -> void:
	var claim := ObfuscationClaim.new()
	assert_is(claim, "ObfuscationClaim")
	assert_eq(claim.magic, "")
	assert_eq(claim.version, 0)
	assert_eq(claim.owner_id.size(), 0)
	assert_eq(claim.project_id, "")
	assert_eq(claim.issued_unix, 0)
	assert_eq(claim.flags, 0)
	assert_false(claim.signature_valid)
	assert_null(claim.public_key)
	assert_eq(claim.copyright_hash.size(), 0)

	var scan := ObfuscationScan.new()
	assert_is(scan, "ObfuscationScan")
	assert_null(scan.seal)
	assert_false(scan.signature_valid)
	assert_eq(scan.marks.size(), 0)
	assert_eq(scan.matched, 0)
	assert_eq(scan.total, 0)
	assert_almost_eq(scan.score, 0.0, 0.0001)
	assert_eq(scan.owner_id.size(), 0)
	assert_eq(scan.project_id, "")
	assert_eq(scan.reconstructed_copyright, "")

	var key := ObfuscationKey.new()
	assert_is(key, "ObfuscationKey")
	assert_null(key.get_public_key())
	assert_false(key.has_private())
	assert_eq(key.get_project_id(), "")
	assert_eq(key.get_publisher_id(), "")


func test_project_settings_registered_with_defaults() -> void:
	for key in SETTING_DEFAULTS:
		assert_true(ProjectSettings.has_setting(key), "Missing ProjectSetting: %s" % key)
		assert_eq(ProjectSettings.get_setting(key), SETTING_DEFAULTS[key], "Unexpected default for %s" % key)


func test_is_enabled_tracks_project_setting() -> void:
	ProjectSettings.set_setting("obfuscation/enabled", true)
	assert_true(Obfuscation.is_enabled())

	ProjectSettings.set_setting("obfuscation/enabled", false)
	assert_false(Obfuscation.is_enabled())


func test_watermark_strength_and_canonicalize_path() -> void:
	assert_almost_eq(Obfuscation.watermark_strength(), 1.0, 0.001)

	var a := Obfuscation.canonicalize_path("res://Foo/Bar.GD")
	var b := Obfuscation.canonicalize_path("res://foo\\bar.gd")
	assert_eq(a, b, "canonicalize_path should fold case and normalize slashes")
	assert_eq(a, "res://foo/bar.gd")
	assert_eq(Obfuscation.canonicalize_path(a), a, "canonicalize_path should be idempotent")


func test_editor_plugin_classdb_and_export_pipeline_hooks() -> void:
	assert_has_method(Obfuscation, "output_artifact_path")
	assert_has_method(Obfuscation, "inject_into_pack_tree")
	assert_has_method(Obfuscation, "write_obfuscated_tree")
	assert_has_method(Obfuscation, "write_evidence")

	if OS.has_feature("editor"):
		assert_true(ClassDB.class_exists("EditorPlugin"), "EditorPlugin should exist in editor builds")
		assert_true(ClassDB.class_exists("EditorExportPlugin"), "EditorExportPlugin should exist in editor builds")
	else:
		pass_test("Non-editor build; editor plugin ClassDB checks skipped.")
