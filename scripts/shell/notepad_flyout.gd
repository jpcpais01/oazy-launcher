class_name NotepadFlyout
extends Flyout
## A small floating notepad that rises from the button beside the search pill.
## One page of plain text, kept in user://notepad.txt and saved as you type.
## Text size: the - / + at the top, Ctrl+wheel, or Ctrl+= / Ctrl+- / Ctrl+0.

const FILE := "user://notepad.txt"
const SIZE_MIN := 11
const SIZE_MAX := 40
const SIZE_KEY := "notepad_font_size"

var _edit: TextEdit
var _status: Label
var _size_label: Label
var _save_timer: Timer
var _dirty := false


func _init() -> void:
	width = 460.0


func _build() -> void:
	content.add_theme_constant_override("separation", 10)
	var head := Kit.hbox(2)
	content.add_child(head)
	var title := Kit.label("Notes", 13, 600, App.TEXT_DIM)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	head.add_child(Kit.spacer(0, 0, true))
	# Only ever says something when saving went wrong; saving is otherwise silent.
	_status = Kit.label("", 12, 500, App.TEXT_MUTE)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_status)
	head.add_child(Kit.spacer(8))
	head.add_child(_step_button("minus", "Smaller text (Ctrl+scroll)", -1))
	_size_label = Kit.label("", 12, 500, App.TEXT_MUTE)
	_size_label.custom_minimum_size.x = 26
	_size_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_size_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_size_label.tooltip_text = "Text size"
	_size_label.mouse_filter = Control.MOUSE_FILTER_PASS
	head.add_child(_size_label)
	head.add_child(_step_button("plus", "Larger text (Ctrl+scroll)", 1))

	var line := HSeparator.new()
	line.add_theme_stylebox_override("separator", Kit._line_box())
	content.add_child(line)

	_edit = TextEdit.new()
	_edit.custom_minimum_size = Vector2(0, 380)
	_edit.placeholder_text = "Write anything"
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_edit.caret_blink = true
	_edit.highlight_current_line = false
	for s in ["normal", "focus", "read_only"]:
		_edit.add_theme_stylebox_override(s, Kit.empty(0, 2))
	_edit.add_theme_font_override("font", Kit.font(400))
	_edit.add_theme_color_override("font_color", App.TEXT)
	_edit.add_theme_color_override("font_placeholder_color", App.TEXT_MUTE)
	_edit.add_theme_color_override("caret_color", Color.WHITE)
	_edit.add_theme_color_override("selection_color", Color(App.accent, 0.35))
	_edit.add_theme_color_override("background_color", Color(0, 0, 0, 0))
	_slim_scrollbar(_edit.get_v_scroll_bar())
	_edit.gui_input.connect(_on_edit_input)
	content.add_child(_edit)
	_apply_size(int(Settings.get_value(SIZE_KEY)))

	_edit.text = _load()
	_edit.clear_undo_history()

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.6
	_save_timer.timeout.connect(_save)
	add_child(_save_timer)
	_edit.text_changed.connect(func() -> void:
		_dirty = true
		_save_timer.start()
	)
	opened_changed.connect(func(open: bool) -> void:
		if open:
			_edit.call_deferred("grab_focus")
		else:
			_save()
	)
	tree_exiting.connect(_save)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save()


# --- Text size -----------------------------------------------------------------------

func _step_button(icon_name: String, tip: String, step: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(26, 26)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = tip
	b.icon = Icons.tex(icon_name, 14, Color.WHITE)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_color_override("icon_normal_color", Color(1, 1, 1, 0.5))
	b.add_theme_color_override("icon_hover_color", Color(1, 1, 1, 0.9))
	b.add_theme_color_override("icon_pressed_color", Color.WHITE)
	b.add_theme_color_override("icon_hover_pressed_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", Kit.box(Color(1, 1, 1, 0.0), 8))
	b.add_theme_stylebox_override("hover", Kit.box(Color(1, 1, 1, 0.08), 8))
	b.add_theme_stylebox_override("pressed", Kit.box(Color(1, 1, 1, 0.14), 8))
	b.add_theme_stylebox_override("hover_pressed", Kit.box(Color(1, 1, 1, 0.14), 8))
	b.pressed.connect(func() -> void: _change_size(step))
	return b


func _change_size(step: int) -> void:
	var px := clamp_size(int(Settings.get_value(SIZE_KEY)) + step)
	Settings.set_value(SIZE_KEY, px)
	_apply_size(px)


func _apply_size(px: int) -> void:
	px = clamp_size(px)
	_edit.add_theme_font_size_override("font_size", px)
	_edit.add_theme_constant_override("line_spacing", roundi(px * 0.3))
	_size_label.text = str(px)


static func clamp_size(px: int) -> int:
	return clampi(px, SIZE_MIN, SIZE_MAX)


func _on_edit_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.ctrl_pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_change_size(1)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_change_size(-1)
		else:
			return
		_edit.accept_event()
	elif e is InputEventKey and e.pressed and e.is_command_or_control_pressed():
		match e.keycode:
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				_change_size(1)
			KEY_MINUS, KEY_KP_SUBTRACT:
				_change_size(-1)
			KEY_0, KEY_KP_0:
				_change_size(int(Settings.DEFAULTS[SIZE_KEY]) - int(Settings.get_value(SIZE_KEY)))
			_:
				return
		_edit.accept_event()


static func _slim_scrollbar(bar: ScrollBar) -> void:
	bar.custom_minimum_size.x = 6
	bar.add_theme_stylebox_override("scroll", Kit.empty())
	bar.add_theme_stylebox_override("scroll_focus", Kit.empty())
	bar.add_theme_stylebox_override("grabber", Kit.box(Color(1, 1, 1, 0.14), 3))
	bar.add_theme_stylebox_override("grabber_highlight", Kit.box(Color(1, 1, 1, 0.24), 3))
	bar.add_theme_stylebox_override("grabber_pressed", Kit.box(Color(1, 1, 1, 0.3), 3))


# --- Placement -----------------------------------------------------------------------

## Left-aligned over its button, which sits on the left of the bar.
func _place() -> void:
	var vp := Shell.view_size()
	var r := anchor.get_global_rect() if anchor and is_instance_valid(anchor) else Rect2(Vector2(10, vp.y - 80), Vector2.ZERO)
	var x := clampf(r.position.x - 40.0, 10.0, vp.x - size.x - 10.0)
	position = Vector2(x, r.position.y - size.y - 18.0)


func _pivot() -> Vector2:
	return Vector2(size.x * 0.25, size.y)


# --- Saving --------------------------------------------------------------------------

func _load() -> String:
	if not FileAccess.file_exists(FILE):
		return ""
	return FileAccess.get_file_as_string(FILE)


## Writes beside the file and swaps it in, so a crash never leaves it half written.
func _save() -> void:
	if not _dirty or _edit == null:
		return
	_dirty = false
	if _save_timer:
		_save_timer.stop()
	var f := FileAccess.open(FILE + ".tmp", FileAccess.WRITE)
	if f == null:
		_failed()
		return
	f.store_string(_edit.text)
	f.close()
	var dir := DirAccess.open("user://")
	if dir.file_exists("notepad.txt"):
		dir.remove("notepad.txt")
	if dir.rename("notepad.txt.tmp", "notepad.txt") != OK:
		_failed()
		return
	_status.text = ""


func _failed() -> void:
	_dirty = true
	_status.text = "Couldn't save"
