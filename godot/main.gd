extends Node2D
## 단식 화면: DAY 카운트, 경과 시간, 진행률에 따른 스프라이트 교체, 다가오는 배경.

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
## 자식 LcdSegment들이 단계별 그림. 위에서부터 순서대로 하나씩 켜짐
@onready var clown: Node2D = $Clown
## 자식 LcdSegment들이 위치별 그림. 위에서부터 순서대로 하나씩 켜짐
@onready var panther: Node2D = $Panther

const STATE_PATH := "user://state.cfg"
var start_unix := 0.0
var end_unix := 0.0
var preview_progress := -1.0
var _beat_phase := 0.0

# --- 디버그: ←/→ 로 단계 넘기기, Esc 로 실제 시간 복귀 (디버그 빌드에서만) ---
var _debug_points: Array[float] = []
var _debug_index := -1
var _debug_label: Label


func _ready() -> void:
	_load_settings()
	if style:
		_apply_reflector()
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
func _apply_reflector() -> void:
	var mat := background.material as ShaderMaterial
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = preload("res://lcd_reflector.gdshader")
		background.material = mat
	mat.set_shader_parameter("base_color", style.background)
	mat.set_shader_parameter("grain", style.grain)
	mat.set_shader_parameter("blotch", style.blotch)
	mat.set_shader_parameter("vignette", style.vignette)
	mat.set_shader_parameter("resolution", background.size)


func _setup_debug() -> void:
	# 광대/흑표범 단계가 바뀌는 경계를 모아, 각 구간의 가운데 값을 단계로 씀
	var cuts := {0.0: true, 1.0: true}
	for group in [clown, panther]:
		var n: int = stage_count(group)
		for i in range(1, n):
			cuts[snappedf(float(i) / n, 0.0001)] = true
	var sorted := cuts.keys()
	sorted.sort()
	for i in sorted.size() - 1:
		_debug_points.append((sorted[i] + sorted[i + 1]) * 0.5)

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_debug_label = Label.new()
	_debug_label.position = Vector2(20, 1030)
	_debug_label.add_theme_font_size_override("font_size", 24)
	_debug_label.add_theme_color_override("font_color", Color.RED)
	layer.add_child(_debug_label)
	_update_debug_label()


func _unhandled_input(event: InputEvent) -> void:
	if _debug_label == null or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_RIGHT:
			_debug_index = mini(_debug_index + 1, _debug_points.size() - 1)
		KEY_LEFT:
			_debug_index = maxi(_debug_index - 1, 0)
		KEY_ESCAPE:
			_debug_index = -1
		KEY_F2:
			_toggle_overlap()
			return
		_:
			return
	preview_progress = _debug_points[_debug_index] if _debug_index >= 0 else -1.0
	_update_debug_label()


func _update_debug_label() -> void:
	if _debug_index < 0:
		_debug_label.text = "DEBUG  <- / -> : step   F2: overlap check"
	else:
		_debug_label.text = "DEBUG  %d / %d  (progress %.3f)  Esc: real time" % [
			_debug_index + 1, _debug_points.size(), preview_progress]


var _overlap: Node2D

func _toggle_overlap() -> void:
	if _overlap:
		_overlap.queue_free()
		_overlap = null
		return
	_overlap = preload("res://overlap_checker.gd").new()
	add_child(_overlap)
	_overlap.check(self)
