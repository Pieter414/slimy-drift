extends Resource
## Serialized stock geometry only. Paint, wheel choices, custom text and
## co-driver outfits are applied to instances, never written into the bake.
const DIR := "res://client/vehicles/baked"
const VERSION := 1
@export var version: int
@export var signature: String
@export var model_id: String
@export var shell: ArrayMesh
@export var rim: ArrayMesh
@export var passenger: ArrayMesh
@export var plate: Vector3
@export var plate_joint: int

static var _source_key := ""


static func path_for(id: String) -> String:
	return DIR.path_join(id + ".res")


static func source_key() -> String:
	# The editor may run after a source edit without another prepare.
	# Hash once per process. Export templates use precompiled scripts and
	# the matching bakes produced and checked in the same export command.
	if not OS.has_feature("editor"):
		return ""
	if _source_key.is_empty():
		var sources := PackedStringArray(["res://client/game/driver_style.gd", "res://server/data/cars.json"])
		for file in DirAccess.get_files_at("res://client/vehicles"):
			if file.ends_with(".gd"):
				sources.append("res://client/vehicles/" + file)
		sources.sort()
		var checksums := PackedStringArray()
		for path in sources:
			checksums.append(FileAccess.get_sha256(path))
		_source_key = "".join(checksums).sha256_text()
	return _source_key


func matches(id: String, expected: String) -> bool:
	if version != VERSION or id != model_id or signature.length() != 64:
		return false
	if not expected.is_empty() and expected != signature:
		return false
	for mesh: ArrayMesh in [shell, rim, passenger]:
		if not mesh or mesh.get_surface_count() != 1 or mesh.surface_get_array_len(0) < 3:
			return false
	return plate.is_finite()
