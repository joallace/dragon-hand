class_name StoryMapNode
extends Resource
## One stop on a story world map (docs/SPEC_story.md §8; StoryMap).
##
## STAGE / HQ nodes are fights (the HQ is the last one, the clan leader's);
## SHOP nodes open the shop (§6.3: the only place it opens); GIVE nodes let
## the players give gold back to the people the clan robbed (§9); START is
## a stop with nothing to do where the miniature sets off (optional: node 0
## may be the first STAGE instead, and the world map's is). `next` holds
## the indices of the nodes the path leads on to: two of them make a fork.

enum Kind { START, STAGE, SHOP, GIVE, HQ }

@export var kind: Kind = Kind.STAGE
## Arena of a STAGE / HQ node (ArenaCatalog id); unused by the others.
@export var arena_id: StringName = &""
## Indices (into StoryMap.nodes) of the nodes this one leads to.
@export var next: PackedInt32Array = PackedInt32Array()
## The real place the node stands for ("Rio de Janeiro"), shown with its
## arena's name on fights (presentation only).
@export var place_name: String = ""
## Where it is on the globe: x = latitude (deg, + north), y = longitude
## (deg, + east). The map screen is a globe (presentation only).
@export var lat_lon: Vector2 = Vector2.ZERO


func is_fight() -> bool:
	return kind == Kind.STAGE or kind == Kind.HQ
