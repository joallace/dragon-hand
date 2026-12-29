extends Node
## Autoload "Tuning": the single place gameplay reads constants from.
## Each resource loads from data/tuning/<key>.tres when present, otherwise the
## script defaults are used. Regenerate the .tres files with:
##   godot --headless --script res://tools/generate_tuning.gd
## Add new tuning categories by adding a var + an entry in REGISTRY.

const DIR := "res://data/tuning/"

## property name -> script that defines it
const REGISTRY := {
	"input": preload("res://core/tuning/input_tuning.gd"),
	"match_rules": preload("res://core/tuning/match_tuning.gd"),
	"fighter": preload("res://core/tuning/fighter_tuning.gd"),
	"ui": preload("res://core/tuning/ui_tuning.gd"),
	"camera": preload("res://core/tuning/camera_tuning.gd"),
	"hud": preload("res://core/tuning/hud_tuning.gd"),
	"colors": preload("res://core/tuning/colors_tuning.gd"),
	"vfx": preload("res://core/tuning/vfx_tuning.gd"),
	"arena": preload("res://core/tuning/arena_tuning.gd"),
	"arena_beach": preload("res://core/tuning/beach_arena_tuning.gd"),
	"arena_times_square": preload("res://core/tuning/times_square_arena_tuning.gd"),
	"arena_great_wall": preload("res://core/tuning/great_wall_arena_tuning.gd"),
	"arena_eiffel_tower": preload("res://core/tuning/eiffel_tower_arena_tuning.gd"),
	"arena_cristo_redentor": preload("res://core/tuning/cristo_redentor_arena_tuning.gd"),
	"arena_taj_mahal": preload("res://core/tuning/taj_mahal_arena_tuning.gd"),
	"arena_giza": preload("res://core/tuning/giza_arena_tuning.gd"),
	"arena_dragon_hq": preload("res://core/tuning/dragon_hq_arena_tuning.gd"),
	"sfx": preload("res://core/tuning/sfx_tuning.gd"),
	"cpu": preload("res://core/tuning/cpu_tuning.gd"),
	"targeting": preload("res://core/tuning/targeting_tuning.gd"),
	"coop": preload("res://core/tuning/coop_tuning.gd"),
	"net": preload("res://core/tuning/net_tuning.gd"),
	"video": preload("res://core/tuning/video_tuning.gd"),
	"music": preload("res://core/tuning/music_tuning.gd"),
	"anim": preload("res://core/tuning/anim_tuning.gd"),
	"loading": preload("res://core/tuning/loading_tuning.gd"),
	"touch": preload("res://core/tuning/touch_tuning.gd"),
	"story": preload("res://core/tuning/story_tuning.gd"),
	"boss": preload("res://core/tuning/boss_tuning.gd"),
}

var input: InputTuning
var match_rules: MatchTuning
var fighter: FighterTuning
var ui: UiTuning
var camera: CameraTuning
var hud: HudTuning
var colors: ColorsTuning
var vfx: VfxTuning
var arena: ArenaTuning
var arena_beach: BeachArenaTuning
var arena_times_square: TimesSquareArenaTuning
var arena_great_wall: GreatWallArenaTuning
var arena_eiffel_tower: EiffelTowerArenaTuning
var arena_cristo_redentor: CristoRedentorArenaTuning
var arena_taj_mahal: TajMahalArenaTuning
var arena_giza: GizaArenaTuning
var arena_dragon_hq: DragonHqArenaTuning
var sfx: SfxTuning
var cpu: CpuTuning
var targeting: TargetingTuning
var coop: CoopTuning
var net: NetTuning
var video: VideoTuning
var music: MusicTuning
var anim: AnimTuning
var loading: LoadingTuning
var touch: TouchTuning
var story: StoryTuning
var boss: BossTuning


func _init() -> void:
	reload()


func reload() -> void:
	for key in REGISTRY:
		set(key, load_or_default(key, REGISTRY[key]))


static func load_or_default(key: String, script: Script) -> Resource:
	var path: String = DIR + key + ".tres"
	if ResourceLoader.exists(path):
		var r := load(path)
		if r != null and r.get_script() == script:
			return r
	return script.new()
