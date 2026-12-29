class_name PitBeacon
extends Node3D
## Shows the player's own stall: a floor highlight, a tall light and a bouncing arrow.

var _pillar: MeshInstance3D
var _arrow: Node3D
var _words: Label3D
var _floor: MeshInstance3D
var _clock := 0.0

func setup(color: Color) -> void:
	var tint := color.lerp(Color(0.2, 0.95, 1.0), 0.6)
	_floor = _flat(PlaneMesh.new(), Color(tint.r, tint.g, tint.b, 0.35))
	(_floor.mesh as PlaneMesh).size = Vector2(2.9, 6.6)
	_floor.position.y = 0.05
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.9
	shaft.bottom_radius = 0.9
	shaft.height = 4.0
	shaft.radial_segments = 20
	shaft.cap_top = false
	shaft.cap_bottom = false
	_pillar = _flat(shaft, Color(tint.r, tint.g, tint.b, 0.14))
	_pillar.position.y = 2.0
	_arrow = Node3D.new()
	add_child(_arrow)
	var head := CylinderMesh.new()
	head.top_radius = 0.45
	head.bottom_radius = 0.0
	head.height = 0.55
	var stem := BoxMesh.new()
	stem.size = Vector3(0.26, 0.55, 0.26)
	for entry in [[head, 0.0], [stem, 0.52]]:
		var mi := MeshInstance3D.new()
		mi.mesh = entry[0]
		mi.material_override = SignBuilder.glow(Color(1.0, 0.72, 0.05), 1.5)
		mi.position.y = entry[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arrow.add_child(mi)
	_words = Label3D.new()
	_words.text = Loc.t("pit_box_here")
	_words.font_size = 90
	_words.pixel_size = 0.005
	_words.outline_size = 24
	_words.modulate = Color(1.5, 1.5, 1.5)
	_words.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_words.position.y = 3.9
	add_child(_words)
	visible = false

func _flat(mesh: Mesh, color: Color) -> MeshInstance3D:
	var m := SignBuilder.glow(color)
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## `guiding`: on the way to the box.  While the crew works only the floor stays lit.
func show_for(guiding: bool, working: bool) -> void:
	visible = guiding or working
	_pillar.visible = guiding
	_arrow.visible = guiding
	_words.visible = guiding

func _process(delta: float) -> void:
	_clock += delta
	_arrow.position.y = 2.5 + 0.3 * absf(sin(_clock * 4.0))
	_arrow.rotation.y += delta * 2.0
