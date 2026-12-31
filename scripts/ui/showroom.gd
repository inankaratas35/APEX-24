class_name Showroom
extends Node3D
## Studio scene with a turntable, used behind the menu, garage and podium.

const WALL_RADIUS := 27.0
const WALL_HEIGHT := 18.0

var turntable: Node3D
var camera: Camera3D
var car: CarVisual
var spin_speed := 0.35

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.018, 0.028)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.38, 0.48)
	env.ambient_light_energy = 0.8
	# Nothing to see, but something for paint to mirror: without it chrome turns black.
	var studio := ProceduralSkyMaterial.new()
	studio.sky_top_color = Color(0.75, 0.8, 0.95)
	studio.sky_horizon_color = Color(0.32, 0.34, 0.42)
	studio.ground_horizon_color = Color(0.12, 0.12, 0.15)
	studio.ground_bottom_color = Color(0.03, 0.03, 0.04)
	var sky := Sky.new()
	sky.sky_material = studio
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.1
	env.ssr_enabled = Settings.gfx["ssr"]
	env.ssao_enabled = Settings.gfx["ssao"]
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, 32, 0)
	key.light_energy = 1.4
	key.shadow_enabled = true
	add_child(key)
	for spec in [[Vector3(-6, 3.5, -4), Color(1.0, 0.2, 0.25)], [Vector3(6, 3.0, 2), Color(0.25, 0.6, 1.0)], [Vector3(0, 5, 6), Color(1, 1, 1)]]:
		var l := OmniLight3D.new()
		l.position = spec[0]
		l.light_color = spec[1]
		l.light_energy = 2.0
		l.omni_range = 16.0
		add_child(l)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(60, 60)
	floor_mesh.material = RoadBuilder.flat_material(Color(0.03, 0.032, 0.04), 0.42, 0.3)
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	floor_node.position.y = -0.11
	add_child(floor_node)
	# A wall round the stage, so that there is no black void behind the cars.
	var round_wall := CylinderMesh.new()
	round_wall.top_radius = WALL_RADIUS
	round_wall.bottom_radius = WALL_RADIUS
	round_wall.height = WALL_HEIGHT
	round_wall.radial_segments = 96
	round_wall.cap_top = false
	round_wall.cap_bottom = false
	var painted := ShaderMaterial.new()
	painted.shader = preload("res://shaders/studio_wall.gdshader")
	painted.set_shader_parameter("height", WALL_HEIGHT)
	round_wall.material = painted
	var wall_node := MeshInstance3D.new()
	wall_node.name = "Backdrop"
	wall_node.mesh = round_wall
	wall_node.position.y = WALL_HEIGHT * 0.5 - 0.2
	add_child(wall_node)
	turntable = Node3D.new()
	add_child(turntable)
	var disc := CylinderMesh.new()
	disc.top_radius = 3.6
	disc.bottom_radius = 3.7
	disc.height = 0.1
	disc.radial_segments = 64
	disc.material = RoadBuilder.flat_material(Color(0.06, 0.06, 0.07), 0.2, 0.7)
	var disc_node := MeshInstance3D.new()
	disc_node.name = "Disc"
	disc_node.mesh = disc
	disc_node.position.y = -0.055
	add_child(disc_node)
	camera = Camera3D.new()
	camera.fov = 42.0
	add_child(camera)
	frame(Vector3(6.2, 2.4, -6.6), Vector3(0, 0.35, 0))
	camera.make_current()

func frame(eye: Vector3, target: Vector3) -> void:
	camera.position = eye
	camera.look_at_from_position(eye, target)

## Shows the player's own design on the player's own driver.
func show_car(driver: int) -> void:
	if car == null:
		car = CarVisual.new()
		turntable.add_child(car)
	car.setup(driver, Settings.custom_car if driver == Settings.driver_index else {})

func _process(delta: float) -> void:
	turntable.rotation.y += delta * spin_speed
	if car != null:
		car.update_visual(delta, 0.0, 0.25, false, true)
