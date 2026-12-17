extends RefCounted

const Store := preload("res://scripts/checkpoint_store.gd")
const CURRENT := 2
const KIND := "yggdrasil.run"

static func encode(state: Dictionary) -> String:
	return JSON.stringify({"format": CURRENT, "kind": KIND, "state": state})

# Preserve the exact original bytes before replacing a legacy envelope.
# Separate snapshots of expedition battles keep their own schema.
static func decode(path: String, raw: String) -> Dictionary:
	var shell: Variant = JSON.parse_string(raw)
	if not shell is Dictionary or not shell.get("state") is Dictionary:
		return {}
	var version: Variant = shell.get("format")
	if typeof(version) not in [TYPE_INT, TYPE_FLOAT] or (version != 1 and version != CURRENT):
		return {}
	if version == 1:
		var backup := path + ".v1." + raw.sha256_text() + ".bak"
		if not FileAccess.file_exists(backup) and not Store.write_sync(backup,raw):
			return {}
		if FileAccess.get_file_as_string(backup) != raw:
			return {}
		shell.kind = KIND
		shell.format = CURRENT
	return shell.state if shell.get("kind") == KIND else {}
