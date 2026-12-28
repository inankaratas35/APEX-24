class_name RoadBuilderBox
extends RefCounted
## Adds a one-off box mesh to a node.

static func add(parent: Node3D, position_value: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = position_value
	parent.add_child(mi)
	return mi
