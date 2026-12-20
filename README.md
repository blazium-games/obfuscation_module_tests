# obfuscation_module_tests

<p align="center"><img src=".github/readme/card.png" width="100%" alt="Obfuscation module tests for Blazium Engine"></p>

**Obfuscation:** Marks builds with an identity and copyright claim and scans files for that evidence later.

Main classes: `Obfuscation`, `ObfuscationKey`, `ObfuscationClaim`, `ObfuscationScan`.

## Watch it run

<a href="https://github.com/blazium-games/blazium-assets/blob/main/Marketing/Videos/modules/module-obfuscation-walkthrough.mp4"><img src=".github/readme/results.png" width="100%" alt="The Obfuscation tests running on Blazium 0.9.83"></a>

Recorded on 2026-12-19 with the released Blazium 0.9.83 editor for Windows (Godot 4.8 line): **22 tests, 272 checks, none failing.** [Watch the walkthrough](https://github.com/blazium-games/blazium-assets/blob/main/Marketing/Videos/modules/module-obfuscation-walkthrough.mp4) (28 s). It shows the test files, the code of one test and the real run, with nothing typed by hand.

Run the same tests yourself from this folder. The [Blazium CLI](https://blazium.app/download/cli) downloads the exact editor version and gives you its path, so you test on the same build as the recording:

```bash
blazium-cli install 0.9.83
"$(blazium-cli editors path 0.9.83)" --headless --editor --path . -s run_tests.gd
```

In PowerShell:

```powershell
blazium-cli install 0.9.83
& (blazium-cli editors path 0.9.83) --headless --editor --path . -s run_tests.gd
```

To try another build, install it by version number (`blazium-cli install <version>`) and pass that number to `editors path`. `blazium-cli editors` lists what you have installed.

`--editor` is needed because the module registers editor-only classes.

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
