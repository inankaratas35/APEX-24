class_name RosterData
extends RefCounted
## 12 parody teams and 24 drivers. Colours are primary / secondary / accent.
## "perf" scales engine power and grip (ignored when Equal Performance is on).

const TEAMS: Array[Dictionary] = [
	{"id": "lorraro", "name": "Lorraro", "primary": Color("b80f14"), "secondary": Color("ffd200"), "accent": Color("ffffff"), "perf": 1.000, "sponsor": "VELOCE OIL"},
	{"id": "meredes", "name": "Meredes", "primary": Color("b9c0c6"), "secondary": Color("0b0b0d"), "accent": Color("00d2be"), "perf": 0.996, "sponsor": "PETRONIX"},
	{"id": "radball", "name": "Rad Ball", "primary": Color("0a1445"), "secondary": Color("c8102e"), "accent": Color("ffcc00"), "perf": 0.998, "sponsor": "ZAP ENERGY"},
	{"id": "mcloran", "name": "McLoran", "primary": Color("ff7a00"), "secondary": Color("15161a"), "accent": Color("47c7fc"), "perf": 1.002, "sponsor": "CHROMA"},
	{"id": "marton", "name": "Aston Marton", "primary": Color("00594f"), "secondary": Color("0a2e29"), "accent": Color("cedc00"), "perf": 0.988, "sponsor": "ARAMKO"},
	{"id": "alpino", "name": "Alpino", "primary": Color("0067ff"), "secondary": Color("ff5fbf"), "accent": Color("ffffff"), "perf": 0.980, "sponsor": "BWTX"},
	{"id": "willioms", "name": "Willioms", "primary": Color("1438a6"), "secondary": Color("f2f4f8"), "accent": Color("00a3e0"), "perf": 0.982, "sponsor": "DURASELL"},
	{"id": "haaz", "name": "Haaz Racing", "primary": Color("101012"), "secondary": Color("eeeeee"), "accent": Color("e10600"), "perf": 0.978, "sponsor": "MONEYGRAMM"},
	{"id": "vkarb", "name": "V-Karb", "primary": Color("f4f6fb"), "secondary": Color("1534cc"), "accent": Color("e4002b"), "perf": 0.983, "sponsor": "KASHAPP"},
	{"id": "zouber", "name": "Zouber", "primary": Color("39ff14"), "secondary": Color("111214"), "accent": Color("ffffff"), "perf": 0.976, "sponsor": "STAKED"},
	{"id": "audix", "name": "Audix Works", "primary": Color("8f959c"), "secondary": Color("c4001a"), "accent": Color("111111"), "perf": 0.981, "sponsor": "QUATTRIX"},
	{"id": "cadillak", "name": "Cadillak GP", "primary": Color("0c0c0e"), "secondary": Color("c9a227"), "accent": Color("f5f5f5"), "perf": 0.977, "sponsor": "MOTORCITY"},
]

const DRIVERS: Array[Dictionary] = [
	{"number": 44, "name": "Lewis Hemilton", "team": "lorraro", "helmet": 0, "helmet_color": Color("e6e600"), "skill": 0.985},
	{"number": 16, "name": "Charles Leclarc", "team": "lorraro", "helmet": 1, "helmet_color": Color("ffffff"), "skill": 0.985},
	{"number": 63, "name": "George Rassell", "team": "meredes", "helmet": 2, "helmet_color": Color("1b2a6b"), "skill": 0.975},
	{"number": 12, "name": "Kimi Antinelli", "team": "meredes", "helmet": 3, "helmet_color": Color("20c0ff"), "skill": 0.955},
	{"number": 1, "name": "Max Verstoppen", "team": "radball", "helmet": 0, "helmet_color": Color("ff6a00"), "skill": 1.000},
	{"number": 30, "name": "Liam Lawzon", "team": "radball", "helmet": 1, "helmet_color": Color("101010"), "skill": 0.950},
	{"number": 4, "name": "Lando Noris", "team": "mcloran", "helmet": 2, "helmet_color": Color("d6ff00"), "skill": 0.988},
	{"number": 81, "name": "Oscar Pastri", "team": "mcloran", "helmet": 3, "helmet_color": Color("0a7cff"), "skill": 0.982},
	{"number": 14, "name": "Fernando Alonzo", "team": "marton", "helmet": 0, "helmet_color": Color("0047ab"), "skill": 0.978},
	{"number": 18, "name": "Lance Strol", "team": "marton", "helmet": 1, "helmet_color": Color("d40000"), "skill": 0.940},
	{"number": 10, "name": "Pierre Gazly", "team": "alpino", "helmet": 2, "helmet_color": Color("002d80"), "skill": 0.962},
	{"number": 7, "name": "Jak Duhan", "team": "alpino", "helmet": 3, "helmet_color": Color("ff2d95"), "skill": 0.938},
	{"number": 55, "name": "Karlos Seinz", "team": "willioms", "helmet": 0, "helmet_color": Color("c40000"), "skill": 0.972},
	{"number": 23, "name": "Aleks Albon", "team": "willioms", "helmet": 1, "helmet_color": Color("ff4fa0"), "skill": 0.964},
	{"number": 31, "name": "Esteban Okon", "team": "haaz", "helmet": 2, "helmet_color": Color("ff0040"), "skill": 0.958},
	{"number": 87, "name": "Oli Berman", "team": "haaz", "helmet": 3, "helmet_color": Color("ffffff"), "skill": 0.950},
	{"number": 22, "name": "Yuki Sunoda", "team": "vkarb", "helmet": 0, "helmet_color": Color("f0f0f0"), "skill": 0.957},
	{"number": 6, "name": "İsak Hacar", "team": "vkarb", "helmet": 1, "helmet_color": Color("2244ff"), "skill": 0.952},
	{"number": 27, "name": "Niko Hülken", "team": "zouber", "helmet": 2, "helmet_color": Color("111111"), "skill": 0.962},
	{"number": 5, "name": "Gabo Borto", "team": "zouber", "helmet": 3, "helmet_color": Color("ffdd00"), "skill": 0.945},
	{"number": 77, "name": "Valteri Botas", "team": "audix", "helmet": 0, "helmet_color": Color("00b4d8"), "skill": 0.955},
	{"number": 47, "name": "Mik Şumi", "team": "audix", "helmet": 1, "helmet_color": Color("d00000"), "skill": 0.940},
	{"number": 11, "name": "Sercio Peres", "team": "cadillak", "helmet": 2, "helmet_color": Color("ff0090"), "skill": 0.953},
	{"number": 3, "name": "Dani Rikardo", "team": "cadillak", "helmet": 3, "helmet_color": Color("ffb000"), "skill": 0.956},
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
