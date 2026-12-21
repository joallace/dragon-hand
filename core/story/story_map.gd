class_name StoryMap
extends Resource
## A story world map (docs/SPEC_story.md §8): `data/story/maps/<id>.tres`.
## Nodes and edges only; the run walks it (StoryRun.move_to), the map
## screen draws it (StoryMapView). In ContentHash (the run's stages and
## generals depend on it), except the presentation-only fields.
##
## Shape rules (validate()): node 0 is where the run sets off (a START, or
## the first fight: the run then begins standing on it), edges only go forward
## (to higher indices, so there are no loops), every node is reachable, every
## path ends at the one HQ, and every path meets the same number of fights:
## a fight's stage index (stage_index) is the same whichever way you came.

const DIR := "res://data/story/maps/"

@export var nodes: Array[StoryMapNode] = []

## node -> stage index (fights only), built on first use.
var _stage_of: Dictionary = {}


## The map `id` (data/story/maps/<id>.tres), or null.
static func load_map(id: StringName) -> StoryMap:
	var path := DIR + String(id) + ".tres"
	if not ResourceLoader.exists(path):
		return null
	return load(path) as StoryMap


func size() -> int:
	return nodes.size()


func node(i: int) -> StoryMapNode:
	return nodes[i] if i >= 0 and i < nodes.size() else null


func next_of(i: int) -> PackedInt32Array:
	var n := node(i)
	return n.next if n != null else PackedInt32Array()


## Stage index of fight node `i` (fights met on the way before it), -1 for
## other nodes. Valid maps only (validate()).
func stage_index(i: int) -> int:
	if _stage_of.is_empty():
		_build_stages()
	return int(_stage_of.get(i, -1))


## Fights on any path: the run's stage count.
func fight_count() -> int:
	for i in nodes.size():
		if nodes[i].kind == StoryMapNode.Kind.HQ:
			return stage_index(i) + 1
	return 0


## Every fight node of stage index `index`, in node order (two at a fork).
func fights_at(index: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in nodes.size():
		if stage_index(i) == index:
			out.append(i)
	return out


## The node the run reaches by always taking the first exit from `from`
## until a fight of stage index `index` (or -1).
func first_path_fight(from: int, index: int) -> int:
	var i := from
	var guard := nodes.size()
	while i >= 0 and i < nodes.size() and guard > 0:
		if stage_index(i) == index:
			return i
		var nx := next_of(i)
		i = nx[0] if not nx.is_empty() else -1
		guard -= 1
	return -1


func _build_stages() -> void:
	# Edges go forward, so node order is a topological order.
	var before := {0: 0}
	for i in nodes.size():
		if not before.has(i):
			continue
		var b: int = before[i]
		if nodes[i].is_fight():
			_stage_of[i] = b
			b += 1
		for j in nodes[i].next:
			before[j] = maxi(int(before.get(j, 0)), b)


## Why the map breaks the shape rules, or "" when it is fine.
func validate() -> String:
	if nodes.is_empty():
		return "no nodes"
	if nodes[0] == null or not nodes[0].kind in [StoryMapNode.Kind.START, StoryMapNode.Kind.STAGE]:
		return "node 0 is neither a START nor a stage"
	var reach := {0: 0}  # node -> fights before it (must agree on every path)
	var hq := -1
	for i in nodes.size():
		var n := nodes[i]
		if n == null:
			return "node %d is empty" % i
		if not reach.has(i):
			return "node %d can't be reached" % i
		if i > 0 and n.kind == StoryMapNode.Kind.START:
			return "a second START at node %d" % i
		if n.is_fight() and not ArenaCatalog.IDS.has(n.arena_id):
			return "fight node %d has an unknown arena" % i
		if n.kind == StoryMapNode.Kind.HQ:
			if hq >= 0:
				return "a second HQ at node %d" % i
			hq = i
			if not n.next.is_empty():
				return "the HQ leads on"
		elif n.next.is_empty():
			return "node %d is a dead end" % i
		var b := int(reach[i]) + (1 if n.is_fight() else 0)
		for j in n.next:
			if j <= i or j >= nodes.size():
				return "node %d leads back or off the map" % i
			if reach.has(j) and int(reach[j]) != b:
				return "node %d is met after different fight counts" % j
			reach[j] = b
	if hq < 0:
		return "no HQ"
	return ""
