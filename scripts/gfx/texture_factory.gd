class_name TextureFactory
extends RefCounted
## Runtime-baked normal maps and particle sprites (no image files needed).

static var _cache: Dictionary = {}

static func _normal_from_height(size: int, strength: float, height: Callable) -> ImageTexture:
	var h := PackedFloat32Array()
	h.resize(size * size)
	for y in size:
		for x in size:
			h[y * size + x] = height.call(x, y)
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var dx := h[y * size + (x + 1) % size] - h[y * size + (x - 1 + size) % size]
			var dy := h[((y + 1) % size) * size + x] - h[((y - 1 + size) % size) * size + x]
			var n := Vector3(-dx * strength, -dy * strength, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## As above, from noise whose opposite edges meet.
static func _normal_from_seamless(size: int, strength: float, noise: FastNoiseLite) -> ImageTexture:
	var source := noise.get_seamless_image(size, size)
	return _normal_from_height(size, strength, func(x: int, y: int) -> float: return source.get_pixel(x, y).r * 2.0)

static func _noise(freq: float, seed_value: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = freq
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n

static func normal_map(kind: String) -> ImageTexture:
	if _cache.has(kind):
		return _cache[kind]
	var tex: ImageTexture
	match kind:
		"asphalt":
			# Packed stones: cells of aggregate.
			var stones := _noise(0.09, 7)
			stones.noise_type = FastNoiseLite.TYPE_CELLULAR
			tex = _normal_from_seamless(256, 2.0, stones)
		"ground":
			var clumps := _noise(0.07, 19)
			clumps.fractal_octaves = 4
			tex = _normal_from_seamless(256, 4.0, clumps)
		"carbon":
			tex = _normal_from_height(128, 1.6, func(x: int, y: int) -> float:
				var cx := int(x / 8.0)
				var cy := int(y / 8.0)
				var along := float(x % 8) / 8.0 if (cx + cy) % 4 < 2 else float(y % 8) / 8.0
				return sin(along * PI))
		"kerb":
			var n := _noise(0.15, 3)
			tex = _normal_from_height(128, 1.4, func(x: int, y: int) -> float: return n.get_noise_2d(x, y) * 0.5 + (1.0 if y % 32 < 16 else 0.0))
		"tread":
			tex = _normal_from_height(128, 2.0, func(x: int, y: int) -> float:
				return 0.0 if (x + int(absf(y - 64) * 0.7)) % 32 < 6 else 1.0)
		_:
			var n := _noise(0.06, 11)
			tex = _normal_from_height(256, 3.0, func(x: int, y: int) -> float: return n.get_noise_2d(x, y))
	_cache[kind] = tex
	return tex

## A lumpy, soft-edged cloud of droplets or smoke.
static func puff() -> ImageTexture:
	if _cache.has("puff"):
		return _cache["puff"]
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var lumps := _noise(0.045, 41)
	for y in 128:
		for x in 128:
			var d := Vector2(x - 63.5, y - 63.5).length() / 63.5
			var n := lumps.get_noise_2d(x, y)
			var body := pow(clampf(1.0 - d * (1.0 - n * 0.55), 0.0, 1.0), 1.3)
			var alpha := body * clampf(0.75 + n * 0.8, 0.0, 1.0) * (1.0 - smoothstep(0.8, 1.0, d))
			img.set_pixel(x, y, Color(1, 1, 1, alpha))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache["puff"] = tex
	return tex

## The soft dark patch under a car: the floor's shade, darker still where each tyre meets the road.
static func contact_shadow() -> ImageTexture:
	if _cache.has("contact"):
		return _cache["contact"]
	var size := CarVisual.SHADOW_SIZE
	var img := Image.create(96, 192, false, Image.FORMAT_RGBA8)
	for y in 192:
		for x in 96:
			var at := Vector2((x / 95.0 - 0.5) * size.x, (y / 191.0 - 0.5) * size.y)
			# How much light each part lets past: the whole outline, the floor, the four tyres.
			var open := 1.0 - 0.45 * _soft_box(at, Vector2(0.72, 2.45), 0.45)
			open *= 1.0 - 0.6 * _soft_box(at - Vector2(0.0, 0.15), Vector2(0.62, 1.55), 0.35)
			for side: float in [-1.0, 1.0]:
				for axle: float in [CarMeshBuilder.FRONT_Z, CarMeshBuilder.REAR_Z]:
					open *= 1.0 - 0.92 * _soft_box(at - Vector2(side * CarMeshBuilder.TRACK_X, axle), Vector2(0.21, 0.36), 0.2)
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 - open))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache["contact"] = tex
	return tex

## 1 inside a rounded box of half-size `half`, fading to 0 over `blur` metres around its edge.
static func _soft_box(at: Vector2, half: Vector2, blur: float) -> float:
	var round := minf(half.x, half.y) * 0.6
	var q := at.abs() - half + Vector2(round, round)
	var distance := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - round
	return 1.0 - smoothstep(-blur * 0.5, blur * 0.5, distance)

static func soft_dot() -> ImageTexture:
	if _cache.has("dot"):
		return _cache["dot"]
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			img.set_pixel(x, y, Color(1, 1, 1, pow(clampf(1.0 - d, 0.0, 1.0), 1.5)))
	var tex := ImageTexture.create_from_image(img)
	_cache["dot"] = tex
	return tex
