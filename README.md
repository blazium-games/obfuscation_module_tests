# obfuscation_module_tests

Autowork test suite for the Blazium `obfuscation` module.

## Supported Engine Branches

- `blazium-dev` (Blazium 4.3)
- `blazium_4.8` (Blazium 4.8)

## Test Coverage

| Test Suite | Coverage Area |
| --- | --- |
| `tests/test_classes_and_settings.gd` | `Obfuscation` singleton & `ClassDB` registration (`ObfuscationClaim`, `ObfuscationScan`, `ObfuscationKey`), `MarkKind` enum constants, resource defaults, all 21 `obfuscation/*` ProjectSettings defaults, `is_enabled()`, `watermark_strength()`, `canonicalize_path()`, editor plugin ClassDB checks |
| `tests/test_identity_and_seal.gd` | `generate_identity()`, `load_identity()`, `clear_identity()`, `has_identity()`, `get_owner_id()`, `get_project_id()`, `get_public_key()`, `export_public_key()` / `import_public_key()`, `generate_seal_image()`, `save_seal_image()`, `decode_seal_image()`, `decode_seal_file()`, `verify_seal()`, wrong-key & tamper/invalid-input rejection |
| `tests/test_scripts_and_copyright.gd` | `derive_seed()` / `derive_seed_bytes()` / `seed_matches()`, `inject_script_source()` (comment-lattice & legacy `const _CK` modes), `extract_seeds_from_source()`, `parse_script_comments()`, `comment_ref()`, `collect_script_identifiers()`, `scramble_identifier()`, `scramble_output_path()`, `output_artifact_path()`, `scramble_script_source()`, copyright lattice sharding, hash validation, and reconstruction |
| `tests/test_media_tree_and_scan.gd` | `can_watermark_image()`, `watermark_image()` / `extract_image_watermark()`, `watermark_pcm()` / `extract_pcm_watermark()`, `watermark_stream()` / `extract_stream_watermark()`, `embed_spectrogram()` / `preview_spectrogram()`, `scan_image()`, `scan_stream()`, `scan_script()`, `write_obfuscated_tree()`, `scan_path()`, `write_evidence()` (JSON & Markdown), invalid-input rejection |

## Running Locally

```bash
blazium --headless --editor --path . -s run_tests.gd
```

With JUnit output:

```bash
blazium --headless --editor --path . -s run_tests.gd --aw-junit=results/junit.xml
```
