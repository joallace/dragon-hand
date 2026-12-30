class_name MusicTuning
extends Resource
## Music player (presentation only). Edit data/tuning/music.tres.
## Songs are Strudel code (data/music/*.strudel) played by the Music autoload
## through StrudelEngine. Times in seconds unless the name says otherwise.

@export_group("Mix")
@export var enabled: bool = true
## The player's volume for this bus lives in user://audio.cfg (AudioSettings).
@export var bus: StringName = &"Music"
@export var volume_db: float = -8.0
## Synth output gain before its soft clipper.
@export var master_gain: float = 0.7

@export_group("Tracks")
## Track name -> song file (Strudel code as plain text).
@export var tracks: Dictionary[StringName, String] = {
	&"menu": "res://data/music/menu.strudel",
	&"story_map": "res://data/music/story_map.strudel",
	&"match": "res://data/music/match.strudel",
	&"beach_bar": "res://data/music/beach_bar.strudel",
	&"times_square": "res://data/music/times_square.strudel",
	&"great_wall": "res://data/music/great_wall.strudel",
	&"eiffel_tower": "res://data/music/eiffel_tower.strudel",
	&"cristo_redentor": "res://data/music/cristo_redentor.strudel",
	&"taj_mahal": "res://data/music/taj_mahal.strudel",
	&"giza": "res://data/music/giza.strudel",
	&"dragon_hq": "res://data/music/dragon_hq.strudel",
}
## A file named <track>.strudel in this folder replaces the built-in track,
## without rebuilding the game. If it fails to load, the built-in one plays.
@export var user_dir: String = "user://music"
## Scene path prefix -> track that plays while such a scene is current.
## Scenes matching no prefix leave the music as it is.
@export var scene_tracks: Dictionary[String, StringName] = {
	"res://scenes/menus/": &"menu",
	"res://scenes/match/": &"match",
}
## Stage (ArenaCatalog id) -> track the match plays on it; a stage missing
## here plays the "match" track.
@export var arena_tracks: Dictionary[StringName, StringName] = {
	&"beach_bar": &"beach_bar",
	&"times_square": &"times_square",
	&"great_wall": &"great_wall",
	&"eiffel_tower": &"eiffel_tower",
	&"cristo_redentor": &"cristo_redentor",
	&"taj_mahal": &"taj_mahal",
	&"giza": &"giza",
	&"dragon_hq": &"dragon_hq",
}
## Track for a match on a stage with no entry in arena_tracks.
@export var match_track: StringName = &"match"
## Track for the story screen while a run is on the world map (choosing a
## fighter for a new run keeps the menu's).
@export var story_map_track: StringName = &"story_map"
## Follow scene_tracks automatically (never headless; see Music.auto_play).
@export var auto_play: bool = true

@export_group("Game state")
## Songs react to the game through named signals, events and cues
## (MusicState; the names and what songs do with them: docs/music_hooks.md).
## The state is handed to the music engine at most this often (seconds)...
@export var state_interval: float = 0.05
## ...and only when a signal has moved by at least this much.
@export var state_precision: float = 0.01
## On/off conditions over the signals. A song switches on them with
## cue("danger"), on the bar line. A cue is worth having when it flips
## rarely, at a moment players notice (a heat meter that was on for nearly
## the whole fight was dropped: docs/music_hooks.md).
@export var cues: Array[MusicCue] = [
	# Someone still in the round is close to losing it, or a co-op player is
	# down.
	MusicCue.make(&"danger", "fighting > 0.5 and (health_min < 0.3 or downed > 0.5)",
			"fighting < 0.5 or (health_min > 0.4 and downed < 0.5)", 4.0),
	# The round clock is nearly out.
	MusicCue.make(&"hurry", "fighting > 0.5 and time_left < 15.0", "fighting < 0.5 or time_left > 16.0"),
	# The round (or co-op wave) that can end the match for either side.
	MusicCue.make(&"finale", "final_round > 0.5 or last_wave > 0.5"),
	# Nobody is fighting: round intro / outro, a co-op breather.
	MusicCue.make(&"calm", "fighting < 0.5 or breather > 0.5"),
	# A story general or the final boss is in: from its entrance to the end.
	MusicCue.make(&"boss", "boss_in > 0.5"),
]

@export_group("Pause")
## Every track is turned down and muffled while this signal is on (0..1;
## MatchMusic sets it while the pause menu is open). Done by the Music
## autoload after the synth, so songs need nothing for it.
@export var pause_signal: StringName = &"paused"
## Volume change at full pause (dB).
@export var pause_duck_db: float = -8.0
## Low-pass cutoff at full pause (Hz): the music heard through a wall.
@export var pause_lowpass_hz: float = 600.0
## Where the cutoff sweep starts from (Hz); at 0 pause the filter is off.
@export var pause_open_hz: float = 18000.0
## Seconds to sweep fully in or out.
@export var pause_fade_seconds: float = 0.25

@export_group("Match signals")
## `time_left` (seconds) when the round has no timer.
@export var time_left_infinite: float = 9999.0

@export_group("Scheduling")
## How far ahead of the synth clock events are queued. Must cover the stream
## buffer plus a slow frame; it is also how long a song change takes to be
## heard.
@export var lookahead: float = 0.5
## When an event or a cue the song reads changes, what was queued from this
## far ahead of the synth clock on is taken back and asked for again with
## the new state (docs/music_hooks.md): the song reacts after this plus the
## output buffer, not the whole lookahead. Must cover asking for it again
## (a query, a few ms) before the synth reaches it.
@export var take_back_margin: float = 0.05
## The same in a browser, where the synth clock is known from the audio
## thread's last report (every 20 ms, read between frames): this is counted
## from that report.
@export var web_take_back_margin: float = 0.12
## A cycle is queried in at least this many slices (power of two, so slice
## boundaries are exact floats and no event is queried twice or skipped);
## slow tempos use more, keeping a slice under half the lookahead.
@export var query_steps_per_cycle: int = 8
## Query slices per scheduling pass at most; a tempo too fast to keep up
## with falls behind instead of holding the music thread.
@export var max_steps_per_pump: int = 32
## Tempo in cycles per second: Strudel's default, and the range a song's
## setcps / setcpm is clamped to.
@export var default_cps: float = 0.5
@export var min_cps: float = 0.02
@export var max_cps: float = 8.0
## Worker thread sleep between scheduling passes.
@export var worker_idle_msec: int = 15
## AudioStreamGenerator buffer: latency vs. safety against frame hitches.
@export var buffer_length: float = 0.2

@export_group("Script limits")
## Wall-clock limit for evaluating a song / for one event query, so a
## runaway script cannot hang the music thread. The stage songs with a boss
## section take about 1.2 s to evaluate on a desktop.
@export var load_time_limit_msec: int = 3000
@export var query_time_limit_msec: int = 250
@export var memory_limit_bytes: int = 128 * 1024 * 1024
## Web: a song's worker must import the Strudel bundle within this time, and
## answer an event query within this many rendered frames, or it is
## terminated (the frame count, not a clock, so a hidden tab doesn't trip it).
@export var web_boot_time_limit_msec: int = 15000
@export var web_reply_timeout_frames: int = 240
## Web: the boot and load limits (web_boot_time_limit_msec,
## load_time_limit_msec) are counted per game frame, each frame adding at
## most this much. A page stalled loading a scene (seconds of shader
## compiles) must not use them up on a song that answered in time.
@export var web_deadline_step_msec: int = 100
## Web: a worker for the next song is booted this long after a song has
## loaded (importing the bundle is the slow part of a song change, so it is
## kept away from a song or a scene that is loading).
@export var web_spare_worker_delay_msec: int = 3000
## Largest song text accepted.
@export var max_song_bytes: int = 256 * 1024
