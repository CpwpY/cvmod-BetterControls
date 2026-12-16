extends Node
## BetterControls 卸载钩子。
## 键位布局、按钮大小/不透明度、删除记录和轨迹宽度都属于玩家数据：
## mod 更新或重新安装时可能先走卸载流程，绝不能在这里删除。
## 旧版 1.1.3 曾在本钩子里删除 user://BetterControls_layout.json 与
## user://BetterControls_ui.json，导致更新后所有键位记忆丢失；这里改为保留，
## 如需恢复默认请在布局编辑里点「恢复默认」或手动调回滑块。


func uninstall(_mod_root: String) -> void:
	pass
