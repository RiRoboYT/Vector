class_name TTPlayer
extends TennisPlayer
## A table tennis player: same moves as the tennis player, but with a paddle
## (red and black rubbers on a wooden blade) and a lower, quicker stance.


func _init() -> void:
	size = 1.0


func _make_racket() -> Node3D:
	var r := Node3D.new()
	var handle := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.026, 0.032, 0.11)
	handle.mesh = hm
	handle.material_override = Character.material(Color("c8955a"), 0.6)
	handle.position.z = -0.03
	r.add_child(handle)
	for side: float in [-1.0, 1.0]:
		var face := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.078
		cm.bottom_radius = 0.078
		cm.height = 0.004
		cm.radial_segments = 28
		face.mesh = cm
		face.material_override = Character.material(Color("d12a2a") if side > 0.0 else Color("1a1a1e"), 0.7)
		face.rotation.z = PI * 0.5
		face.scale = Vector3(1.0, 1.0, 1.08)
		face.position = Vector3(side * 0.004, 0, -0.16)
		r.add_child(face)
	var blade := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.08
	bm.bottom_radius = 0.08
	bm.height = 0.006
	bm.radial_segments = 28
	blade.mesh = bm
	blade.material_override = Character.material(Color("e0b77e"), 0.6)
	blade.rotation.z = PI * 0.5
	blade.scale = Vector3(1.0, 1.0, 1.08)
	blade.position = Vector3(0, 0, -0.16)
	r.add_child(blade)
	return r


func contact_point() -> Vector3:
	return racket.global_transform * Vector3(0, 0, -0.16)
