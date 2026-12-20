extends Node2D
## 단식 화면: DAY 카운트, 경과 시간, 진행률에 따른 스프라이트 교체, 다가오는 배경.
## 화면을 1.2초 길게 누르면(또는 M 키) 설정 메뉴: 비율, 테두리, 실시간/단계 미리보기, 기간, 전체 화면.

## 화면 비율별 배치. scene: 광대·흑표범 묶음(Scene 노드)을 from 중심에서 to로 옮기고 k배.
## frame: 테두리 [x, y, 폭, 높이]. 웹 버전의 LAYOUTS와 같은 값.
const LAYOUTS := {
	"wide": {
		"size": Vector2(1920, 1080),
		"day": Vector2(960, 110), "time": Vector2(960, 240),
		"bar": Vector2(80, 80), "heart": Vector2(1560, 110), "bpm": Vector2(1735, 110),
		"scene_from": Vector2(1040, 674), "scene_to": Vector2(960, 690), "scene_k": 0.9,
		"frame": Rect2(490, 318, 940, 744),
	},
	"square": {
		"size": Vector2(1080, 1080),
		"day": Vector2(540, 110), "time": Vector2(540, 240),
		"bar": Vector2(60, 320), "heart": Vector2(800, 348), "bpm": Vector2(945, 348),
		"scene_from": Vector2(1040, 674), "scene_to": Vector2(540, 729), "scene_k": 0.815,
		"frame": Rect2(115, 394, 850, 670),
	},
}
## 메뉴를 여는 길게 누르기 시간(초)
const HOLD_TIME := 1.2

## 화면 전체 LCD 색 설정
@export var style: LcdStyle
## DAY 숫자 자릿수
@export var day_digits := 3

@export_group("Hunger")
## 진행률 0일 때와 1일 때의 배고픔 (0~1, 막대가 켜지는 비율)
@export_range(0.0, 1.0) var hunger_start := 0.0
@export_range(0.0, 1.0) var hunger_end := 1.0

@export_group("Heart")
## 진행률 0일 때와 1일 때의 심박수 (BPM)
@export var bpm_start := 72.0
@export var bpm_end := 40.0
## 한 박자 중 하트가 켜져 있는 비율
@export_range(0.05, 0.95) var beat_on_ratio := 0.3
## BPM 숫자 자릿수
@export var bpm_digits := 3
@export_group("")

@onready var day_label: SegmentDisplay = $DayLabel
@onready var time_label: SegmentDisplay = $TimeLabel
@onready var background: ColorRect = $Background
@onready var hunger_bar: LcdBar = $HungerBar
@onready var heart: LcdSegment = $Heart
@onready var bpm_label: SegmentDisplay = $BpmLabel
@onready var frame: LcdFrame = $Frame
## 광대·흑표범 묶음. 비율에 따라 위치와 크기가 바뀜
@onready var scene_root: Node2D = $Scene
## 자식 LcdSegment들이 단계별 그림. 위에서부터 순서대로 하나씩 켜짐
@onready var clown: Node2D = $Scene/Clown
## 자식 LcdSegment들이 위치별 그림. 위에서부터 순서대로 하나씩 켜짐
@onready var panther: Node2D = $Scene/Panther

const STATE_PATH := "user://state.cfg"
const UI_PATH := "user://ui.cfg"
var layout_name := "wide"
var frame_on := true
var hint_on := true
## 저사양 모드: 내부 해상도 낮춤, 30fps 제한, MSAA 끔, 반사판 질감을 한 번만 그려 이미지로 고정
var low_spec := false
const LOW_SCALE := 2.0 / 3.0
const LOW_FPS := 30
var _msaa_default := Viewport.MSAA_DISABLED
var _bg_tex: TextureRect
var current_progress := 0.0
var _points: Array[float] = []
var menu: CanvasLayer
var _badge: Control
var _ring: Control
var _hold_pos = null
var _hold_t := 0.0
var start_unix := 0.0
var end_unix := 0.0
var preview_progress := -1.0
var _beat_phase := 0.0

# --- 디버그 빌드 전용: F2 겹침 검사, 화면 아래 상태 표시 ---
var _debug_label: Label


func _ready() -> void:
	_load_settings()
	_load_ui()
	_compute_points()
	_build_overlay()
	_msaa_default = get_viewport().msaa_2d
	_bg_tex = TextureRect.new()
	_bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.add_child(_bg_tex)
	apply_layout()
	if style:
		style.changed.connect(_apply_reflector)
	if OS.is_debug_build():
		_setup_debug()


func _process(delta: float) -> void:
	var now := Time.get_unix_time_from_system()
	var elapsed := maxf(now - start_unix, 0.0)
	var progress := clampf(elapsed / maxf(end_unix - start_unix, 1.0), 0.0, 1.0)
	if preview_progress >= 0.0:
		progress = clampf(preview_progress, 0.0, 1.0)
		elapsed = progress * (end_unix - start_unix)
	current_progress = progress
	_badge.visible = preview_progress >= 0.0
	_update_hold(delta)

	var total := int(elapsed)
	# 실제 LCD처럼 자릿수를 고정 (빈 자리는 꺼진 세그먼트로 비침)
	day_label.text = "DAY - " + str(total / 86400).lpad(day_digits, "_")
	time_label.text = "%02d:%02d:%02d" % [(total % 86400) / 3600, (total % 3600) / 60, total % 60]

	_light_one(clown, progress)
	_light_one(panther, progress)

	hunger_bar.value = lerpf(hunger_start, hunger_end, progress)

	var bpm := lerpf(bpm_start, bpm_end, progress)
	_beat_phase = fmod(_beat_phase + delta * bpm / 60.0, 1.0)
	heart.lit = _beat_phase < beat_on_ratio
	bpm_label.text = str(roundi(bpm)).lpad(bpm_digits, "_")


## 그룹의 단계 수: lit_in이 빈 자식은 자기 순서 번호, 아니면 lit_in의 최대값으로 셈
func stage_count(group: Node) -> int:
	var n := 0
	for i in group.get_child_count():
		var seg := group.get_child(i) as LcdSegment
		if seg == null:
			continue
		n = maxi(n, (seg.lit_in.max() + 1) if not seg.lit_in.is_empty() else i + 1)
	return n


## 진행률에 해당하는 단계의 세그먼트들을 켬
func _light_one(group: Node, progress: float) -> void:
	var n := stage_count(group)
	if n == 0:
		return
	var idx := mini(int(progress * n), n - 1)
	for i in group.get_child_count():
		var seg := group.get_child(i) as LcdSegment
		if seg:
			seg.lit = (idx in seg.lit_in) if not seg.lit_in.is_empty() else i == idx


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	# 실행 파일 옆의 settings.cfg를 우선, 없으면 프로젝트 안의 것을 씀
	var external := OS.get_executable_path().get_base_dir().path_join("settings.cfg")
	if cfg.load(external) != OK and cfg.load("res://settings.cfg") != OK:
		push_error("settings.cfg를 찾을 수 없습니다.")

	end_unix = _local_to_unix(str(cfg.get_value("time", "end", "")))
	preview_progress = float(cfg.get_value("debug", "preview_progress", -1.0))
	low_spec = bool(cfg.get_value("display", "low_spec", false))

	var start_str := str(cfg.get_value("time", "start", ""))
	if start_str != "":
		start_unix = _local_to_unix(start_str)
	else:
		# 처음 실행 시각을 저장해 두고, 재시작해도 이어서 진행
		var state := ConfigFile.new()
		if state.load(STATE_PATH) == OK and state.has_section_key("time", "start_unix"):
			start_unix = float(state.get_value("time", "start_unix"))
		else:
			start_unix = Time.get_unix_time_from_system()
			state.set_value("time", "start_unix", start_unix)
			state.save(STATE_PATH)

	if end_unix <= start_unix:
		push_error("종료 시각이 시작 시각보다 앞입니다. settings.cfg를 확인하세요.")


## "YYYY-MM-DD HH:MM:SS" (현지 시각) → 유닉스 시간
func _local_to_unix(s: String) -> float:
	if s.strip_edges() == "":
		return 0.0
	var bias_min: int = Time.get_time_zone_from_system().get("bias", 0)
	return Time.get_unix_time_from_datetime_string(s.replace(" ", "T")) - bias_min * 60.0


## 바탕(ColorRect)에 반사판 질감 셰이더를 씌우고 LcdStyle 값을 넘김
func _reflector_material(res: Vector2) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://lcd_reflector.gdshader")
	mat.set_shader_parameter("base_color", style.background)
	mat.set_shader_parameter("grain", style.grain)
	mat.set_shader_parameter("blotch", style.blotch)
	mat.set_shader_parameter("vignette", style.vignette)
	mat.set_shader_parameter("resolution", res)
	return mat


func _apply_reflector() -> void:
	_bg_tex.size = background.size
	if not low_spec:
		background.material = _reflector_material(background.size)
		_bg_tex.visible = false
		return
	# 저사양: 같은 셰이더로 한 번만 그려서 이미지로 고정
	background.material = null
	background.color = style.background
	_bake_reflector()


var _bake_id := 0

func _bake_reflector() -> void:
	_bake_id += 1
	var my_id := _bake_id
	var sz := Vector2i(background.size)
	var vp := SubViewport.new()
	vp.size = sz
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new()
	rect.size = Vector2(sz)
	rect.material = _reflector_material(Vector2(sz))
	vp.add_child(rect)
	add_child(vp)
	await RenderingServer.frame_post_draw
	if my_id == _bake_id and low_spec:
		_bg_tex.texture = ImageTexture.create_from_image(vp.get_texture().get_image())
		_bg_tex.size = background.size
		_bg_tex.visible = true
	vp.queue_free()


# ================= 배치 =================

func apply_layout() -> void:
	var L: Dictionary = LAYOUTS.get(layout_name, LAYOUTS.wide)
	var sz: Vector2 = L.size
	_apply_render_mode(sz)
	background.position = Vector2.ZERO
	background.size = sz
	_place_label(day_label, L.day, sz.x, 140)
	_place_label(time_label, L.time, sz.x, 80)
	_place_label(bpm_label, L.bpm, 250, 80)
	hunger_bar.position = L.bar
	heart.position = L.heart
	var k: float = L.scene_k
	scene_root.scale = Vector2(k, k)
	scene_root.position = L.scene_to - L.scene_from * k
	var fr: Rect2 = L.frame
	frame.position = fr.position
	frame.size = fr.size
	frame.visible = frame_on
	if style:
		_apply_reflector()
	if _debug_label:
		_debug_label.position = Vector2(20, sz.y - 50)


## 저사양이면 내부 해상도를 LOW_SCALE배로 그린 뒤 화면에 맞춰 확대
func _apply_render_mode(sz: Vector2) -> void:
	var w := get_window()
	if low_spec:
		w.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		w.content_scale_size = Vector2i((sz * LOW_SCALE).round())
		w.content_scale_factor = LOW_SCALE
		Engine.max_fps = LOW_FPS
		get_viewport().msaa_2d = Viewport.MSAA_DISABLED
	else:
		w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		w.content_scale_size = Vector2i(sz)
		w.content_scale_factor = 1.0
		Engine.max_fps = 0
		get_viewport().msaa_2d = _msaa_default


func _place_label(c: Control, center: Vector2, w: float, h: float) -> void:
	c.set_anchors_preset(Control.PRESET_TOP_LEFT)
	c.position = Vector2(center.x - w * 0.5, center.y - h * 0.5)
	c.size = Vector2(w, h)


# ================= 메뉴에서 부르는 동작 =================

func set_layout(name: String) -> void:
	layout_name = name
	apply_layout()
	_save_ui()
	menu.sync()


func set_frame(on: bool) -> void:
	frame_on = on
	frame.visible = on
	_save_ui()


func set_low_spec(on: bool) -> void:
	low_spec = on
	apply_layout()
	_save_ui()
	menu.sync()


## 하단 디버그 안내 글씨 보이기/가리기
func set_hint(on: bool) -> void:
	hint_on = on
	if _debug_label:
		_debug_label.visible = on
	_save_ui()
	menu.sync()


## p < 0 이면 실시간, 0~1 이면 그 진행률로 미리보기
func set_preview(p: float) -> void:
	preview_progress = p
	if p >= 0.0:
		current_progress = p
	_save_ui()


## 화면이 바뀌는 시점(광대·흑표범 단계 경계)들 사이를 하나씩 이동
func step(dir: int) -> void:
	if _points.is_empty():
		return
	var cur := current_progress
	var target := _points[0]
	if dir > 0:
		target = _points[-1]
		for p in _points:
			if p > cur + 1e-6:
				target = p
				break
	else:
		for p in _points:
			if p < cur - 1e-6:
				target = p
	set_preview(target)


func set_start_now() -> void:
	start_unix = Time.get_unix_time_from_system()
	_save_ui()
	menu.sync()


## 메뉴의 기간 입력을 적용. 문제가 있으면 오류 문장을, 없으면 빈 문자열을 돌려줌
func set_period(start_text: String, end_text: String) -> String:
	var s := _parse_local(start_text)
	var e := _parse_local(end_text)
	if s < 0.0 or e < 0.0:
		return "형식이 맞지 않습니다. 예: 2027-01-31 18:00:00"
	if e <= s:
		return "종료 시각이 시작 시각보다 뒤여야 합니다."
	start_unix = s
	end_unix = e
	_save_ui()
	return "적용했습니다."


func status_text() -> String:
	var parts := ["진행률 %.1f%%" % (current_progress * 100.0)]
	for pair in [["광대", clown], ["흑표범", panther]]:
		var n := stage_count(pair[1])
		if n > 0:
			parts.append("%s %d/%d" % [pair[0], mini(int(current_progress * n), n - 1) + 1, n])
	if preview_progress >= 0.0:
		parts.append("미리보기")
	return " · ".join(parts)


func unix_to_local(u: float) -> String:
	var bias_min: int = Time.get_time_zone_from_system().get("bias", 0)
	return Time.get_datetime_string_from_unix_time(int(u) + bias_min * 60, true)


func _parse_local(t: String) -> float:
	var re := RegEx.create_from_string("^\\s*(\\d{4})-(\\d{2})-(\\d{2})[ T](\\d{2}):(\\d{2})(?::(\\d{2}))?\\s*$")
	var m := re.search(t)
	if m == null:
		return -1.0
	var sec := m.get_string(6) if m.get_string(6) != "" else "00"
	return _local_to_unix("%s-%s-%s %s:%s:%s" % [m.get_string(1), m.get_string(2), m.get_string(3), m.get_string(4), m.get_string(5), sec])


# ================= 저장 =================

func _load_ui() -> void:
	var c := ConfigFile.new()
	if c.load(UI_PATH) != OK:
		return
	layout_name = str(c.get_value("ui", "layout", layout_name))
	frame_on = bool(c.get_value("ui", "frame", frame_on))
	hint_on = bool(c.get_value("ui", "hint", hint_on))
	low_spec = bool(c.get_value("ui", "low_spec", low_spec))
	preview_progress = float(c.get_value("ui", "preview", preview_progress))
	# 저장된 기간이 올바를 때만 씀 (깨진 값이면 settings.cfg 값 유지)
	var s0 := float(c.get_value("ui", "start_unix", 0.0))
	var e0 := float(c.get_value("ui", "end_unix", 0.0))
	if s0 > 0.0 and e0 > s0:
		start_unix = s0
		end_unix = e0


func _save_ui() -> void:
	var c := ConfigFile.new()
	c.set_value("ui", "layout", layout_name)
	c.set_value("ui", "frame", frame_on)
	c.set_value("ui", "hint", hint_on)
	c.set_value("ui", "low_spec", low_spec)
	c.set_value("ui", "preview", preview_progress)
	c.set_value("ui", "start_unix", start_unix)
	c.set_value("ui", "end_unix", end_unix)
	c.save(UI_PATH)


# ================= 길게 누르기, 미리보기 표시 =================

func _compute_points() -> void:
	# 광대/흑표범 단계가 바뀌는 경계를 모아, 각 구간의 가운데 값을 단계로 씀
	var cuts := {0.0: true, 1.0: true}
	for group in [clown, panther]:
		var n: int = stage_count(group)
		for i in range(1, n):
			cuts[snappedf(float(i) / n, 0.0001)] = true
	var sorted := cuts.keys()
	sorted.sort()
	_points.clear()
	for i in sorted.size() - 1:
		_points.append((sorted[i] + sorted[i + 1]) * 0.5)


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 15
	add_child(layer)

	var badge := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.78, 0.16, 0.16)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 16; sb.content_margin_right = 16
	sb.content_margin_top = 4; sb.content_margin_bottom = 4
	badge.add_theme_stylebox_override("panel", sb)
	var bl := Label.new()
	bl.text = "미리보기 중"
	bl.add_theme_font_size_override("font_size", 22)
	badge.add_child(bl)
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.position = Vector2(-20, 16)
	badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.visible = false
	layer.add_child(badge)
	_badge = badge

	_ring = preload("res://hold_ring.gd").new()
	_ring.visible = false
	layer.add_child(_ring)

	menu = preload("res://touch_menu.gd").new()
	add_child(menu)
	menu.build(self)


func _input(event: InputEvent) -> void:
	if menu.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			menu.close()
			get_viewport().set_input_as_handled()
		return
	# 터치도 마우스 이벤트로 들어옴 (Godot 기본 설정: 터치를 마우스로 흉내)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_hold_pos = event.position
			_hold_t = 0.0
		else:
			_cancel_hold()
	elif event is InputEventMouseMotion and _hold_pos != null:
		if event.position.distance_to(_hold_pos) > 20.0:
			_cancel_hold()


func _update_hold(delta: float) -> void:
	if _hold_pos == null:
		return
	_hold_t += delta
	var k := _hold_t / HOLD_TIME
	_ring.visible = _hold_t > 0.25
	_ring.position = _hold_pos
	_ring.progress = minf(k, 1.0)
	if k >= 1.0:
		_cancel_hold()
		menu.open()


func _cancel_hold() -> void:
	_hold_pos = null
	_ring.visible = false


func _setup_debug() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_debug_label = Label.new()
	_debug_label.position = Vector2(20, LAYOUTS[layout_name].size.y - 50)
	_debug_label.add_theme_font_size_override("font_size", 24)
	_debug_label.add_theme_color_override("font_color", Color.RED)
	layer.add_child(_debug_label)
	_debug_label.text = "DEBUG  <- / -> : step   Esc: real time   M: menu   F: fullscreen   H: hide this   F2: overlap check"
	_debug_label.visible = hint_on


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_M:
			menu.open()
		KEY_RIGHT:
			step(1)
		KEY_LEFT:
			step(-1)
		KEY_ESCAPE:
			set_preview(-1.0)
		KEY_F:
			menu._toggle_fullscreen()
		KEY_H:
			set_hint(not hint_on)
		KEY_F2:
			if OS.is_debug_build():
				_toggle_overlap()


var _overlap: Node2D

func _toggle_overlap() -> void:
	if _overlap:
		_overlap.queue_free()
		_overlap = null
		return
	_overlap = preload("res://overlap_checker.gd").new()
	add_child(_overlap)
	_overlap.check(self)
