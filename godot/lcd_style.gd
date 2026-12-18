@tool
class_name LcdStyle
extends Resource
## 화면 전체가 공유하는 LCD 색 설정. lcd_style.tres 하나를 고치면 모든 요소에 반영됨.

## LCD 바탕색
@export var background := Color(0.76, 0.78, 0.73):
	set(v): background = v; emit_changed()
## 켜진 세그먼트(잉크) 색
@export var ink := Color(0.13, 0.14, 0.16):
	set(v): ink = v; emit_changed()
## 꺼진 세그먼트가 비치는 정도 (0이면 안 보임)
@export_range(0.0, 0.5) var ghost_alpha := 0.06:
	set(v): ghost_alpha = v; emit_changed()
## 켜진 세그먼트 뒤에 생기는 그림자 (반사판에 비친 그림자)
@export var shadow_offset := Vector2(4, 5):
	set(v): shadow_offset = v; emit_changed()
@export_range(0.0, 1.0) var shadow_alpha := 0.12:
	set(v): shadow_alpha = v; emit_changed()


@export_group("Response")
## 켜질 때 걸리는 시간(초). 실제 TN LCD는 대략 0.05~0.15
@export_range(0.0, 1.0) var rise_time := 0.08:
	set(v): rise_time = v; emit_changed()
## 꺼질 때 걸리는 시간(초). 보통 켜질 때보다 느림, 대략 0.15~0.3
@export_range(0.0, 1.0) var fall_time := 0.22:
	set(v): fall_time = v; emit_changed()

@export_group("Reflector")
## 반사판 미세 입자 세기
@export_range(0.0, 0.2) var grain := 0.035:
	set(v): grain = v; emit_changed()
## 넓은 얼룩(밝기 불균일) 세기
@export_range(0.0, 0.2) var blotch := 0.03:
	set(v): blotch = v; emit_changed()
## 가장자리가 어두워지는 정도
@export_range(0.0, 0.5) var vignette := 0.12:
	set(v): vignette = v; emit_changed()
@export_group("")


## 세그먼트 밝기(0=꺼짐, 1=켜짐)를 목표값 쪽으로 dt만큼 진행
func approach(level: float, target: float, dt: float) -> float:
	var t := rise_time if target > level else fall_time
	if t <= 0.0:
		return target
	# 지수 접근: t초 동안 약 95% 도달
	var next := level + (target - level) * (1.0 - exp(-dt * 3.0 / t))
	return target if absf(next - target) < 0.002 else next


## 밝기 단계에 따른 세그먼트 색 (꺼진 고스트 ~ 켜진 잉크)
func ink_at(level: float) -> Color:
	return Color(ink, lerpf(ghost_alpha, 1.0, level))


func shadow_at(level: float) -> Color:
	return Color(ink, shadow_alpha * level)


func ghost() -> Color:
	return Color(ink, ghost_alpha)


func shadow() -> Color:
	return Color(ink, shadow_alpha)
