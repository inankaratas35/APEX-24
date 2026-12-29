class_name RainLights
extends Node3D
## In the rain the lamps light up their surroundings: a small red light behind the player's car
## and the nearest few, and each lamp's long reflection lying on the road towards the viewer.

const COUNT := 5
const REACH := 70.0
const LAMP := Vector3(0.0, 0.34, 2.95)     # just behind the lamp, in the car's own axes
const STREAK := preload("res://shaders/red_streak.gdshader")

var _lamps: Array[OmniLight3D] = []
var _streaks: Array[MeshInstance3D] = []

func _ready() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.5, 1.0)
	for i in COUNT:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.07, 0.04)
		lamp.omni_range = 5.0
		lamp.omni_attenuation = 1.4
		lamp.light_specular = 0.6
		lamp.shadow_enabled = false
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)
		var streak := MeshInstance3D.new()
		streak.mesh = quad
		var material := ShaderMaterial.new()
		material.shader = STREAK
		streak.material_override = material
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		streak.visible = false
		add_child(streak)
		_streaks.append(streak)

## cars are Node3D; player is the index that always gets one.
func update(cars: Array, player: int, camera: Camera3D, wetness: float) -> void:
	var chosen: Array = []
	if wetness > 0.2 and camera != null:
		var eye := camera.global_position
		var rest: Array = []
		for i in cars.size():
			var car: Node3D = cars[i]
			if car.get("ghost") == true:
				continue
			if i == player:
				chosen.append(car)
			elif car.global_position.distance_squared_to(eye) < REACH * REACH:
				rest.append(car)
		rest.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
		chosen.append_array(rest.slice(0, COUNT - chosen.size()))
	for i in COUNT:
		var on := i < chosen.size()
		_lamps[i].visible = on
		_streaks[i].visible = on
		if on:
			_place(i, chosen[i], camera.global_position, wetness)

func _place(i: int, car: Node3D, eye: Vector3, wetness: float) -> void:
	var at := car.global_transform * LAMP
	_lamps[i].global_position = at
	_lamps[i].light_energy = 0.75 * wetness
	# A reflection lies on the road between the lamp and the eye, longer the further away.
	var up := car.global_transform.basis.y.normalized()
	var ground := at - up * LAMP.y
	var to_eye := (eye - ground).slide(up)
	var distance := to_eye.length()
	if distance < 1.0:
		_streaks[i].visible = false
		return
	var forward := to_eye / distance
	var height := maxf((eye - ground).dot(up), 0.4)
	var mirror := distance * LAMP.y / (LAMP.y + height)
	var length := clampf(2.0 + distance * 0.22, 2.0, 11.0)
	var centre := ground + forward * clampf(mirror + length * 0.15, length * 0.5, distance) + up * 0.04
	var side := up.cross(forward)
	_streaks[i].global_transform = Transform3D(Basis(side, up, forward * length), centre)
	(_streaks[i].material_override as ShaderMaterial).set_shader_parameter("strength", 0.9 * wetness)
