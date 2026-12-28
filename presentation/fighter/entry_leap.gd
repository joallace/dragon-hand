class_name EntryLeap
extends RefCounted
## The drawn leap of a story enemy from its ringside spot into the ring,
## over its ENTERING state (presentation only; feel in Tuning.anim
## "Ringside leap"). The sim puts the fighter on its landing spot at once
## and keeps it intangible there; FighterVisual draws the body on this path
## instead, so everything that frames it (cameras, HUD) follows the leap.
## Shares are of the state's length; a general's entrance
## (CoopRun.in_entrance) is longer, so it has its own.


static func takeoff(general: bool) -> float:
	return Tuning.anim.general_leap_takeoff if general else Tuning.anim.entry_leap_takeoff


static func touchdown(general: bool) -> float:
	var a := Tuning.anim
	return maxf(a.general_leap_touchdown if general else a.entry_leap_touchdown, takeoff(general) + 0.01)


## 0 at the seat .. 1 landed, at `progress` (0..1) through the state.
static func travel(progress: float, general: bool) -> float:
	return clampf(inverse_lerp(takeoff(general), touchdown(general), progress), 0.0, 1.0)


static func in_air(progress: float, general: bool) -> bool:
	return progress > takeoff(general) and progress < touchdown(general)


## Feet of the drawn body on its way `from` the seat `to` the landing spot.
static func position_at(from: Vector3, to: Vector3, progress: float, general: bool) -> Vector3:
	var u := travel(progress, general)
	var a := Tuning.anim
	var height := a.general_leap_height if general else a.entry_leap_height
	return from.lerp(to, u) + Vector3.UP * (4.0 * height * u * (1.0 - u))
