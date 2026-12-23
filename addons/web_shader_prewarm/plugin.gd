@tool
extends EditorPlugin
## Registers the web export step (export_plugin.gd).

const ExportStep := preload("res://addons/web_shader_prewarm/export_plugin.gd")

var _step: EditorExportPlugin


func _enter_tree() -> void:
	_step = ExportStep.new()
	add_export_plugin(_step)


func _exit_tree() -> void:
	remove_export_plugin(_step)
	_step = null
