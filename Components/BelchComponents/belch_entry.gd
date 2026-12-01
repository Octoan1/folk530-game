class_name BelchEntry
extends Resource

enum Kind { EFFECT, ENTITY } ## EFFECT goes through GridWorld.add_effect, ENTITY through GridWorld.spawn_entity.

@export var payload: PackedScene ## The scene created when the shot lands.
@export var kind: Kind = Kind.EFFECT ## How to create the payload.
@export var weight: float = 1.0 ## How likely this is relative to the other entries.
@export var lob_texture: Texture2D ## The picture that flies through the air.
