extends AutoworkTest

const RESTORE_SETTINGS := [
	"obfuscation/copyright/author",
	"obfuscation/copyright/license",
	"obfuscation/copyright/text",
	"obfuscation/copyright/shard_count",
	"obfuscation/scripts/inject_ck",
	"obfuscation/scripts/inject_copyright",
	"obfuscation/scripts/minify",
	"obfuscation/scripts/comment_lattice",
	"obfuscation/scripts/comment_decoys",
	"obfuscation/pack/scramble_names",
	"obfuscation/scripts/rename_identifiers",
]

var _saved_settings: Dictionary = {}


func _before_all() -> void:
	for key in RESTORE_SETTINGS:
		_saved_settings[key] = ProjectSettings.get_setting(key)
	Obfuscation.generate_identity("script_pub", "script_proj")


func _after_each() -> void:
	for key in _saved_settings:
		ProjectSettings.set_setting(key, _saved_settings[key])


func _after_all() -> void:
	for key in _saved_settings:
		ProjectSettings.set_setting(key, _saved_settings[key])
	if OS.has_feature("editor"):
		Obfuscation.clear_identity()


func test_derive_seed_and_seed_matches() -> void:
	var seed_a := Obfuscation.derive_seed("res://Scripts/Player.GD")
	var seed_b := Obfuscation.derive_seed("res://scripts\\player.gd")
	var seed_c := Obfuscation.derive_seed("res://scripts/enemy.gd")

	assert_eq(seed_a, seed_b, "derive_seed should be case-insensitive and slash-normalized")
	assert_ne(seed_a, seed_c, "Distinct paths should derive distinct seeds")

	var bytes := Obfuscation.derive_seed_bytes("res://scripts/player.gd")
	assert_eq(bytes.size(), 8, "derive_seed_bytes should return 8 bytes")
	assert_eq(bytes, Obfuscation.derive_seed_bytes("res://Scripts/Player.GD"))

	assert_true(Obfuscation.seed_matches("res://scripts/player.gd", seed_a))
	assert_true(Obfuscation.seed_matches("RES://SCRIPTS/PLAYER.GD", seed_a))
	assert_false(Obfuscation.seed_matches("res://scripts/enemy.gd", seed_a))
	assert_false(Obfuscation.seed_matches("res://scripts/player.gd", seed_a + 1))


func test_inject_script_source_comment_lattice_mode() -> void:
	ProjectSettings.set_setting("obfuscation/scripts/comment_lattice", true)
	ProjectSettings.set_setting("obfuscation/scripts/inject_ck", true)
	ProjectSettings.set_setting("obfuscation/scripts/minify", true)

	var path := "res://scripts/hero.gd"
	var src := "extends Node\n\n# author secret comment\nvar speed := 10\nfunc _ready() -> void:\n\tpass\n"
	var injected := Obfuscation.inject_script_source(src, path)

	assert_false(injected.contains("author secret comment"), "Author comments should be stripped")
	assert_string_contains(injected, "# ~ ", "Lattice mode should emit '# ~ ' pseudo-comments")

	var expected_seed := Obfuscation.derive_seed(path)
	var seeds := Obfuscation.extract_seeds_from_source(injected)
	assert_gt(seeds.size(), 0, "extract_seeds_from_source should recover lattice seed")
	assert_true(seeds.has(expected_seed), "Extracted seeds should contain derive_seed(path)")

	var parsed := Obfuscation.parse_script_comments(injected, path)
	assert_has(parsed, "k", "Parsed lattice comments should contain 'k' slot")
	assert_eq(int(parsed["k"]), expected_seed)

	var ref_val: Variant = Obfuscation.comment_ref(injected, path, "k")
	assert_not_null(ref_val)
	assert_eq(int(ref_val), expected_seed)

	assert_null(Obfuscation.comment_ref(injected, "res://scripts/wrong.gd", "k"), "Wrong packed path must fail MAC check")
	assert_null(Obfuscation.comment_ref(injected, path, "nonexistent_slot"))
	assert_eq(Obfuscation.parse_script_comments(injected, "res://scripts/wrong.gd").size(), 0)


func test_inject_script_source_legacy_const_mode() -> void:
	ProjectSettings.set_setting("obfuscation/scripts/comment_lattice", false)
	ProjectSettings.set_setting("obfuscation/scripts/inject_ck", true)
	ProjectSettings.set_setting("obfuscation/scripts/inject_copyright", false)

	var path := "res://scripts/legacy.gd"
	var src := "extends Node\n\nfunc _ready() -> void:\n\tpass\n"
	var injected := Obfuscation.inject_script_source(src, path)
	assert_string_contains(injected, "const _CK", "Legacy mode should inject const _CK")

	var seeds := Obfuscation.extract_seeds_from_source(injected)
	assert_true(seeds.has(Obfuscation.derive_seed(path)))

	var subclass_src := "extends \"res://scripts/base.gd\"\n\nfunc helper() -> void:\n\tpass\n"
	var subclass_out := Obfuscation.inject_script_source(subclass_src, "res://scripts/child.gd")
	assert_false(subclass_out.contains("const _CK"), "Subclass extending a project script should not redeclare _CK")


func test_scramble_identifier_and_output_path() -> void:
	var id_a := Obfuscation.scramble_identifier("player_health")
	var id_b := Obfuscation.scramble_identifier("player_health")
	var id_c := Obfuscation.scramble_identifier("enemy_damage")

	assert_string_starts_with(id_a, "_")
	assert_eq(id_a.length(), 13, "Scrambled identifier should be '_' + 12 hex chars")
	assert_eq(id_a, id_b, "scramble_identifier should be deterministic for an identity")
	assert_ne(id_a, id_c)

	var logical := "res://.obfuscation/claimkey.png"
	var scrambled := Obfuscation.scramble_output_path(logical)
	assert_string_starts_with(scrambled, "res://")
	assert_string_ends_with(scrambled, ".png")
	assert_false(scrambled.contains("claimkey"), "Original filename should not appear in scrambled path")
	assert_eq(scrambled, Obfuscation.scramble_output_path("RES://.Obfuscation/ClaimKey.PNG"))

	ProjectSettings.set_setting("obfuscation/pack/scramble_names", false)
	assert_eq(Obfuscation.output_artifact_path(logical), logical)

	ProjectSettings.set_setting("obfuscation/pack/scramble_names", true)
	assert_eq(Obfuscation.output_artifact_path(logical), scrambled)


func test_collect_and_scramble_script_source() -> void:
	ProjectSettings.set_setting("obfuscation/pack/scramble_names", true)
	ProjectSettings.set_setting("obfuscation/scripts/comment_lattice", false)

	var src := "extends Node\n\nvar custom_counter := 0\nfunc increment_counter() -> int:\n\tcustom_counter += 1\n\treturn custom_counter\nfunc _ready() -> void:\n\tprint(\"increment_counter\")\n\tincrement_counter()\n"
	var idents := Obfuscation.collect_script_identifiers(src)
	assert_true(idents.has("custom_counter"), "User var should be collected")
	assert_true(idents.has("increment_counter"), "User func should be collected")
	assert_false(idents.has("_ready"), "Engine virtual _ready must not be collected")
	assert_false(idents.has("Node"), "ClassDB type Node must not be collected")

	var scrambled := Obfuscation.scramble_script_source(src, "res://scripts/counter.gd")
	var expected_fn := Obfuscation.scramble_identifier("increment_counter")
	var expected_var := Obfuscation.scramble_identifier("custom_counter")
	assert_false(scrambled.contains("func increment_counter"), "Original func name should be rewritten")
	assert_false(scrambled.contains("var custom_counter"), "Original var name should be rewritten")
	assert_string_contains(scrambled, expected_fn)
	assert_string_contains(scrambled, expected_var)
	assert_string_contains(scrambled, "extends Node")
	assert_string_contains(scrambled, "func _ready")
	assert_string_contains(scrambled, "print(\"increment_counter\")", "Plain UI string literals should be preserved")


func test_copyright_lattice_shards_and_reconstruction() -> void:
	ProjectSettings.set_setting("obfuscation/copyright/author", "Blazium Studio")
	ProjectSettings.set_setting("obfuscation/copyright/license", "MIT")
	ProjectSettings.set_setting("obfuscation/copyright/text", "All rights reserved.")
	ProjectSettings.set_setting("obfuscation/copyright/shard_count", 4)
	ProjectSettings.set_setting("obfuscation/scripts/comment_lattice", true)

	assert_eq(Obfuscation.get_copyright_canonical(), "Blazium Studio|MIT|All rights reserved.")
	var b64 := Obfuscation.get_copyright_base64()
	assert_gt(b64.length(), 0)

	var h := Obfuscation.copyright_hash()
	assert_eq(h.size(), 32)
	assert_true(Obfuscation.copyright_hash_matches(h))
	var bad_hash := h.duplicate()
	bad_hash[0] = (bad_hash[0] + 1) % 256
	assert_false(Obfuscation.copyright_hash_matches(bad_hash))

	var shards := Obfuscation.split_copyright_shards()
	assert_eq(shards.size(), 4)

	var sources := PackedStringArray()
	for i in range(40):
		var p := "res://scripts/shard_%02d.gd" % i
		sources.append(Obfuscation.inject_copyright_source("extends Node\nfunc _ready():\n\tpass\n", p))

	var collected := Obfuscation.collect_copyright_shards(sources)
	assert_ge(collected.size(), 4, "Should collect copyright shards from injected scripts")

	var reconstructed := Obfuscation.reconstruct_copyright(collected)
	assert_eq(reconstructed, "Blazium Studio|MIT|All rights reserved.")

	var partial := [collected[0]]
	assert_eq(Obfuscation.reconstruct_copyright(partial), "", "Incomplete shard set must fail reconstruction")
