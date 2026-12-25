extends Node2D

@export var health_component: Node
@export var sprite: Sprite2D


func _ready():
	$GPUParticles2D.texture = sprite.texture
	health_component.died.connect(on_died)
	

func on_died():
	if owner == null || not owner is Node2D:
		return

	var spawn_position: Vector2 = sprite.global_position
	if sprite.texture is AtlasTexture:
		# 仅缩放粒子上的图案，保留原有轨迹与重力。精英和 Boss 的父节点也有缩放。
		var particles: GPUParticles2D = $GPUParticles2D
		var debris: ParticleProcessMaterial = particles.process_material.duplicate()
		debris.scale_min = sprite.global_transform.x.length()
		debris.scale_max = debris.scale_min
		particles.process_material = debris
	
	var entities = get_tree().get_first_node_in_group("entities_layer")
	get_parent().remove_child(self)
	entities.add_child(self)
	
	global_position = spawn_position
	$AnimationPlayer.play("default")
	$HitRandomAudioPlayerComponent.play_random()
