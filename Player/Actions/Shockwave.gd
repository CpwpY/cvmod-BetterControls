extends "res://Unit/Player/Actions/Shockwave.gd"
## 共用引导脚本
##
## BetterMusicEffect 和 LegacyAssistAtk 使用【完全相同】的这一份，只负责
## 把 user://mods/*/Controller.gd 里找到的控制器各创建一个到 /root。
## 具体功能都在各自的 Controller.gd 里，所以两个 mod 不会互相覆盖。
##
## 硬性要求：_ready 第一件事必须是 super()。
## 基类在这里 set_process(false) 并连接各种信号，漏掉会让该角色的 AI 完全失灵。

const CONTROLLER_FILE := "Controller.gd"
const TAG := "[ModLoader]"
const BPB_HOOK_GROUP := "perfect_block_skill_prehook"


## 1.1.6：给其他 mod（如 BetterPerfectBlock）留技能键预拦截钩子；无 hook 时完全等于 super.skill()。
func skill() -> bool:
	for hook in get_tree().get_nodes_in_group(BPB_HOOK_GROUP):
		if hook.has_method("intercept_skill") and bool(hook.call("intercept_skill", player)):
			return false
	return super.skill()


func _ready() -> void:
	super()
	_boot_controllers()


func _boot_controllers() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var root := tree.root
	if root == null:
		return

	var dir := DirAccess.open("user://mods")
	if dir == null:
		return

	for mod_name in dir.get_directories():
		if mod_name.begins_with("_"):
			continue

		var path: String = "user://mods/" + mod_name + "/" + CONTROLLER_FILE
		if not ResourceLoader.exists(path):
			continue

		var key: String = "ctrl_booted__" + mod_name
		if root.has_meta(key):
			continue

		var script = load(path)
		if script == null:
			push_warning(TAG + " 控制器加载失败: " + path)
			continue

		root.set_meta(key, true)
		var node := Node.new()
		node.name = mod_name + "_Controller"
		node.set_script(script)
		root.add_child.call_deferred(node)
		print(TAG, " 已加载控制器: ", mod_name)
