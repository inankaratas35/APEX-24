class_name TracksData
extends RefCounted
## Ten original circuits. "points" are control points (x, elevation, z) of a closed Catmull-Rom spline.

const WEATHER: Array[String] = ["sunny", "overcast", "rain", "dynamic", "night"]

const TRACKS: Array[Dictionary] = [
	{"id": "schwarzwald", "name": "Schwarzwald Ring", "biome": "pine", "width": 14.0, "bank": 0.05, "weather": "rain",
	"points": [Vector3(0,0,0), Vector3(260,0,0), Vector3(470,2,30), Vector3(560,5,150), Vector3(500,9,260), Vector3(580,12,380), Vector3(520,14,500), Vector3(360,12,520), Vector3(250,8,440), Vector3(120,6,500), Vector3(-80,8,560), Vector3(-260,10,500), Vector3(-300,7,370), Vector3(-200,4,280), Vector3(-330,3,190), Vector3(-360,1,60), Vector3(-220,0,0)]},
	{"id": "monte_azur", "name": "Monte Azur", "biome": "coast", "width": 12.0, "bank": 0.02, "weather": "sunny", "tunnel": [0.52, 0.62],
	"points": [Vector3(0,1,0), Vector3(220,1,0), Vector3(330,3,60), Vector3(330,8,190), Vector3(420,14,270), Vector3(390,18,380), Vector3(270,16,390), Vector3(190,12,310), Vector3(60,10,330), Vector3(-40,8,420), Vector3(-180,6,400), Vector3(-200,4,290), Vector3(-110,3,230), Vector3(-160,2,130), Vector3(-260,1,70), Vector3(-200,1,0)]},
	{"id": "al_sahra", "name": "Al-Sahra Night", "biome": "desert", "width": 15.0, "bank": 0.03, "weather": "night",
	"points": [Vector3(0,0,0), Vector3(380,0,0), Vector3(520,0,40), Vector3(500,0,150), Vector3(330,1,160), Vector3(270,2,260), Vector3(400,3,350), Vector3(520,3,460), Vector3(420,2,560), Vector3(180,1,520), Vector3(80,1,380), Vector3(-90,0,390), Vector3(-200,0,500), Vector3(-330,0,420), Vector3(-260,0,260), Vector3(-350,0,130), Vector3(-300,0,10)]},
	{"id": "kyoto", "name": "Kyoto Driftway", "biome": "sakura", "width": 12.5, "bank": 0.04, "weather": "overcast",
	"points": [Vector3(-150,6,-90), Vector3(0,9,0), Vector3(150,6,90), Vector3(300,2,150), Vector3(430,0,80), Vector3(440,0,-60), Vector3(320,0,-150), Vector3(170,0,-105), Vector3(0,0,0), Vector3(-160,0,105), Vector3(-300,1,160), Vector3(-430,2,70), Vector3(-430,3,-70), Vector3(-300,4,-150)]},
	{"id": "alps", "name": "Alps Summit", "biome": "alpine", "width": 13.0, "bank": 0.06, "weather": "dynamic",
	"points": [Vector3(0,0,0), Vector3(200,4,0), Vector3(380,16,50), Vector3(450,28,170), Vector3(390,36,240), Vector3(250,40,200), Vector3(200,45,290), Vector3(330,54,380), Vector3(300,62,490), Vector3(130,58,500), Vector3(40,48,390), Vector3(-90,40,420), Vector3(-240,32,480), Vector3(-330,24,380), Vector3(-220,18,270), Vector3(-280,10,140), Vector3(-200,3,20)]},
	{"id": "strada", "name": "Strada Veloce", "biome": "park", "width": 15.0, "bank": 0.03, "weather": "sunny",
	"points": [Vector3(0,0,0), Vector3(350,0,0), Vector3(700,0,0), Vector3(800,0,40), Vector3(790,0,120), Vector3(840,0,200), Vector3(800,0,310), Vector3(680,0,360), Vector3(420,0,330), Vector3(200,0,370), Vector3(-100,0,480), Vector3(-330,0,470), Vector3(-430,0,350), Vector3(-380,0,200), Vector3(-430,0,80), Vector3(-320,0,0)]},
	{"id": "neo_tokyo", "name": "Neo Tokyo Bay", "biome": "city", "width": 14.0, "bank": 0.02, "weather": "rain", "bridge": [0.40, 0.56],
	"points": [Vector3(0,2,0), Vector3(300,2,0), Vector3(440,2,70), Vector3(430,2,180), Vector3(520,4,270), Vector3(500,12,400), Vector3(350,20,450), Vector3(100,20,440), Vector3(-80,12,430), Vector3(-170,4,340), Vector3(-90,2,240), Vector3(-200,2,180), Vector3(-350,2,230), Vector3(-430,2,130), Vector3(-340,2,0), Vector3(-170,2,-30)]},
	{"id": "canyon", "name": "Canyon Apex", "biome": "canyon", "width": 13.5, "bank": 0.07, "weather": "sunny", "sunset": true,
	"points": [Vector3(0,10,0), Vector3(240,6,-20), Vector3(400,0,60), Vector3(380,14,200), Vector3(470,26,320), Vector3(360,18,430), Vector3(200,6,370), Vector3(90,20,450), Vector3(-60,30,520), Vector3(-230,22,450), Vector3(-200,8,320), Vector3(-320,0,230), Vector3(-380,12,100), Vector3(-280,20,0), Vector3(-140,16,30)]},
	{"id": "moorland", "name": "Moorland GP", "biome": "moor", "width": 15.0, "bank": 0.04, "weather": "dynamic",
	"points": [Vector3(0,0,0), Vector3(280,0,10), Vector3(470,1,90), Vector3(560,3,240), Vector3(500,4,390), Vector3(350,3,420), Vector3(260,2,340), Vector3(130,1,340), Vector3(50,2,450), Vector3(-110,4,540), Vector3(-290,5,500), Vector3(-380,3,360), Vector3(-300,2,240), Vector3(-380,1,110), Vector3(-280,0,0)]},
	{"id": "serra", "name": "Serra Ridge", "biome": "jungle", "width": 14.0, "bank": 0.11, "weather": "dynamic",
	"points": [Vector3(0,18,0), Vector3(230,14,0), Vector3(340,6,80), Vector3(300,0,180), Vector3(180,2,190), Vector3(120,8,280), Vector3(210,12,370), Vector3(330,16,420), Vector3(280,22,520), Vector3(90,20,510), Vector3(-20,12,400), Vector3(-30,6,280), Vector3(-160,4,250), Vector3(-280,10,330), Vector3(-380,16,240), Vector3(-330,22,90), Vector3(-200,21,10)]},
]

static func get_track(index: int) -> Dictionary:
	return TRACKS[clampi(index, 0, TRACKS.size() - 1)]
