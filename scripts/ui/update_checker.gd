class_name UpdateChecker
extends Node
## Non-blocking check of the latest GitHub release.  Any failure is silently ignored.

signal result(newer_version: String, url: String)

func check() -> void:
	var request := HTTPRequest.new()
	request.timeout = 8.0
	add_child(request)
	request.request_completed.connect(_on_done)
	request.request(GameConfig.latest_release_url(), ["Accept: application/vnd.github+json", "User-Agent: game-update-check"])

static func is_newer(remote: String, local: String) -> bool:
	var a := remote.trim_prefix("v").split(".")
	var b := local.trim_prefix("v").split(".")
	for i in 3:
		var x := int(a[i]) if i < a.size() else 0
		var y := int(b[i]) if i < b.size() else 0
		if x != y:
			return x > y
	return false

func _on_done(status: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if status != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if parsed is Dictionary:
		var tag := String(parsed.get("tag_name", ""))
		if tag != "" and is_newer(tag, GameConfig.version()):
			result.emit(tag, String(parsed.get("html_url", "")))
		else:
			result.emit("", "")
