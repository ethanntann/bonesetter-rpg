class_name HeadPillow
extends Node3D
## The pillow on the table: soft red silk with a gold seam, under whoever's head is there. Patients come
## in different sizes, so it sits where the head does, and goes along if they slide. Only to look at:
## the head rests on the table as it always did, sinking into it.

@export var patient: Patient

const SIZE := Vector3(0.26, 0.034, 0.42)     # across the body's length, thick, across the table
const PAST_NECK := 0.07                      # its middle lies this far up the head from the head's bone (metres, x body size)
const FOLLOWS := 6.0                         # how fast it goes along (per second)
const SIDEWAYS := 0.12                       # it goes this far to either side of the table's middle


func _ready() -> void:
	var silk := StandardMaterial3D.new()
	silk.albedo_color = Color("#641612")
	silk.roughness = 0.75
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("#c8963c")
	gold.roughness = 0.4
	gold.metallic = 0.8
	_box(SIZE, silk)
	_box(Vector3(SIZE.x + SIZE.y + 0.004, 0.004, SIZE.z + 0.006), gold)
	for edge: float in [-1.0, 1.0]:                  # (rounded off along its long edges)
		var c := CylinderMesh.new()
		c.top_radius = SIZE.y / 2.0
		c.bottom_radius = SIZE.y / 2.0
		c.height = SIZE.z
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = silk
		mi.position = Vector3(edge * SIZE.x / 2.0, 0, 0)
		mi.rotation_degrees = Vector3(90, 0, 0)
		add_child(mi)


func _box(size: Vector3, mat: Material) -> void:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	add_child(mi)


func _process(dt: float) -> void:
	if patient == null or patient.bone_index("Head") < 0:
		return
	var head := patient.bone_world(patient.bone_index("Head"))
	var up_body: Vector3 = patient.body_axes()[1]
	var to := head + up_body * PAST_NECK * patient.size
	var k := 1.0 - exp(-FOLLOWS * dt)
	global_position.x = lerpf(global_position.x, to.x, k)
	global_position.z = lerpf(global_position.z, clampf(to.z, -SIDEWAYS, SIDEWAYS), k)
