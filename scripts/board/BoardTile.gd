class_name BoardTile
extends Node3D

const TILE_MODELS := {
	"START": preload("res://assets/models/tile_chest.glb"),
	"BLUE": preload("res://assets/models/tile_blue.glb"),
	"RED": preload("res://assets/models/tile_red.glb"),
	"ITEM": preload("res://assets/models/tile_item.glb"),
	"CHEST_SPAWN": preload("res://assets/models/tile_chest.glb"),
	"CHAOS": preload("res://assets/models/tile_chaos.glb"),
	"SHOP": preload("res://assets/models/tile_shop.glb"),
}

const STAND_OFFSETS: Array[Vector3] = [
	Vector3(-0.46, 0.35, -0.42),
	Vector3(0.46, 0.35, -0.42),
	Vector3(-0.46, 0.35, 0.42),
	Vector3(0.46, 0.35, 0.42),
]

@export var tile_id: int = 0
@export_enum("START", "BLUE", "RED", "ITEM", "CHEST_SPAWN", "CHAOS", "SHOP") var tile_type: String = "BLUE"
@export var next_tiles: Array[NodePath] = []
@export var is_shortcut_branch: bool = false

var _model_root: Node3D = null
var _emissive_mats: Array[StandardMaterial3D] = []
var _base_emissions: Array[float] = []


func _ready() -> void:
	build_visual()


func build_visual() -> void:
	if _model_root != null and is_instance_valid(_model_root):
		return
	var scene: PackedScene = TILE_MODELS.get(tile_type, TILE_MODELS["BLUE"])
	_model_root = scene.instantiate()
	_model_root.name = "TileMesh"
	add_child(_model_root)
	_cache_emissive_materials(_model_root)


func get_stand_position(slot_index: int) -> Vector3:
	var idx := clampi(slot_index, 0, STAND_OFFSETS.size() - 1)
	return global_position + STAND_OFFSETS[idx]


func set_blood_moon_boost(boost_factor: float) -> void:
	var is_danger_or_chest := tile_type in ["RED", "CHAOS", "CHEST_SPAWN"]
	var mult := 1.0 + boost_factor * (2.2 if is_danger_or_chest else 0.35)
	for i in range(_emissive_mats.size()):
		var mat := _emissive_mats[i]
		if mat != null:
			mat.emission_energy_multiplier = _base_emissions[i] * mult


func _cache_emissive_materials(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child
			var mesh: Mesh = mi.mesh
			if mesh != null:
				for s_idx in range(mesh.get_surface_count()):
					var src_mat := mesh.surface_get_material(s_idx)
					if src_mat is StandardMaterial3D and src_mat.emission_enabled:
						var dup: StandardMaterial3D = src_mat.duplicate()
						mi.set_surface_override_material(s_idx, dup)
						_emissive_mats.append(dup)
						_base_emissions.append(dup.emission_energy_multiplier)
		_cache_emissive_materials(child)
