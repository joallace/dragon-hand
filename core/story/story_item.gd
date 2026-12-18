class_name StoryItem
extends Resource
## One thing the story shop sells (docs/SPEC_story.md §7), saved in
## data/story/items/<id>.tres and listed by StoryItems. Prices are integer
## gold; each purchase of the same item raises the next price by
## Tuning.story.price_growth percent. Step sizes (max health, armour, ki) are
## in Tuning.story; a passive's own number is `amount`.

enum Kind {
	## Restore Tuning.story.drink_heal_ratio of max health now.
	DRINK,
	## +Tuning.story.max_health_step % max health for the run.
	MAX_HEALTH,
	## +1 ki bar (up to Tuning.story.max_ki_bars).
	KI,
	## -Tuning.story.armor_step % damage taken.
	ARMOR,
	## A passive power (its id = the item id; StoryBuild.PASSIVES).
	PASSIVE,
	## A move of another character into a role (StoryBuild.ROLES); the
	## shop lists the offers, every one at this item's price.
	MOVE,
	## A hired CPU ally for the rest of the run (one at a time).
	ALLY,
	## One retry of a lost stage.
	CONTINUE,
}

@export var id: StringName = &""
@export var display_name: String = ""
## Shop line under the name (presentation only, not hashed).
@export_multiline var shop_text: String = ""
@export var kind: Kind = Kind.DRINK
## Position in the shop list (lower first).
@export var order: int = 0
## Gold for the first purchase in a run.
@export_range(0, 100000) var price: int = 0
## Most purchases per player and run (0 = no limit). ALLY: hires per run.
@export_range(0, 99) var max_count: int = 0
## PASSIVE: the power's number (see StoryBuild.PASSIVES for its unit).
@export var amount: float = 0.0
