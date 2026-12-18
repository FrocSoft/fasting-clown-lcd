@tool
class_name LcdSegment
extends Node2D
## 그림 한 장 = LCD 세그먼트 하나. 켜짐/꺼짐 두 상태이고, 바뀔 때는 LcdStyle의
## 반응 시간만큼 서서히 짙어지거나 옅어짐 (실제 LCD 액정의 반응 속도).
## 그림은 색과 상관없이 모양(알파)만 쓰이고, 색은 LcdStyle의 잉크색으로 칠해짐.

@export var texture: Texture2D:
	set(v): texture = v; queue_redraw()
@export var lit := false:
	set(v):
		if lit != v:
			lit = v
			if Engine.is_editor_hint():
				_level = 1.0 if lit else 0.0
			queue_redraw()
## 그룹(광대/흑표범) 안에서 이 세그먼트가 켜질 단계 번호들 (0부터).
## 비워 두면 노드 순서 번호의 단계에서만 켜짐.
## 예: 모든 단계에 공통인 부분은 [0, 1, 2, 3, 4]
@export var lit_in: Array[int] = []
@export var style: LcdStyle:
	set(v):
		if style and style.changed.is_connected(queue_redraw):
			style.changed.disconnect(queue_redraw)
		style = v
		if style:
			style.changed.connect(queue_redraw)
		queue_redraw()

static var _mat: ShaderMaterial
var _level := 0.0


func _ready() -> void:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://lcd_silhouette.gdshader")
	material = _mat
	_level = 1.0 if lit else 0.0


func _process(delta: float) -> void:
	if style == null or Engine.is_editor_hint():
		return
	var target := 1.0 if lit else 0.0
	if _level != target:
		_level = style.approach(_level, target, delta)
		queue_redraw()


func _draw() -> void:
	if texture == null or style == null:
		return
	var origin := -texture.get_size() * 0.5
	if _level > 0.0:
		draw_texture(texture, origin + style.shadow_offset / global_scale, style.shadow_at(_level))
	draw_texture(texture, origin, style.ink_at(_level))
