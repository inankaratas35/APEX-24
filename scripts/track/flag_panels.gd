class_name FlagPanels
extends Node3D
## Lamp boards beside the track.  Each shows the flag flown in its own sector.

const SPACING := 350.0
const DARK := Color(0.02, 0.02, 0.025)
const YELLOW := Color(1.0, 0.78, 0.0)
const GREEN := Color(0.05, 1.0, 0.25)
const RED := Color(1.0, 0.04, 0.02)
const GREEN_SHOWN := 4.0

var materials: Array[StandardMaterial3D] = []      # one per sector
var _was: Array = [0, 0, 0]
var _green: Array = [0.0, 0.0, 0.0]
var _clock := 0.0

func build(track: TrackGenerator) -> void:
	materials.clear()
	for sector in 3:
		var m := StandardMaterial3D.new()
		m.albedo_color = DARK
		m.emission_enabled = true
		m.emission = DARK
		m.roughness = 0.4
		materials.append(m)
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(0.09, 0.09, 0.1)
	var board := BoxMesh.new()
	board.size = Vector3(1.5, 0.95, 0.14)
	var face := BoxMesh.new()
	face.size = Vector3(1.32, 0.78, 0.02)
	var post := BoxMesh.new()
	post.size = Vector3(0.12, 2.0, 0.12)
	var count := maxi(int(track.length / SPACING), 6)
	for k in count:
		var s := track.length * (k + 0.5) / count
		var i := track.index_at(s)
		# On the outside of the pit side, just behind the barrier, turned to meet the drivers.
		var side := -track.pit_side
		var wall: float = (track.wall_right if side > 0.0 else track.wall_left)[i]
		var stand := Node3D.new()
		stand.position = track.point_at(s, side * (wall + 0.9))
		stand.rotation.y = track.yaw_at(s) - side * 0.45
		add_child(stand)
		var sector := clampi(int(s / track.length * 3.0), 0, 2)
		for part: Array in [[post, frame, Vector3(0, 1.0, 0)], [board, frame, Vector3(0, 2.45, 0)], [face, materials[sector], Vector3(0, 2.45, 0.08)]]:
			var mi := MeshInstance3D.new()
			mi.mesh = part[0]
			mi.material_override = part[1]
			mi.position = part[2]
			mi.visibility_range_end = 600.0
			stand.add_child(mi)

func show_state(flags: Array, phase: int, delta: float) -> void:
	_clock += delta
	var beat := fmod(_clock, 0.7) < 0.4
	for sector in 3:
		var flag: int = flags[sector]
		if flag == RaceControl.Flag.NONE and int(_was[sector]) != RaceControl.Flag.NONE and phase == RaceControl.Phase.GREEN:
			_green[sector] = GREEN_SHOWN
		_was[sector] = flag
		_green[sector] = maxf(_green[sector] - delta, 0.0)
		var colour := DARK
		if phase == RaceControl.Phase.RED:
			colour = RED
		elif phase != RaceControl.Phase.GREEN or flag != RaceControl.Flag.NONE:
			# A double yellow beats twice as fast.
			var lit := fmod(_clock, 0.35) < 0.2 if flag == RaceControl.Flag.DOUBLE_YELLOW else beat
			colour = YELLOW if lit else DARK
		elif _green[sector] > 0.0:
			colour = GREEN
		var m := materials[sector]
		m.emission = colour
		m.emission_energy_multiplier = 0.0 if colour == DARK else 3.5
