@tool
class_name LcdFrame
extends Node2D
## 그림 영역을 둘러싸는 둥근 사각형 테두리. 항상 켜진 세그먼트로 그림 (잉크색 + 그림자).

@export var size := Vector2(940, 744):
	set(v): size = v; queue_redraw()
@export var line_width := 6.0:
	set(v): line_width = v; queue_redraw()
@export var corner_radius := 32.0:
	set(v): corner_radius = v; queue_redraw()
@export var style: LcdStyle:
	set(v):
		if style and style.changed.is_connected(queue_redraw):
			style.changed.disconnect(queue_redraw)
		style = v
		if style:
			style.changed.connect(queue_redraw)
		queue_redraw()


func _box(col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_border_width_all(int(round(line_width)))
	sb.set_corner_radius_all(int(round(corner_radius)))
	sb.border_color = col
	sb.anti_aliasing = true
	sb.corner_detail = 16
	return sb


func _draw() -> void:
	if style == null:
		return
	draw_style_box(_box(style.shadow()), Rect2(style.shadow_offset, size))
	draw_style_box(_box(style.ink), Rect2(Vector2.ZERO, size))
