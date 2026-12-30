class_name RosterData
extends RefCounted
## 12 invented teams and 24 invented drivers, none modelled on a real one. Colours are primary / secondary / accent.
## "perf" scales engine power and grip (ignored when Equal Performance is on).

const TEAMS: Array[Dictionary] = [
	{"id": "lorraro", "name": "Kestrel Dynamics", "primary": Color("00875a"), "secondary": Color("f4f4ee"), "accent": Color("111111"), "perf": 1.000, "sponsor": "LUMEN FUELS"},
	{"id": "meredes", "name": "Nordhavn Racing", "primary": Color("4b1d6b"), "secondary": Color("f5b700"), "accent": Color("ffffff"), "perf": 0.996, "sponsor": "TIDEBANK"},
	{"id": "radball", "name": "Solaris Motorsport", "primary": Color("f2c200"), "secondary": Color("141414"), "accent": Color("ffffff"), "perf": 0.998, "sponsor": "VOLTA CELLS"},
	{"id": "mcloran", "name": "Ironclad GP", "primary": Color("3a3f47"), "secondary": Color("ff5a1f"), "accent": Color("f2f2f2"), "perf": 1.002, "sponsor": "FERRO STEEL"},
	{"id": "marton", "name": "Meridian Works", "primary": Color("9b1030"), "secondary": Color("f3e9d2"), "accent": Color("14100f"), "perf": 0.988, "sponsor": "NIMBUS"},
	{"id": "alpino", "name": "Tidewater Racing", "primary": Color("008c99"), "secondary": Color("06283d"), "accent": Color("ff8a65"), "perf": 0.980, "sponsor": "MOSSLAND"},
	{"id": "willioms", "name": "Borealis Engineering", "primary": Color("eef1f5"), "secondary": Color("d81e5b"), "accent": Color("1b1b1e"), "perf": 0.982, "sponsor": "HEXANET"},
	{"id": "haaz", "name": "Copperline", "primary": Color("b4652a"), "secondary": Color("17120f"), "accent": Color("7fd1b9"), "perf": 0.978, "sponsor": "KORVA TOOLS"},
	{"id": "vkarb", "name": "Veridian", "primary": Color("7ccf2b"), "secondary": Color("12261a"), "accent": Color("ffffff"), "perf": 0.983, "sponsor": "PINEGATE"},
	{"id": "zouber", "name": "Halcyon GP", "primary": Color("3fa7ff"), "secondary": Color("10204a"), "accent": Color("ffd447"), "perf": 0.976, "sponsor": "ASTRID AIR"},
	{"id": "audix", "name": "Obsidian Racing", "primary": Color("0d0d10"), "secondary": Color("7b2cff"), "accent": Color("00e5c0"), "perf": 0.981, "sponsor": "OPALINE"},
	{"id": "cadillak", "name": "Marlin Autosport", "primary": Color("e8488b"), "secondary": Color("14213d"), "accent": Color("ffffff"), "perf": 0.977, "sponsor": "QUILLPAY"},
]

const DRIVERS: Array[Dictionary] = [
	{"number": 8, "name": "Rémi Falquet", "team": "lorraro", "helmet": 0, "helmet_color": Color("ffffff"), "skill": 0.985},
	{"number": 21, "name": "Dario Ventresca", "team": "lorraro", "helmet": 1, "helmet_color": Color("ff6a00"), "skill": 0.985},
	{"number": 17, "name": "Owen Harrowgate", "team": "meredes", "helmet": 2, "helmet_color": Color("d6ff00"), "skill": 0.975},
	{"number": 38, "name": "Matteo Quellari", "team": "meredes", "helmet": 3, "helmet_color": Color("ff2d95"), "skill": 0.955},
	{"number": 25, "name": "Jonas Brekkeland", "team": "radball", "helmet": 0, "helmet_color": Color("0047ab"), "skill": 1.000},
	{"number": 52, "name": "Kenji Morozawa", "team": "radball", "helmet": 1, "helmet_color": Color("f0f0f0"), "skill": 0.950},
	{"number": 9, "name": "Elias Thorvald", "team": "mcloran", "helmet": 2, "helmet_color": Color("c40000"), "skill": 0.988},
	{"number": 66, "name": "Rafael Ibarra", "team": "mcloran", "helmet": 3, "helmet_color": Color("20c0ff"), "skill": 0.982},
	{"number": 29, "name": "Nuno Valdaria", "team": "marton", "helmet": 0, "helmet_color": Color("ffb000"), "skill": 0.978},
	{"number": 41, "name": "Felix Grünwald", "team": "marton", "helmet": 1, "helmet_color": Color("101010"), "skill": 0.940},
	{"number": 72, "name": "Arjun Mehra", "team": "alpino", "helmet": 2, "helmet_color": Color("e6e600"), "skill": 0.962},
	{"number": 15, "name": "Luka Dravic", "team": "alpino", "helmet": 3, "helmet_color": Color("00b4d8"), "skill": 0.938},
	{"number": 36, "name": "Samir Belkacem", "team": "willioms", "helmet": 0, "helmet_color": Color("1b2a6b"), "skill": 0.972},
	{"number": 58, "name": "Pietro Sarrano", "team": "willioms", "helmet": 1, "helmet_color": Color("d40000"), "skill": 0.964},
	{"number": 90, "name": "Cole Whitaker", "team": "haaz", "helmet": 2, "helmet_color": Color("ffdd00"), "skill": 0.958},
	{"number": 13, "name": "Anders Nyquist", "team": "haaz", "helmet": 3, "helmet_color": Color("2244ff"), "skill": 0.950},
	{"number": 46, "name": "Mateus Coelho", "team": "vkarb", "helmet": 0, "helmet_color": Color("111111"), "skill": 0.957},
	{"number": 74, "name": "Baran Öztan", "team": "vkarb", "helmet": 1, "helmet_color": Color("ffffff"), "skill": 0.952},
	{"number": 83, "name": "Julien Kerbrat", "team": "zouber", "helmet": 2, "helmet_color": Color("0a7cff"), "skill": 0.962},
	{"number": 19, "name": "Viktor Lindqvist", "team": "zouber", "helmet": 3, "helmet_color": Color("ff0040"), "skill": 0.945},
	{"number": 34, "name": "Diego Almarza", "team": "audix", "helmet": 0, "helmet_color": Color("002d80"), "skill": 0.955},
	{"number": 61, "name": "Yan Zhelev", "team": "audix", "helmet": 1, "helmet_color": Color("ff4fa0"), "skill": 0.940},
	{"number": 96, "name": "Callum Redfern", "team": "cadillak", "helmet": 2, "helmet_color": Color("00d26a"), "skill": 0.953},
	{"number": 28, "name": "Hiro Tanabe", "team": "cadillak", "helmet": 3, "helmet_color": Color("d00000"), "skill": 0.956},
]

static func driver(index: int) -> Dictionary:
	return DRIVERS[clampi(index, 0, DRIVERS.size() - 1)]

static func team(team_id: String) -> Dictionary:
	for t in TEAMS:
		if t["id"] == team_id:
			return t
	return TEAMS[0]

static func team_of(index: int) -> Dictionary:
	return team(driver(index)["team"])

static func short_code(index: int) -> String:
	var parts: PackedStringArray = String(driver(index)["name"]).split(" ")
	return parts[parts.size() - 1].substr(0, 3).to_upper()
