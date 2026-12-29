class_name SliceHitbox
extends RefCounted
## Hitbox cut down to what the benchmark slice uses (slice_fighter.gd).

var attacker: SliceFighter
var move: MoveData
var hit_id := 0
var a: Vector3
var b: Vector3
var radius := 0.5
var origin: Vector3
var forward := Vector3.FORWARD
var right := Vector3.RIGHT


func world_knockback() -> Vector3:
	var k := move.knockback
	return right * k.x + Vector3.UP * k.y + forward * k.z
