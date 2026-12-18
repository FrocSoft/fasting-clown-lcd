@tool
class_name SegmentDisplay
extends Control
## 7세그먼트 전자시계 표시. 벡터로 직접 그려서 크기를 키워도 깨지지 않음.
## 세그먼트마다 LcdStyle의 반응 시간만큼 서서히 켜지고 꺼짐.
## 지원 문자: 0-9, A, D(d), Y(y), -, :, 공백(반 칸, 그림 없음), _(빈 자리: 꺼진 세그먼트만 비침)

@export var text := "88:88:88":
	set(v):
		text = v
		_update_targets()
		queue_redraw()
@export var digit_height := 120.0:
	set(v): digit_height = v; queue_redraw()
## 숫자 폭 = 높이 × 이 값
@export var digit_aspect := 0.55:
	set(v): digit_aspect = v; queue_redraw()
## 세그먼트 굵기 = 높이 × 이 값
@export var thickness_ratio := 0.11:
	set(v): thickness_ratio = v; queue_redraw()
## 세그먼트 사이 틈 = 높이 × 이 값
@export var gap_ratio := 0.012:
	set(v): gap_ratio = v; queue_redraw()
## 기울기 (0이면 수직)
@export var slant := 0.08:
	set(v): slant = v; queue_redraw()
## 글자 사이 간격 = 높이 × 이 값
@export var spacing_ratio := 0.14:
	set(v): spacing_ratio = v; queue_redraw()
@export var style: LcdStyle:
	set(v):
		if style and style.changed.is_connected(queue_redraw):
			style.changed.disconnect(queue_redraw)
		style = v
		if style:
			style.changed.connect(queue_redraw)
		queue_redraw()

# 비트 순서: a b c d e f g
const MAP := {
	"0": 0b1111110, "1": 0b0110000, "2": 0b1101101, "3": 0b1111001,
	"4": 0b0110011, "5": 0b1011011, "6": 0b1011111, "7": 0b1110000,
	"8": 0b1111111, "9": 0b1111011, "-": 0b0000001, " ": 0, "_": 0,
	"A": 0b1110111, "D": 0b0111101, "Y": 0b0111011,
}

# 글자 자리마다 7개 세그먼트의 현재 밝기와 목표 밝기 (콜론은 0번 칸만 씀)
var _level := PackedFloat32Array()
var _target := PackedFloat32Array()


func _ready() -> void:
	_update_targets()
	_level = _target.duplicate()


func _update_targets() -> void:
	var t := text.to_upper()
	var n := t.length() * 7
	if _target.size() != n:
		_target.resize(n)
		_level.resize(n)
		_level.fill(0.0)
	for i in t.length():
		var ch := t[i]
		var bits: int = 0b1000000 if ch == ":" else MAP.get(ch, 0)
		for s in 7:
			_target[i * 7 + s] = float((bits >> (6 - s)) & 1)
	if Engine.is_editor_hint() or not is_inside_tree():
		_level = _target.duplicate()


func _process(delta: float) -> void:
	if style == null or Engine.is_editor_hint():
		return
	var changed := false
	for k in _level.size():
		if _level[k] != _target[k]:
			_level[k] = style.approach(_level[k], _target[k], delta)
			changed = true
	if changed:
		queue_redraw()


func _draw() -> void:
	if style == null:
		return
	var t := text.to_upper()
	# 그림자 먼저, 그 위에 세그먼트
	for pass_i in 2:
		var h := digit_height
		var w := h * digit_aspect
		var sp := h * spacing_ratio
		var x := (size.x - _text_width()) * 0.5
		var y := (size.y - h) * 0.5
		if pass_i == 0:
			x += style.shadow_offset.x; y += style.shadow_offset.y
		for i in t.length():
			var ch := t[i]
			if ch == ":":
				_draw_colon(Vector2(x, y), _level[i * 7], pass_i)
				x += _colon_width() + sp
			elif ch == " ":
				x += w * 0.5 + sp
			else:
				_draw_digit(Vector2(x, y), i * 7, pass_i)
				x += w + sp


func _text_width() -> float:
	var h := digit_height
	var w := h * digit_aspect
	var sp := h * spacing_ratio
	var total := 0.0
	for ch in text:
		total += (_colon_width() if ch == ":" else (w * 0.5 if ch == " " else w)) + sp
	return maxf(total - sp, 0.0)


func _colon_width() -> float:
	return digit_height * thickness_ratio


func _col(level: float, pass_i: int) -> Color:
	return style.shadow_at(level) if pass_i == 0 else style.ink_at(level)


func _draw_colon(o: Vector2, level: float, pass_i: int) -> void:
	var h := digit_height
	var t := h * thickness_ratio
	var col := _col(level, pass_i)
	if col.a <= 0.0:
		return
	for cy in [h * 0.3, h * 0.7]:
		var c := o + Vector2(t * 0.5 + (h - cy) * slant, cy)
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(-t/2, -t/2), c + Vector2(t/2, -t/2),
			c + Vector2(t/2, t/2), c + Vector2(-t/2, t/2)]), col)


func _draw_digit(o: Vector2, base: int, pass_i: int) -> void:
	var h := digit_height
	var w := h * digit_aspect
	var t := h * thickness_ratio
	var g := h * gap_ratio
	var L := t / 2; var R := w - t / 2
	var T := t / 2; var M := h / 2; var B := h - t / 2
	var segs := [
		_hseg(L + g, R - g, T, t),  # a
		_vseg(R, T + g, M - g, t),  # b
		_vseg(R, M + g, B - g, t),  # c
		_hseg(L + g, R - g, B, t),  # d
		_vseg(L, M + g, B - g, t),  # e
		_vseg(L, T + g, M - g, t),  # f
		_hseg(L + g, R - g, M, t),  # g
	]
	for i in 7:
		var col := _col(_level[base + i], pass_i)
		if col.a <= 0.0:
			continue
		var pts := PackedVector2Array()
		for p in segs[i]:
			pts.append(o + Vector2(p.x + (h - p.y) * slant, p.y))
		draw_colored_polygon(pts, col)


func _hseg(x0: float, x1: float, y: float, t: float) -> Array:
	var k := t / 2
	return [Vector2(x0, y), Vector2(x0 + k, y - k), Vector2(x1 - k, y - k),
		Vector2(x1, y), Vector2(x1 - k, y + k), Vector2(x0 + k, y + k)]


func _vseg(x: float, y0: float, y1: float, t: float) -> Array:
	var k := t / 2
	return [Vector2(x, y0), Vector2(x + k, y0 + k), Vector2(x + k, y1 - k),
		Vector2(x, y1), Vector2(x - k, y1 - k), Vector2(x - k, y0 + k)]
