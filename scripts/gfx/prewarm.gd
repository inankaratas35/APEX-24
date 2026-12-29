class_name Prewarm
extends Node3D
## Draws one of every effect that would otherwise compile its shader mid-race (ghost
## overlay, pit crew, sparks, smoke, spray) behind a loading screen, then removes itself.

const FRAMES := 5

var _left := FRAMES
var _overlay: CanvasLayer

func setup(camera: Camera3D, debris: DebrisPool) -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 20
	add_child(_overlay)
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.017, 0.025)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(shade)
	var text := UiKit.label(Loc.t("loading"), 34)
	_overlay.add_child(text)
	UiKit.place(text, Control.PRESET_CENTER)

	var ahead := camera.global_transform.origin - camera.global_transform.basis.z * 14.0 - Vector3.UP * 1.0
	global_position = ahead
	var car := CarVisual.new()
	add_child(car)
	car.setup(1)
	car.set_ghost(true)
	var solid := CarVisual.new()
	add_child(solid)
	solid.setup(2)
	solid.position = Vector3(3, 0, 0)
	solid.show_effects()      # glowing discs and exhaust flame start hidden
	for emitter in [ParticleFactory.spray(20), ParticleFactory.sparks(), ParticleFactory.smoke()]:
		add_child(emitter)
		emitter.position = Vector3(-2, 0.5, 0)
		emitter.emitting = true
	var crew := PitCrewDuo.new()
	add_child(crew)
	crew.position = Vector3(-4, 0, 0)
	crew.setup(1.0, TireSet.Compound.MEDIUM)
	if debris != null:
		debris.spark(ahead + Vector3.UP, 0.0)
		debris.shatter(ahead + Vector3.UP, Vector3.ZERO, 4)

func _process(_delta: float) -> void:
	_left -= 1
	if _left <= 0:
		queue_free()
