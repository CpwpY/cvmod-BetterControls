extends Node
## 多指触控（BetterControls 1.2.0）— 手机端新操作方式，替代游戏的轮盘 / 箭头。
## 1.2.0 仅适配 0.73.0：后排规则下，后排球员在前排区起跳/空中的扣球与高球会被官方拦截；
## 本 mod 的平扣/钉地板按钮和自由出球滑动在调用官方输入前检查 is_back_row_attack_blocked() 并让路，
## 不再发起必被拒绝的 atk_rpc/按键（不影响前排/未启用后排规则的正常出球与后排上球）。
##
## 两种模式，跟随游戏的「辅助进攻」开关（SupportAtk）自动切换：
##   辅助进攻（true） → 12 键，无滑动
##   自由出球（false）→ 8 键 + 滑动区
##
## 布局编辑入口挂在「设置 → 操作 → 自定义触控」里：
##   可以按模式分别编辑、单个按钮独立调大小、一键恢复默认。

const LAYOUT_PATH := "user://BetterControls_layout.json"
## 旧版（开盘 / KaiPan）的布局文件，用于迁移
const LEGACY_LAYOUT_PATH := "user://KaiPan_layout.json"
## 布局/设置的备份：主文件丢失或损坏时恢复，旧版卸载钩子不会删除它
const LAYOUT_BACKUP_PATH := "user://BetterControls_layout.backup.json"
## 轨迹宽度设置
const UI_SETTING_FILE := "user://BetterControls_ui.json"
const UI_SETTING_BACKUP_FILE := "user://BetterControls_ui.backup.json"
const TAG := "[BetterControls]"

const KIND_HOLD := "hold"
const KIND_TAP := "tap"
const KIND_DIG := "dig"

## 辅助进攻（12 键）
const SET_ASSIST := [
	{"id": "a_jump",   "label": "跳",     "kind": KIND_HOLD, "action": "Jump"},
	{"id": "a_dash",   "label": "冲刺",   "kind": KIND_TAP,  "action": "Dash"},
	{"id": "a_skill",  "label": "技能",   "kind": KIND_TAP,  "action": "Skill"},
	{"id": "a_defend", "label": "防御",   "kind": KIND_TAP,  "action": "Defend"},
	{"id": "a_soft",   "label": "平扣",   "kind": KIND_TAP,  "action": "SoftAtk"},
	{"id": "a_heavy",  "label": "钉地板", "kind": KIND_TAP,  "action": "HeavyAtk"},
	{"id": "a_k",      "label": "慢传",   "kind": KIND_TAP,  "action": "DefendDig"},
	{"id": "a_l",      "label": "快传",   "kind": KIND_TAP,  "action": "PassBall"},
	{"id": "a_o",      "label": "吊球",   "kind": KIND_TAP,  "action": "DropBall"},
	{"id": "a_i",      "label": "垫高",   "kind": KIND_TAP,  "action": "AtkDig"},
	{"id": "a_rk",     "label": "后慢传", "kind": KIND_DIG,  "dig": 0, "cancel": true},
	{"id": "a_rl",     "label": "后快传", "kind": KIND_DIG,  "dig": 2, "cancel": true},
]

## 自由出球（8 键 + 滑动）
const SET_FREE := [
	{"id": "f_jump",   "label": "跳",   "kind": KIND_HOLD, "action": "Jump"},
	{"id": "f_dash",   "label": "冲刺", "kind": KIND_TAP,  "action": "Dash"},
	{"id": "f_skill",  "label": "技能", "kind": KIND_TAP,  "action": "Skill"},
	{"id": "f_k",      "label": "慢传", "kind": KIND_TAP,  "action": "DefendDig"},
	{"id": "f_l",      "label": "快传", "kind": KIND_TAP,  "action": "PassBall"},
	{"id": "f_i",      "label": "垫高", "kind": KIND_TAP,  "action": "AtkDig"},
	{"id": "f_o",      "label": "吊球", "kind": KIND_TAP,  "action": "DropBall"},
	{"id": "f_defend", "label": "防御", "kind": KIND_TAP,  "action": "Defend"},
]

const SWIPE_MIN := 26.0
const SIZE_MIN := 40.0
const SIZE_MAX := 180.0
const OPACITY_MIN := 0.1
const OPACITY_MAX := 1.0

## 0.72.10 兼容：游戏改为「按 Jump 开完美格挡」，旧的空中向上冲刺开窗路径被移除。
## 这里沿用旧版竖直判定（与 Vector2.UP 夹角 ≤35°），只负责让冲刺键复走官方 Jump 路径；
## 是否合法仍由游戏 can_open_perfect_block() 决定，窗口时长/体力代价/同步全部用官方规则。
const LEGACY_PERFECT_BLOCK_UP_DOT := 0.819152

## 发球持球时，这些出球动作统一改成「垫高球抛球」（AtkDig）
const SERVE_TOSS_ACTIONS := ["AtkDig", "DefendDig", "PassBall", "DropBall", "SoftAtk", "HeavyAtk"]

var _layer: CanvasLayer
var _root: Control

## 轨迹（复用箭头模式 UI）
var _trail: Line2D
var _trail_sprite: Sprite2D
var _trail_tween: Tween

## 轨迹头尾宽度（像素）
var _trail_w_start := 0.0     # points[0] 端：按下点
var _trail_w_end := 0.0       # points[1] 端：手指
var _trail_min_w := 0.0       # 原版箭头最细处，作滑块下限
var _trail_max_w := 10.0      # 原版箭头最粗处，作滑块上限
var _row_start: Control
var _row_end: Control
var _rows_ready := false

## 布局编辑 UI
var _toolbar: Control
var _btn_mode: Button
var _btn_reset: Button
var _slider: HSlider
var _lbl_size: Label
var _slider_opacity: HSlider
var _lbl_opacity: Label
var _rename_edit: LineEdit
var _btn_delete: Button
var _hint: Label
var _settings_entry: Button

var _defs := {}
var _buttons := {}
var _positions := {}        # id -> 中心点
var _sizes := {}            # id -> 直径
var _labels := {}           # id -> 自定义文字
var _hidden := {}           # id -> true 表示已被删除

var _mode := ""             # 对局中的模式 assist / free
var _edit_mode := false
var _edit_key := "assist"   # 正在编辑哪套布局
var _selected := ""

var _icon_diameter := 76.0
var _opacity := 1.0
var _last_vp := Vector2.ZERO
var _ui_ready := false

# 对局手势
var _touch_active := false
var _touch_start := Vector2.ZERO
var _press_id := ""
var _is_swipe := false
var _start_right := false      # 本次触摸是否从屏幕右半区起手
var _touch_index := -1         # 正在参与手势的手指编号
var _blocked_index := -1       # 被拒绝的手指（左半区空白处）

# 编辑手势
var _edit_press := Vector2.ZERO
var _edit_drag_id := ""
var _edit_moved := false


func _ready() -> void:
	name = "BetterControls_Controller"
	print(TAG, " 控制器启动")
	_build_ui()


# ============================ 构建 ============================

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 100
	get_tree().root.add_child.call_deferred(_layer)

	_root = Control.new()
	_root.name = "BetterControlsUI"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child.call_deferred(_root)

	await get_tree().process_frame
	if not is_instance_valid(_root):
		return
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_trail()
	_build_buttons(SET_ASSIST)
	_build_buttons(SET_FREE)
	_build_toolbar()
	_build_hint()
	_ui_ready = true
	print(TAG, " UI 就绪，按钮 ", _buttons.size(), " 个")


func _build_trail() -> void:
	var scene = load("res://Scene/MobileControl/mouse_line.tscn")
	if scene == null:
		return
	_trail = scene.instantiate()
	if _trail == null:
		return

	# 先用原版参数量出「最细 / 最粗」宽度，作为两个滑块的上限下限
	var base_w: float = _trail.width
	var curve: Curve = _trail.width_curve
	var s0: float = curve.sample(0.0) if curve != null else 1.0
	var s1: float = curve.sample(1.0) if curve != null else 1.0
	var w0: float = base_w * s0
	var w1: float = base_w * s1
	_trail_min_w = minf(w0, w1)
	_trail_max_w = maxf(w0, w1)
	if _trail_max_w - _trail_min_w < 0.5:
		_trail_max_w = _trail_min_w + 10.0

	# 删除箭头精灵（只影响本实例，不影响游戏原生箭头模式）
	if _trail.get_child_count() > 0:
		_trail_sprite = _trail.get_child(0) as Sprite2D
		if _trail_sprite != null and is_instance_valid(_trail_sprite):
			_trail_sprite.visible = false

	_trail.visible = false
	_trail.modulate = Color(1, 1, 1, 0)
	_root.add_child(_trail)

	# 默认：起点粗、终点细（头细尾粗）
	_trail_w_start = _trail_max_w
	_trail_w_end = _trail_min_w
	_load_ui_settings()
	_apply_trail_width()
	print(TAG, " 轨迹宽度范围: %.1f ~ %.1f px" % [_trail_min_w, _trail_max_w])


func _apply_trail_width() -> void:
	if _trail == null or not is_instance_valid(_trail):
		return
	var c := Curve.new()
	c.add_point(Vector2(0.0, _trail_w_start))
	c.add_point(Vector2(1.0, _trail_w_end))
	# width 设 1，曲线的值就等于像素宽度
	_trail.width = 1.0
	_trail.width_curve = c
	_trail.antialiased = true


# ---------------------------- 宽度设置持久化 ----------------------------

func _load_ui_settings() -> void:
	var d := _read_json_dict([UI_SETTING_FILE, UI_SETTING_BACKUP_FILE])
	if d.has("start"):
		_trail_w_start = clampf(float(d["start"]), _trail_min_w, _trail_max_w)
	if d.has("end"):
		_trail_w_end = clampf(float(d["end"]), _trail_min_w, _trail_max_w)


func _save_ui_settings() -> void:
	var txt := JSON.stringify({"start": _trail_w_start, "end": _trail_w_end}, "\t")
	_write_text(UI_SETTING_FILE, txt)
	_write_text(UI_SETTING_BACKUP_FILE, txt)


func _read_json_dict(paths: Array) -> Dictionary:
	# 依次尝试主文件、备份、旧版文件；第一个能解析成 Dictionary 的文件生效。
	for path in paths:
		if not FileAccess.file_exists(path):
			continue
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var txt := f.get_as_text()
		f.close()
		var parsed = JSON.parse_string(txt)
		if parsed is Dictionary:
			return parsed
	return {}


func _write_text(path: String, txt: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(txt)
	f.close()


func _build_buttons(defs: Array) -> void:
	for def in defs:
		var id: String = str(def["id"])
		_defs[id] = def

		var b := Button.new()
		b.name = "BC_" + id
		b.text = str(def["label"])
		b.focus_mode = Control.FOCUS_NONE
		# 不吃触摸：手势统一由 _input 处理，才能区分点击 / 滑动
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.visible = false
		_root.add_child(b)
		_buttons[id] = b


func _build_toolbar() -> void:
	_toolbar = Control.new()
	_toolbar.name = "BC_Toolbar"
	_toolbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toolbar.visible = false
	_root.add_child(_toolbar)

	var vp := _viewport_size()

	# 第一行：模式切换 / 恢复默认 / 改名
	var y1 := 88.0
	_btn_mode = _make_button("模式：辅助进攻", Vector2(16, y1), Vector2(200, 52))
	_btn_mode.pressed.connect(_toggle_edit_key)
	_toolbar.add_child(_btn_mode)

	_btn_reset = _make_button("恢复默认", Vector2(228, y1), Vector2(130, 52))
	_btn_reset.pressed.connect(_reset_layout)
	_toolbar.add_child(_btn_reset)

	_rename_edit = LineEdit.new()
	_rename_edit.name = "BC_Rename"
	_rename_edit.placeholder_text = "选中按钮后可改名"
	_rename_edit.position = Vector2(370, y1)
	_rename_edit.size = Vector2(300, 52)
	_rename_edit.custom_minimum_size = Vector2(300, 52)
	_rename_edit.max_length = 8
	_rename_edit.add_theme_font_size_override("font_size", 20)
	_rename_edit.text_submitted.connect(_on_rename_submitted)
	_rename_edit.focus_exited.connect(_commit_rename)
	_toolbar.add_child(_rename_edit)

	_btn_delete = _make_button("删除按键", Vector2(686, y1), Vector2(140, 52))
	_btn_delete.pressed.connect(_on_delete_pressed)
	_btn_delete.disabled = true
	_toolbar.add_child(_btn_delete)

	# 第二行：大小滑块 + 选中信息
	var y2 := 152.0
	_slider = HSlider.new()
	_slider.min_value = SIZE_MIN
	_slider.max_value = SIZE_MAX
	_slider.step = 1.0
	_slider.value = _icon_diameter
	_slider.position = Vector2(16, y2 + 4)
	_slider.size = Vector2(520, 44)
	_slider.custom_minimum_size = Vector2(520, 44)
	_slider.value_changed.connect(_on_size_changed)
	_toolbar.add_child(_slider)

	_lbl_size = Label.new()
	_lbl_size.text = "选中一个按钮调大小/改名"
	_lbl_size.add_theme_font_size_override("font_size", 20)
	_lbl_size.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_lbl_size.position = Vector2(548, y2 + 8)
	_lbl_size.size = Vector2(vp.x - 566.0, 40)
	_toolbar.add_child(_lbl_size)

	# 第三行：按钮不透明度（全部按键）
	var y3 := 212.0
	var lbl_op := Label.new()
	lbl_op.text = "按钮不透明度"
	lbl_op.add_theme_font_size_override("font_size", 20)
	lbl_op.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	lbl_op.position = Vector2(16, y3 + 8)
	lbl_op.size = Vector2(180, 40)
	_toolbar.add_child(lbl_op)

	_slider_opacity = HSlider.new()
	_slider_opacity.min_value = OPACITY_MIN
	_slider_opacity.max_value = OPACITY_MAX
	_slider_opacity.step = 0.05
	_slider_opacity.value = _opacity
	_slider_opacity.position = Vector2(210, y3 + 4)
	_slider_opacity.size = Vector2(420, 44)
	_slider_opacity.custom_minimum_size = Vector2(420, 44)
	_slider_opacity.value_changed.connect(_on_opacity_changed)
	_toolbar.add_child(_slider_opacity)

	_lbl_opacity = Label.new()
	_lbl_opacity.text = "%d%%" % roundi(_opacity * 100.0)
	_lbl_opacity.add_theme_font_size_override("font_size", 20)
	_lbl_opacity.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_lbl_opacity.position = Vector2(640, y3 + 8)
	_lbl_opacity.size = Vector2(120, 40)
	_toolbar.add_child(_lbl_opacity)


func _make_button(text: String, pos: Vector2, sz: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.position = pos
	b.size = sz
	b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", 20)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.12)
	sb.border_color = Color(1, 1, 1, 0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", sb)

	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = Color(1, 1, 1, 0.32)
	b.add_theme_stylebox_override("pressed", sb_p)

	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	return b


func _build_hint() -> void:
	_hint = Label.new()
	_hint.text = "拖动按钮改位置 · 点一下选中后拖滑块改大小 · 在上面输入框改名 · 不透明度对全部按键生效"
	_hint.visible = false
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	_hint.position = Vector2(16, 270)
	_root.add_child(_hint)


# ============================ 布局数据 ============================

func _viewport_size() -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return Vector2(1000, 625)
	return vp.get_visible_rect().size


func _default_diameter() -> float:
	return clampf(_viewport_size().y * 0.105, 54.0, 104.0)


func _default_positions(key: String) -> Dictionary:
	var vp := _viewport_size()
	var cx := vp.x - 14.0
	var cy := vp.y - 14.0
	var out := {}

	if key == "assist":
		var inner_r := vp.y * 0.34
		var outer_r := vp.y * 0.62
		for i in SET_ASSIST.size():
			var t := float(i % 6) / 5.0
			var a := deg_to_rad(184.0 + t * 70.0)
			var r := inner_r if i < 6 else outer_r
			out[str(SET_ASSIST[i]["id"])] = Vector2(cx + cos(a) * r, cy + sin(a) * r)
	else:
		var r2 := vp.y * 0.60
		for i in SET_FREE.size():
			var t := float(i) / float(SET_FREE.size() - 1)
			var a := deg_to_rad(184.0 + t * 76.0)
			out[str(SET_FREE[i]["id"])] = Vector2(cx + cos(a) * r2, cy + sin(a) * r2)

	return out


func _all_default_positions() -> Dictionary:
	var out := {}
	for k in ["assist", "free"]:
		var d := _default_positions(k)
		for id in d.keys():
			out[id] = d[id]
	return out


func _load_layout() -> Dictionary:
	# 兼容旧版 mod（KaiPan）存下来的布局；主文件损坏时回退到备份。
	var data := _read_json_dict([LAYOUT_PATH, LAYOUT_BACKUP_PATH, LEGACY_LAYOUT_PATH])
	if data.is_empty():
		return {}
	var out := {}
	for k in data.keys():
		if str(k) == "_opacity":
			out["_opacity"] = float(data[k])
			continue
		var v = data[k]
		if v is Dictionary and v.has("x") and v.has("y"):
			out[str(k)] = {
				"pos": Vector2(float(v["x"]), float(v["y"])),
				"r": float(v.get("r", 0.0)),
				"n": str(v.get("n", "")),
				"h": bool(v.get("h", false)),
			}
	return out


func _save_layout() -> void:
	var data := {}
	for id in _positions.keys():
		var p: Vector2 = _positions[id]
		data[str(id)] = {
			"x": p.x,
			"y": p.y,
			"r": float(_sizes.get(id, _icon_diameter)),
			"n": str(_labels.get(id, "")),
			"h": bool(_hidden.get(id, false)),
		}
	data["_opacity"] = _opacity
	var txt := JSON.stringify(data, "\t")
	_write_text(LAYOUT_PATH, txt)
	_write_text(LAYOUT_BACKUP_PATH, txt)
	print(TAG, " 布局已保存")


func _default_label(id: String) -> String:
	var def: Dictionary = _defs.get(id, {})
	return str(def.get("label", ""))


func _migrate_legacy_label(id: String, txt: String) -> String:
	# 旧版默认名和游戏官方动作名的对应关系；只迁移这些已知旧名，不动玩家自己改的名字。
	match id:
		"a_k", "f_k":
			if txt == "前平":
				return "慢传"
		"a_l", "f_l":
			if txt == "前短":
				return "快传"
		"a_o", "f_o":
			if txt == "前长":
				return "吊球"
		"a_i":
			if txt == "上挑":
				return "垫高"
		"f_i":
			if txt == "上短" or txt == "上挑":
				return "垫高"
		"a_rk":
			if txt == "后平":
				return "后慢传"
		"a_rl":
			if txt == "后短":
				return "后快传"
	return txt


func _ensure_layout(fresh := false) -> void:
	_icon_diameter = _default_diameter()
	_opacity = 1.0

	_positions = _all_default_positions()
	_sizes = {}
	_labels = {}
	_hidden = {}
	for id in _positions.keys():
		_sizes[id] = _icon_diameter
		_labels[id] = _default_label(id)

	var saved := {} if fresh else _load_layout()
	if saved.has("_opacity"):
		_opacity = clampf(float(saved["_opacity"]), OPACITY_MIN, OPACITY_MAX)
	for id in saved.keys():
		if not _positions.has(id):
			continue
		_positions[id] = saved[id]["pos"]
		var r: float = saved[id]["r"]
		if r > 0.0:
			_sizes[id] = clampf(r, SIZE_MIN, SIZE_MAX)
		var n: String = _migrate_legacy_label(id, str(saved[id]["n"]))
		if n != "":
			_labels[id] = n
		if bool(saved[id]["h"]):
			_hidden[id] = true

	for id in _buttons.keys():
		_apply_size(id)
		_apply_label(id)
		_place(id)

	_apply_opacity()
	_refresh_opacity_ui()
	# 重新载入后必须立刻同步可见性，否则被删除的键会重新露出来
	_refresh_visibility()


func _apply_label(id: String) -> void:
	var b = _buttons.get(id)
	if b == null or not is_instance_valid(b):
		return

	var txt: String = str(_labels.get(id, ""))
	if txt == "":
		txt = _default_label(id)
	b.text = txt

	# 文字变长时缩字号，避免溢出圆形
	var d: float = _sizes.get(id, _icon_diameter)
	var fs := clampf(d * 0.26, 14.0, 30.0)
	var n := txt.length()
	if n >= 5:
		fs *= 0.60
	elif n == 4:
		fs *= 0.72
	elif n == 3:
		fs *= 0.86
	b.add_theme_font_size_override("font_size", int(maxf(fs, 12.0)))


func _apply_size(id: String) -> void:
	var b = _buttons.get(id)
	if b == null or not is_instance_valid(b):
		return

	var d: float = _sizes.get(id, _icon_diameter)
	b.custom_minimum_size = Vector2(d, d)
	b.size = Vector2(d, d)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.10)
	sb.border_color = Color(1, 1, 1, 0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(d * 0.5))
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))


func _apply_opacity() -> void:
	for id in _buttons.keys():
		var b = _buttons[id]
		if b == null or not is_instance_valid(b):
			continue
		b.modulate = Color(1.0, 1.0, 1.0, _opacity)


func _refresh_opacity_ui() -> void:
	if is_instance_valid(_slider_opacity):
		_slider_opacity.set_value_no_signal(_opacity)
	if is_instance_valid(_lbl_opacity):
		_lbl_opacity.text = "%d%%" % roundi(_opacity * 100.0)


func _on_opacity_changed(value: float) -> void:
	_opacity = clampf(value, OPACITY_MIN, OPACITY_MAX)
	_apply_opacity()
	if is_instance_valid(_lbl_opacity):
		_lbl_opacity.text = "%d%%" % roundi(_opacity * 100.0)
	_save_layout()


func _place(id: String) -> void:
	var b = _buttons.get(id)
	if b == null or not is_instance_valid(b):
		return
	var p: Vector2 = _positions.get(id, Vector2.ZERO)
	var d: float = _sizes.get(id, _icon_diameter)
	b.position = p - Vector2(d, d) * 0.5


func _place_all() -> void:
	for id in _buttons.keys():
		_place(id)


# ============================ 刷新 ============================

func _refresh_visibility() -> void:
	var key := _edit_key if _edit_mode else _mode
	if key == "":
		key = "assist"
	for id in _buttons.keys():
		var b = _buttons[id]
		if b == null or not is_instance_valid(b):
			continue
		if bool(_hidden.get(id, false)):
			b.visible = false
			continue
		var is_assist: bool = id.begins_with("a_")
		b.visible = (is_assist == (key == "assist"))


func _current_mode() -> String:
	var mc = _mobile_control()
	if mc == null:
		return "assist"
	return "assist" if mc.SupportAtk else "free"


func _process(_delta: float) -> void:
	if not _ui_ready or not is_instance_valid(_root):
		return

	var vp := _viewport_size()
	if vp != _last_vp:
		_last_vp = vp
		if not _edit_mode:
			_ensure_layout()

	var mc = _mobile_control()
	if mc != null:
		_hide_native_action_ui(mc)

	_ensure_settings_entry()
	_ensure_setting_rows()

	var in_custom := _is_custom_touch_open()
	if not in_custom and _edit_mode:
		_set_edit_mode(false)

	_root.visible = (mc != null and mc.visible) or (_edit_mode and in_custom)

	if not _edit_mode:
		var m := _current_mode()
		if m != _mode:
			_mode = m
			_refresh_visibility()
			print(TAG, " 模式 → ", "辅助进攻(12键)" if m == "assist" else "自由出球(8键+滑动)")


func _mobile_control():
	if not is_instance_valid(GameCanvs):
		return null
	var mc = GameCanvs.mobile_control
	if mc == null or not is_instance_valid(mc):
		return null
	return mc


func _hide_native_action_ui(mc) -> void:
	for n in ["ActionDragControl", "ActionButtonControl"]:
		var c = mc.get_node_or_null(n)
		if c is CanvasItem and c.visible:
			c.visible = false


# ============================ 设置里的入口 ============================

func _ensure_settings_entry() -> void:
	if _settings_entry != null and is_instance_valid(_settings_entry):
		return
	if not is_instance_valid(GameCanvs):
		return
	var st = GameCanvs.setting
	if st == null or not is_instance_valid(st):
		return
	var panel = st.mobile_custom_panel
	if panel == null or not is_instance_valid(panel):
		return

	var b := _make_button("多指布局", Vector2(176, 0), Vector2(163, 74))
	b.name = "BetterControlsLayoutButton"
	b.pressed.connect(_on_settings_entry_pressed)
	panel.add_child(b)
	_settings_entry = b
	print(TAG, " 布局入口已挂到「自定义触控」")


func _on_settings_entry_pressed() -> void:
	_set_edit_mode(not _edit_mode)


func _is_custom_touch_open() -> bool:
	if not is_instance_valid(GameCanvs):
		return false
	var st = GameCanvs.setting
	if st == null or not is_instance_valid(st):
		return false
	var panel = st.mobile_custom_panel
	if panel == null or not is_instance_valid(panel):
		return false
	return panel.visible


# ============================ 轨迹宽度设置（设置 → 显示）============

func _to_ratio(w: float) -> float:
	var span: float = _trail_max_w - _trail_min_w
	if span <= 0.0001:
		return 0.0
	return clampf((w - _trail_min_w) / span, 0.0, 1.0)


func _from_ratio(t: float) -> float:
	return _trail_min_w + clampf(t, 0.0, 1.0) * (_trail_max_w - _trail_min_w)


func _ensure_setting_rows() -> void:
	if _rows_ready:
		return
	if not is_instance_valid(GameCanvs):
		return
	var st = GameCanvs.setting
	if st == null or not is_instance_valid(st):
		return
	var dic = st.setting_dic
	if dic == null or not dic.has("显示"):
		return
	var page = dic["显示"]
	if page == null or not is_instance_valid(page):
		return

	var a = _make_width_row("BC_TrailStartW", "多指箭头起点宽度", _on_start_width_changed)
	var b = _make_width_row("BC_TrailEndW", "多指箭头终点宽度", _on_end_width_changed)
	if a == null or b == null:
		return

	page.add_child(a)
	page.add_child(b)
	_row_start = a
	_row_end = b

	# 加进树之后才能设值（@onready 的 slider 才存在）
	a.set("val", _to_ratio(_trail_w_start))
	b.set("val", _to_ratio(_trail_w_end))
	_refresh_row_labels()

	_rows_ready = true
	print(TAG, " 已在「设置 → 显示」加入轨迹宽度条")


func _make_width_row(node_name: String, title: String, cb: Callable):
	var scene = load("res://Scene/Setting/one_setting_slider.tscn")
	if scene == null:
		return null
	var row = scene.instantiate()
	if row == null:
		return null
	row.name = node_name
	row.set("text", title)
	row.set("min_value", 0.0)
	row.set("max_value", 1.0)
	row.connect("on_value_change", cb)
	return row


func _refresh_row_labels() -> void:
	_set_row_percent(_row_start, _trail_w_start)
	_set_row_percent(_row_end, _trail_w_end)


func _set_row_percent(row, width: float) -> void:
	if row == null or not is_instance_valid(row):
		return
	var lbl = row.find_child("PercentLabel", true, false)
	if lbl is Label:
		lbl.text = "%.1f px" % width
		lbl.add_theme_font_size_override("font_size", 15)


func _on_start_width_changed(ratio) -> void:
	_trail_w_start = _from_ratio(float(ratio))
	_apply_trail_width()
	_save_ui_settings()
	_set_row_percent(_row_start, _trail_w_start)


func _on_end_width_changed(ratio) -> void:
	_trail_w_end = _from_ratio(float(ratio))
	_apply_trail_width()
	_save_ui_settings()
	_set_row_percent(_row_end, _trail_w_end)


# ============================ 编辑模式 ============================

func _set_edit_mode(on: bool) -> void:
	if _edit_mode == on:
		return
	_edit_mode = on

	if _settings_entry != null and is_instance_valid(_settings_entry):
		_settings_entry.text = "完成布局" if on else "多指布局"

	if on:
		_edit_key = _current_mode()
		_selected = ""
		_btn_mode.text = "模式：辅助进攻" if _edit_key == "assist" else "模式：自由出球"
		_ensure_layout()
		_refresh_visibility()
		if _rename_edit != null and is_instance_valid(_rename_edit):
			_rename_edit.text = ""
		_refresh_selected_info()
		print(TAG, " 进入布局编辑（", _edit_key, "）")
	else:
		_save_layout()
		_refresh_visibility()
		print(TAG, " 布局编辑结束")

	if is_instance_valid(_toolbar):
		_toolbar.visible = on
	if is_instance_valid(_hint):
		_hint.visible = on


func _toggle_edit_key() -> void:
	_edit_key = "free" if _edit_key == "assist" else "assist"
	_btn_mode.text = "模式：辅助进攻" if _edit_key == "assist" else "模式：自由出球"
	_selected = ""
	if _rename_edit != null and is_instance_valid(_rename_edit):
		_rename_edit.text = ""
	_refresh_selected_info()
	_refresh_visibility()


func _reset_layout() -> void:
	# 不删文件，直接写空对象：下次读出来就是 {}，等于全部回默认；
	# 备份也一起写空，避免恢复时把旧布局又读回来。
	_write_text(LAYOUT_PATH, "{}")
	_write_text(LAYOUT_BACKUP_PATH, "{}")
	_ensure_layout(true)
	_selected = ""
	_lbl_size.text = "已恢复默认"
	print(TAG, " 已恢复默认布局（位置与大小）")


func _on_size_changed(value: float) -> void:
	if not _edit_mode or _selected == "":
		return
	_sizes[_selected] = clampf(value, SIZE_MIN, SIZE_MAX)
	_apply_size(_selected)
	_apply_label(_selected)
	_place(_selected)
	_refresh_selected_info()
	_save_layout()


func _refresh_selected_info() -> void:
	if _lbl_size == null or not is_instance_valid(_lbl_size):
		return

	# 删除按钮只在选中「可删除的按键」时可用
	if _btn_delete != null and is_instance_valid(_btn_delete):
		_btn_delete.disabled = (_selected == "" or not _is_deletable(_selected))

	if _selected == "":
		_lbl_size.text = "选中一个按钮调大小/改名"
		return
	var d: float = _sizes.get(_selected, _icon_diameter)
	var name: String = str(_labels.get(_selected, ""))
	if name == "":
		name = _default_label(_selected)
	_lbl_size.text = "%s  %d px%s" % [name, int(d), "" if _is_deletable(_selected) else "（不可删除）"]


## 可删除的只有：各种传球键、冲刺、技能
func _is_deletable(id: String) -> bool:
	var def: Dictionary = _defs.get(id, {})
	if def.is_empty():
		return false
	var act := str(def.get("action", ""))
	if act == "Dash" or act == "Skill":
		return true
	if str(def.get("kind", "")) == KIND_DIG:
		return true
	if act == "DefendDig" or act == "PassBall" or act == "DropBall" or act == "AtkDig":
		return true
	return false


func _on_delete_pressed() -> void:
	if _selected == "" or not _is_deletable(_selected):
		return
	var b = _buttons.get(_selected)
	if b != null and is_instance_valid(b):
		b.visible = false
	_hidden[_selected] = true
	_save_layout()
	print(TAG, " 已删除按键: ", _selected)
	_selected = ""
	if _rename_edit != null and is_instance_valid(_rename_edit):
		_rename_edit.text = ""
	_refresh_selected_info()


func _on_rename_submitted(_text: String) -> void:
	_commit_rename()


func _commit_rename() -> void:
	if _selected == "":
		return
	if _rename_edit == null or not is_instance_valid(_rename_edit):
		return
	var txt: String = _rename_edit.text.strip_edges()
	if txt == "":
		_labels.erase(_selected)
	else:
		_labels[_selected] = txt
	_apply_label(_selected)
	_refresh_selected_info()
	_save_layout()


# ============================ 输入 ============================

func _input(event: InputEvent) -> void:
	if not _ui_ready:
		return

	if _edit_mode:
		_handle_edit_input(event)
		return

	if _root == null or not _root.visible:
		return

	# 五指追踪：只有「第一只按下的手」参与手势，其余手指一律不理。
	# 否则摇杆那只手指的拖动会被当成右手的滑动。
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touch_index == -1:
				_on_touch_begin(event.index, event.position)
		else:
			if event.index == _touch_index:
				_on_touch_end(event.position)
			elif event.index == _blocked_index:
				_blocked_index = -1
	elif event is InputEventScreenDrag:
		if event.index == _touch_index:
			_on_touch_move(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _touch_index == -1:
				_on_touch_begin(0, event.position)
		else:
			if _touch_index == 0:
				_on_touch_end(event.position)
	elif event is InputEventMouseMotion and _touch_index == 0:
		_on_touch_move(event.position)


func _hit_button(pos: Vector2) -> String:
	var best := ""
	var best_d := 1e9
	for id in _buttons.keys():
		var b = _buttons[id]
		if b == null or not is_instance_valid(b) or not b.visible:
			continue
		# 双保险：即使 visible 状态出问题，已删除的键也绝不参与命中
		if bool(_hidden.get(id, false)):
			continue
		var c: Vector2 = _positions.get(id, Vector2.ZERO)
		var r: float = _sizes.get(id, _icon_diameter) * 0.5
		var d := c.distance_to(pos)
		if d <= r and d < best_d:
			best_d = d
			best = id
	return best


func _within(id: String, pos: Vector2) -> bool:
	var c: Vector2 = _positions.get(id, Vector2.ZERO)
	var r: float = _sizes.get(id, _icon_diameter) * 0.5
	return c.distance_to(pos) <= r


func _highlight(id: String) -> void:
	for k in _buttons.keys():
		var b = _buttons[k]
		if b == null or not is_instance_valid(b):
			continue
		if k == id:
			b.modulate = Color(2.0, 2.0, 2.0, _opacity)
		else:
			b.modulate = Color(1.0, 1.0, 1.0, _opacity)


# ---------------------------- 对局手势 ----------------------------

func _on_touch_begin(index: int, pos: Vector2) -> void:
	_touch_start = pos
	_is_swipe = false

	# 滑动只能从右半区起手（左半区留给摇杆）
	var vp := _viewport_size()
	_start_right = pos.x >= vp.x * 0.5

	_press_id = _hit_button(pos)

	# 左半区空白处：整只手指都不参与手势，既不画线也不出球
	if not _start_right and _press_id == "":
		_blocked_index = index
		_touch_active = false
		return

	_touch_active = true
	_touch_index = index

	if _press_id != "":
		_highlight(_press_id)
		var def: Dictionary = _defs.get(_press_id, {})
		if str(def.get("kind", KIND_TAP)) == KIND_HOLD:
			_send_action(str(def["action"]), true)
		elif _mode == "assist":
			_fire_def(def)


func _on_touch_move(pos: Vector2) -> void:
	if not _touch_active:
		return

	# 只有「从右半区起手 + 离开起始按钮的范围」才算滑动，且位移要够
	if not _is_swipe and _start_right:
		var far := pos.distance_to(_touch_start) >= SWIPE_MIN
		if far:
			if _press_id == "":
				_is_swipe = true
			elif not _within(_press_id, pos):
				_is_swipe = true
		if _is_swipe:
			_highlight("")

	if _is_swipe and _mode == "free":
		_update_trail(pos)


func _on_touch_end(pos: Vector2) -> void:
	if not _touch_active:
		return
	_touch_active = false

	# 蓄力型：整个手势归它
	var is_hold := false
	if _press_id != "":
		var pd: Dictionary = _defs.get(_press_id, {})
		if str(pd.get("kind", KIND_TAP)) == KIND_HOLD:
			is_hold = true
			_send_action(str(pd["action"]), false)

	if not is_hold:
		var moved := pos.distance_to(_touch_start)
		if _press_id != "":
			# 起点在按钮上：还在同一按钮范围内 → 点击；否则 → 滑动
			if _within(_press_id, pos) or moved < SWIPE_MIN:
				_fire_click(_press_id)
			elif _start_right:
				_fire_swipe(pos - _touch_start)
		elif moved >= SWIPE_MIN and _start_right:
			_fire_swipe(pos - _touch_start)

	_highlight("")
	_hide_trail()
	_press_id = ""
	_is_swipe = false
	_start_right = false
	_touch_index = -1


# ---------------------------- 编辑手势 ----------------------------

func _handle_edit_input(event: InputEvent) -> void:
	var pos := Vector2.ZERO
	var is_press := false
	var is_release := false
	var is_drag := false

	if event is InputEventScreenTouch:
		pos = event.position
		is_press = event.pressed
		is_release = not event.pressed
	elif event is InputEventScreenDrag:
		pos = event.position
		is_drag = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
		is_press = event.pressed
		is_release = not event.pressed
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		pos = event.position
		is_drag = true
	else:
		return

	if is_press:
		_edit_press = pos
		_edit_drag_id = _hit_button(pos)
		_edit_moved = false
		if _edit_drag_id != "":
			_highlight(_edit_drag_id)
		return

	if is_drag:
		if _edit_drag_id != "":
			if _edit_press.distance_to(pos) > 6.0:
				_edit_moved = true
			if _edit_moved:
				_positions[_edit_drag_id] = pos
				_place(_edit_drag_id)
				var vp2 := get_viewport()
				if vp2 != null:
					vp2.set_input_as_handled()
		return

	if is_release:
		if _edit_moved:
			_save_layout()
		if _edit_drag_id != "" and not _edit_moved:
			# 点一下：选中，用来调大小 / 改名
			_selected = _edit_drag_id
			var d: float = _sizes.get(_selected, _icon_diameter)
			_slider.set_value_no_signal(d)
			if _rename_edit != null and is_instance_valid(_rename_edit):
				_rename_edit.text = str(_labels.get(_selected, _default_label(_selected)))
			_refresh_selected_info()
		_edit_drag_id = ""
		return


# ============================ 派发 ============================

func _fire_click(id: String) -> void:
	if bool(_hidden.get(id, false)):
		return
	var def: Dictionary = _defs.get(id, {})
	if def.is_empty():
		return
	if _mode == "assist":
		return      # 按下时已触发
	_fire_def(def)


func _fire_def(def: Dictionary) -> void:
	var kind: String = str(def.get("kind", KIND_TAP))

	# 冲刺：和轮盘模式的冲刺键一样，朝左手摇杆的方向冲
	if str(def.get("action", "")) == "Dash":
		_do_dash()
		return
	# 0.73.0 后排规则：平扣/钉地板是攻击动作；后排球员在前排区起跳或滞空时官方会拒绝，
	# 这里直接让路，避免发送注定报错/空挥的动作。未启用后排规则时该方法恒 false。
	var act := str(def.get("action", ""))
	if (act == "SoftAtk" or act == "HeavyAtk") and _is_back_row_attack_blocked(Game.cur_player):
		return

	# 发球持球状态：任何出球键都当作「垫高球抛球」
	if kind != KIND_HOLD and _should_serve_toss(def):
		_toss_serve()
		return

	if kind == KIND_HOLD:
		_send_action(str(def["action"]), true)
		return
	if kind == KIND_TAP:
		_send_action(str(def["action"]), true)
		_send_action(str(def["action"]), false)
		return
	if kind == KIND_DIG:
		_do_dig(int(def["dig"]), bool(def.get("cancel", false)))


# ============================ 发球 ============================
## 原版发球逻辑（AI 的 action_node.service()）：
##   1. 站到端线外（is_in == false），因为 dig() 里「在场上 + is_service + 在地面」会直接报错返回
##   2. ball.disable 时调 dig_rpc(DigType.Atk) —— 这是「抛球」：球脱手 + 上垫的力
##      注意 dig() 的 if ball.disable 分支不会设 ball.atker，所以抛球不计触球
##   3. 起跳后 atk_rpc 击球过网（on_atk_enter 要求腾空，否则报错）
##
## 问题：抛球的力来自 match type:，用 DropBall 会按 pass_ball(team_dir*300) 把球平推出去，
## 之后够不到。所以发球时把任何出球键统一成 Atk（垫高球）。

func _should_serve_toss(def: Dictionary) -> bool:
	var b = RoundManager.ball
	if b == null or not is_instance_valid(b):
		return false
	if not b.disable:
		return false
	var p = Game.cur_player
	if p == null or not is_instance_valid(p):
		return false
	if RoundManager.servicer != p:
		return false

	if str(def.get("kind", KIND_TAP)) == KIND_DIG:
		return true
	return SERVE_TOSS_ACTIONS.has(str(def.get("action", "")))


func _toss_serve() -> void:
	var p = Game.cur_player
	if p == null or not is_instance_valid(p):
		return
	p.dig_rpc(Player.DigType.Atk)
	print(TAG, " 发球抛球（统一按垫高球）")


func _fire_swipe(vec: Vector2) -> void:
	# 辅助进攻模式下没有滑动出球，所有滑动一律忽略
	if _mode != "free":
		return
	var p = Game.cur_player
	if p == null or not is_instance_valid(p):
		return

	var dir := vec.normalized()
	# 0.73.0：自由出球里只有右侧扣球/左上高球属于攻击动作；后排非法起跳让路，左下背传仍可正常垫球。
	if (dir.x >= 0.0 or dir.y < 0.0) and _is_back_row_attack_blocked(p):
		return
	if dir.x < 0.0:
		if dir.y < 0.0:
			p.atk_rpc(Player.AtkType.HighPass)          # 起高球
		else:
			p.dig_rpc(Player.DigType.PassBall, true)    # 背传
	else:
		var d := dir
		if GameCanvs.is_mirror:
			d.x *= -1.0
		p.atk_rpc(Player.AtkType.Null, d)               # 扣球


## 0.73.0 后排进攻规则：官方 Player.is_back_row_attack_blocked()（起跳瞬间所在区域为准）。
## 旧版本没有该方法时返回 false，不改旧路径；在 0.73.0 默认设置（back_row_count=0）也恒 false。
func _is_back_row_attack_blocked(p) -> bool:
	if p == null or not is_instance_valid(p):
		return false
	if p.has_method("is_back_row_attack_blocked"):
		return bool(p.call("is_back_row_attack_blocked"))
	return false


func _team_suffix() -> String:
	var p = Game.cur_player
	if p == null or not is_instance_valid(p):
		return "1"
	var map = Game.map
	if map != null and map.is_same_screen_fight and p.team_dir == -1:
		return "-1"
	return "1"


func _send_action(action_name: String, pressed: bool) -> void:
	if Game == null or Game.cur_player == null:
		return
	var ev := InputEventAction.new()
	ev.action = action_name + _team_suffix()
	ev.pressed = pressed
	Game._input(ev)


## 冲刺：取左手摇杆当前的方向，和轮盘模式 mobile_action_button.gd 的 Dash 逻辑一致
func _do_dash() -> void:
	var p = Game.cur_player
	if p == null or not is_instance_valid(p):
		return
	var mc = _mobile_control()
	if mc == null:
		return
	var md: Vector2 = mc.move_dir
	if md == Vector2.ZERO:
		return
	var dir := md.normalized()
	if GameCanvs.is_mirror:
		dir.x *= -1.0
	# 0.72.10 适配：旧版 p.dash(向上) 会在空中防守时顺带开完美格挡；新版 dash 已不开窗。
	# 仅复刻旧冲刺开窗的前置条件（可冲刺、未受击、非下压、方向向上≤35°、游戏判定可开窗），
	# 然后走 Game._input → Player.input 的 Jump 按下/松开；仍照常执行本次冲刺。
	# 直接合成成对按下+松开，避免 jump_press/跳条悬挂；空中松开不会触发 jump()。
	if p.has_method("can_open_perfect_block") and p.can_dash and not p.is_knocked_back and not p.is_down \
			and dir.y <= -LEGACY_PERFECT_BLOCK_UP_DOT and p.can_open_perfect_block():
		_send_action("Jump", true)
		_send_action("Jump", false)
	p.dash(dir)


func _do_dig(dig_type: int, cancel: bool) -> void:
	var p = Game.cur_player
	if p == null or not is_instance_valid(p):
		return
	p.dig_rpc(dig_type, cancel)


# ============================ 轨迹 ============================

func _update_trail(pos: Vector2) -> void:
	if _trail == null or not is_instance_valid(_trail):
		return

	if not _trail.visible:
		_trail.visible = true
		if _trail_tween != null and _trail_tween.is_valid():
			_trail_tween.kill()

	if _trail.points.size() != 2:
		_trail.clear_points()
		_trail.add_point(_touch_start)
		_trail.add_point(pos)
	else:
		_trail.points[0] = _touch_start
		_trail.points[1] = pos

	var dir := (pos - _touch_start).normalized()
	_trail.modulate = _zone_color(dir)


func _hide_trail() -> void:
	if _trail == null or not is_instance_valid(_trail) or not _trail.visible:
		return
	_trail_tween = create_tween()
	_trail_tween.tween_property(_trail, "modulate:a", 0.0, 0.25)
	_trail_tween.tween_callback(_on_trail_faded)


func _on_trail_faded() -> void:
	if _trail != null and is_instance_valid(_trail):
		_trail.visible = false


func _zone_color(dir: Vector2) -> Color:
	var key := "HeavyAtk"
	if dir.x < 0.0:
		key = "AtkDig" if dir.y < 0.0 else "PassBall"
	var mc = _mobile_control()
	if mc != null:
		var dic = mc.color_dic
		if dic != null and dic.has(key):
			return dic[key]
	return Color.WHITE
