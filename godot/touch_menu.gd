extends CanvasLayer
## 설정 메뉴. 화면을 1.2초 길게 누르면 열림 (관람객의 짧은 터치로는 안 열리게). 키보드는 M.
## 메뉴에서 바꾼 값은 user://ui.cfg에 저장되고, settings.cfg보다 우선함.

signal closed

var main: Node  # main.gd

var _panel: PanelContainer
var _btn := {}
var _slider: HSlider
var _info: Label
var _start_edit: LineEdit
var _end_edit: LineEdit
var _msg: Label
var _syncing := false


func _init() -> void:
	layer = 20
	visible = false


func build(owner_main: Node) -> void:
	main = owner_main
	var theme := Theme.new()
	theme.default_font_size = 26
	# 버튼: 평소엔 어두운 회색, 켜진(토글) 상태는 밝은 바탕에 어두운 글자
	var mk := func(bg: Color, border: Color) -> StyleBoxFlat:
		var b := StyleBoxFlat.new()
		b.bg_color = bg
		b.border_color = border
		b.set_border_width_all(2)
		b.set_corner_radius_all(12)
		b.content_margin_left = 22; b.content_margin_right = 22
		return b
	theme.set_stylebox("normal", "Button", mk.call(Color(0.16, 0.16, 0.16), Color(0.33, 0.33, 0.33)))
	theme.set_stylebox("hover", "Button", mk.call(Color(0.21, 0.21, 0.21), Color(0.45, 0.45, 0.45)))
	theme.set_stylebox("pressed", "Button", mk.call(Color(0.94, 0.94, 0.92), Color(0.94, 0.94, 0.92)))
	theme.set_stylebox("hover_pressed", "Button", mk.call(Color(0.86, 0.86, 0.84), Color(0.86, 0.86, 0.84)))
	theme.set_stylebox("focus", "Button", mk.call(Color(0, 0, 0, 0), Color(0.9, 0.25, 0.22)))
	theme.set_color("font_pressed_color", "Button", Color(0.08, 0.08, 0.08))
	theme.set_color("font_hover_pressed_color", "Button", Color(0.08, 0.08, 0.08))
	var le: StyleBoxFlat = mk.call(Color(0.16, 0.16, 0.16), Color(0.33, 0.33, 0.33))
	theme.set_stylebox("normal", "LineEdit", le)
	theme.set_stylebox("focus", "LineEdit", mk.call(Color(0.16, 0.16, 0.16), Color(0.9, 0.25, 0.22)))

	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.04, 0.04, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: close())
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.theme = theme
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.11, 0.11)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(28)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.custom_minimum_size = Vector2(820, 0)
	center.add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	_panel.add_child(v)

	var title := Label.new()
	title.text = "설정"
	title.add_theme_font_size_override("font_size", 34)
	v.add_child(title)

	v.add_child(_caption("화면 비율"))
	v.add_child(_row([_button("wide", "16:9", true), _button("square", "1:1", true), _button("frame", "테두리", true)]))

	v.add_child(_caption("진행"))
	v.add_child(_row([_button("live", "실시간", true), _button("prev", "← 이전 단계"), _button("next", "다음 단계 →")]))
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 1.0
	_slider.step = 0.001
	_slider.custom_minimum_size = Vector2(0, 56)
	_slider.value_changed.connect(func(x): if not _syncing: main.set_preview(x))
	v.add_child(_slider)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 20)
	_info.modulate = Color(1, 1, 1, 0.7)
	v.add_child(_info)

	v.add_child(_caption("기간 (YYYY-MM-DD HH:MM:SS, 이 기기의 현지 시각)"))
	_start_edit = _edit()
	_end_edit = _edit()
	v.add_child(_row([_labeled("시작", _start_edit), _labeled("종료", _end_edit)]))
	v.add_child(_row([_button("apply", "기간 적용"), _button("reset", "시작을 지금으로")]))
	_msg = Label.new()
	_msg.add_theme_font_size_override("font_size", 20)
	_msg.add_theme_color_override("font_color", Color(1, 0.55, 0.5))
	v.add_child(_msg)

	v.add_child(_caption("화면"))
	v.add_child(_row([_button("fullscreen", "전체 화면", true), _button("low", "저사양 모드", true), _button("hint", "하단 안내 글씨", true)]))
	_btn.hint.visible = OS.is_debug_build()

	var close_btn := _button("close", "닫기")
	close_btn.custom_minimum_size = Vector2(0, 64)
	v.add_child(close_btn)

	_btn.wide.pressed.connect(func(): main.set_layout("wide"))
	_btn.square.pressed.connect(func(): main.set_layout("square"))
	_btn.frame.pressed.connect(func(): main.set_frame(_btn.frame.button_pressed))
	_btn.live.pressed.connect(func(): main.set_preview(-1.0))
	_btn.prev.pressed.connect(func(): main.step(-1))
	_btn.next.pressed.connect(func(): main.step(1))
	_btn.apply.pressed.connect(_apply_period)
	_btn.reset.pressed.connect(func(): main.set_start_now())
	_btn.fullscreen.pressed.connect(_toggle_fullscreen)
	_btn.low.pressed.connect(func(): main.set_low_spec(_btn.low.button_pressed))
	_btn.hint.pressed.connect(func(): main.set_hint(_btn.hint.button_pressed))
	_btn.close.pressed.connect(close)


func open() -> void:
	visible = true
	sync()
	_msg.text = ""
	_btn.close.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


## main의 현재 상태를 버튼과 입력칸에 반영
func sync() -> void:
	if main == null:
		return
	_syncing = true
	_btn.wide.button_pressed = main.layout_name == "wide"
	_btn.square.button_pressed = main.layout_name == "square"
	_btn.frame.button_pressed = main.frame_on
	_btn.hint.button_pressed = main.hint_on
	_btn.low.button_pressed = main.low_spec
	_btn.live.button_pressed = main.preview_progress < 0.0
	_btn.fullscreen.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	_slider.value = main.current_progress
	if not _start_edit.has_focus():
		_start_edit.text = main.unix_to_local(main.start_unix)
	if not _end_edit.has_focus():
		_end_edit.text = main.unix_to_local(main.end_unix)
	_syncing = false


func _process(_d: float) -> void:
	if visible and main:
		_info.text = main.status_text()
		_syncing = true
		_slider.value = main.current_progress
		_btn.live.button_pressed = main.preview_progress < 0.0
		_syncing = false


func _apply_period() -> void:
	var err: String = main.set_period(_start_edit.text, _end_edit.text)
	_msg.text = err
	sync()


func _toggle_fullscreen() -> void:
	var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)
	sync()


func _caption(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 20)
	l.modulate = Color(1, 1, 1, 0.65)
	return l


func _row(items: Array) -> HFlowContainer:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", 12)
	r.add_theme_constant_override("v_separation", 12)
	for it in items:
		r.add_child(it)
	return r


func _button(key: String, text: String, toggle := false) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = toggle
	b.custom_minimum_size = Vector2(120, 64)
	_btn[key] = b
	return b


func _edit() -> LineEdit:
	var e := LineEdit.new()
	e.custom_minimum_size = Vector2(340, 60)
	e.virtual_keyboard_enabled = true
	return e


func _labeled(t: String, c: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 20)
	box.add_child(l)
	box.add_child(c)
	return box
