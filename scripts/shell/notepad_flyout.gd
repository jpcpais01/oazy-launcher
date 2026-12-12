class_name NotepadFlyout
extends Flyout
## A small floating notepad that rises from the button beside the search pill.
## One page of plain text, kept in user://notepad.txt and saved as you type.

const FILE := "user://notepad.txt"

var _edit: TextEdit
var _status: Label
var _save_timer: Timer
var _dirty := false


func _init() -> void:
	width = 400.0


func _build() -> void:
	var head := Kit.hbox(8)
	content.add_child(head)
	var ic := Kit.icon_rect("notepad", 16, Color(1, 1, 1, 0.8))
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ic)
	var title := Kit.label("Notepad", 14, 600, App.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_status = Kit.label("", 12, 500, App.TEXT_MUTE)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_status)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Kit.box(Color(0, 0, 0, 0.16), 14, Color(1, 1, 1, 0.06), 1, 12, 8))
	content.add_child(frame)
	_edit = TextEdit.new()
	_edit.custom_minimum_size = Vector2(0, 300)
	_edit.placeholder_text = "Jot something down"
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_edit.caret_blink = true
	_edit.highlight_current_line = false
	for s in ["normal", "focus", "read_only"]:
		_edit.add_theme_stylebox_override(s, Kit.empty(0, 0))
	_edit.add_theme_font_override("font", Kit.font(400))
	_edit.add_theme_font_size_override("font_size", 15)
	_edit.add_theme_color_override("font_color", App.TEXT)
	_edit.add_theme_color_override("font_placeholder_color", App.TEXT_MUTE)
	_edit.add_theme_color_override("caret_color", Color.WHITE)
	_edit.add_theme_color_override("selection_color", Color(App.accent, 0.35))
	_edit.add_theme_color_override("background_color", Color(0, 0, 0, 0))
	_edit.add_theme_constant_override("line_spacing", 4)
	frame.add_child(_edit)

	_edit.text = _load()
	_edit.clear_undo_history()
	_status.text = _count_text()

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.6
	_save_timer.timeout.connect(_save)
	add_child(_save_timer)
	_edit.text_changed.connect(func() -> void:
		_dirty = true
		_status.text = "Editing"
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


## Left-aligned over its button, which sits on the left of the bar.
func _place() -> void:
	var vp := Shell.view_size()
	var r := anchor.get_global_rect() if anchor and is_instance_valid(anchor) else Rect2(Vector2(10, vp.y - 80), Vector2.ZERO)
	var x := clampf(r.position.x - 40.0, 10.0, vp.x - size.x - 10.0)
	position = Vector2(x, r.position.y - size.y - 18.0)


func _pivot() -> Vector2:
	return Vector2(size.x * 0.25, size.y)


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
	var tmp := FILE + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		_dirty = true
		_status.text = "Couldn't save"
		return
	f.store_string(_edit.text)
	f.close()
	var dir := DirAccess.open("user://")
	if dir.file_exists("notepad.txt"):
		dir.remove("notepad.txt")
	if dir.rename("notepad.txt.tmp", "notepad.txt") != OK:
		_dirty = true
		_status.text = "Couldn't save"
		return
	_status.text = _count_text()


func _count_text() -> String:
	var words := _word_count(_edit.text)
	if words == 0:
		return "Saved on this PC"
	return "%d word%s · saved" % [words, "" if words == 1 else "s"]


static func _word_count(t: String) -> int:
	var n := 0
	var in_word := false
	for i in t.length():
		var c := t.unicode_at(i)
		var space := c == 32 or c == 9 or c == 10 or c == 13
		if not space and not in_word:
			n += 1
		in_word = not space
	return n
