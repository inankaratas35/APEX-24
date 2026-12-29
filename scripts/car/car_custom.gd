class_name CarCustom
extends RefCounted
## A player's car design: what it is made of, how it is checked and where it is kept.
## Designs also arrive from other players, so everything passes through `sanitize`.

const PATH := "user://custom_car.cfg"
const PATTERNS := ["pattern_stripes", "pattern_diagonal", "pattern_split", "pattern_carbon", "pattern_chevrons", "pattern_neon"]
const FINISHES := ["finish_gloss", "finish_matte", "finish_carbon", "finish_chrome"]
const AEROS := ["aero_balanced", "aero_downforce", "aero_low_drag"]
## Grip against top speed: multipliers on downforce and drag.
const AERO_DOWNFORCE := [1.0, 1.12, 0.88]
const AERO_DRAG := [1.0, 1.10, 0.88]
const TAG_LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZÇĞİÖŞÜ0123456789"
const COLOURS: Array[Color] = [Color("e10600"), Color("ff7a00"), Color("ffd200"), Color("39ff14"), Color("00a35a"), Color("00d2be"),
	Color("20c0ff"), Color("0067ff"), Color("0a1445"), Color("6a2cff"), Color("ff5fbf"), Color("ffffff"), Color("b9c0c6"), Color("55585f"),
	Color("101012"), Color("c9a227")]
const COLOUR_KEYS := ["primary", "secondary", "accent", "rim", "helmet", "helmet_trim"]

static func defaults() -> Dictionary:
	return {"custom": false, "pattern": 0, "finish": 0, "number": 0, "tag": "", "aero": 0,
		"primary": Color("e10600"), "secondary": Color("101012"), "accent": Color("ffd200"), "rim": Color("55585f"),
		"helmet": Color("ffffff"), "helmet_trim": Color("e10600")}

static func clean_tag(text: String) -> String:
	var out := ""
	for letter in text.to_upper():
		if TAG_LETTERS.contains(letter) and out.length() < 3:
			out += letter
	return out

## A complete, in-range design from anything at all.
static func sanitize(data: Variant) -> Dictionary:
	var out := defaults()
	if not data is Dictionary:
		return out
	var given: Dictionary = data
	if given.get("custom") is bool:
		out["custom"] = given["custom"]
	for spec in [["pattern", PATTERNS.size() - 1], ["finish", FINISHES.size() - 1], ["aero", AEROS.size() - 1], ["number", 99]]:
		var value: Variant = given.get(spec[0])
		if value is int or value is float:
			out[spec[0]] = clampi(int(value), 0, spec[1])
	if given.get("tag") is String:
		out["tag"] = clean_tag(given["tag"])
	for key: String in COLOUR_KEYS:
		if given.get(key) is Color:
			var colour: Color = given[key]
			out[key] = Color(clampf(colour.r, 0.0, 1.0), clampf(colour.g, 0.0, 1.0), clampf(colour.b, 0.0, 1.0))
	return out

static func load_file(path: String = PATH) -> Dictionary:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return defaults()
	var data := {}
	for key: String in defaults():
		if file.has_section_key("car", key):
			data[key] = file.get_value("car", key)
	return sanitize(data)

static func save_file(data: Dictionary, path: String = PATH) -> bool:
	var file := ConfigFile.new()
	var clean := sanitize(data)
	for key: String in clean:
		file.set_value("car", key, clean[key])
	return file.save(path) == OK
