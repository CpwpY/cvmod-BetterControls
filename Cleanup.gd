extends Node
## BetterControls 卸载钩子：玩家删除 mod 时清掉本 mod 在 user:// 留下的配置。
## 只清理本 mod 自己的文件，正常开关 mod 不会触发。

const LAYOUT_PATH := "user://BetterControls_layout.json"
const UI_SETTING_FILE := "user://BetterControls_ui.json"


func uninstall(_mod_root: String) -> void:
	for path in [LAYOUT_PATH, UI_SETTING_FILE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
