class_name GameConfig
extends RefCounted
## Static project configuration.

const GAME_TITLE := "APEX 24"
const REPO_SLUG := "inankaratas35/APEX-24"
const DEFAULT_REPO_NAME := "APEX-24"
const DEFAULT_PORT := 24240
const MAX_PLAYERS := 24
const SNAPSHOT_HZ := 30.0
const INTERP_DELAY := 0.1

static func version() -> String:
	var f := FileAccess.open("res://VERSION", FileAccess.READ)
	if f == null:
		return "0.0.0"
	return f.get_as_text().strip_edges()

static func latest_release_url() -> String:
	return "https://api.github.com/repos/%s/releases/latest" % REPO_SLUG
