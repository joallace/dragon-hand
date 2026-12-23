extends SceneTree
## Prints what tools/web_shader_prewarm.py stores with a recorded program
## list, as JSON after "PREWARM_INFO ": the engine version and the hash of
## the project's shader sources.

const PrewarmList := preload("res://addons/web_shader_prewarm/prewarm_list.gd")


func _init() -> void:
	print("PREWARM_INFO ", JSON.stringify({"engine": PrewarmList.engine(), "shaders": PrewarmList.shaders_hash()}))
	quit()
