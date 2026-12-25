extends TerrainZone
## 地表着色与物理区域共用尺寸。预制件的形状以根节点为中心，不缩放物理节点。

const SAND: ShaderMaterial = preload("res://Assets/environment/sand_material.tres")
const SURFACE_IDS: Dictionary = {"soft_sand": 1, "hard_ground": 2, "contaminated": 3}

func _ready() -> void:
	super()
	var surface: ShaderMaterial = SAND.duplicate()
	surface.set_shader_parameter("surface", SURFACE_IDS[terrain_name])
	surface.set_shader_parameter("radius", $CollisionShape2D.shape.get_rect().size.x * 0.5)
	material = surface


func _draw() -> void:
	# 给沙丘和路肩的过渡留出空间。超出碰撞区的部分只用于融合底色。
	draw_rect($CollisionShape2D.shape.get_rect().grow(22.0), Color.WHITE)
