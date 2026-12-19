extends Control
## 길게 누르는 동안 손가락 위치에 차오르는 원

var progress := 0.0:
	set(v): progress = v; queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_arc(Vector2.ZERO, 40.0, 0.0, TAU, 48, Color(1, 1, 1, 0.2), 8.0, true)
	draw_arc(Vector2.ZERO, 40.0, -PI / 2, -PI / 2 + TAU * progress, 48, Color(1, 1, 1, 0.75), 8.0, true)
