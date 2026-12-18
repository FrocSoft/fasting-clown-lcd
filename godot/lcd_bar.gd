@tool
class_name LcdBar
extends Node2D
## LCD 막대 게이지. 칸마다 세그먼트 하나, value(0~1)에 따라 왼쪽부터 켜짐.
## 칸마다 LcdStyle의 반응 시간만큼 서서히 켜지고 꺼짐.

@export_range(1, 50) var cells := 10:
	set(v): cells = v; queue_redraw()
@export var cell_size := Vector2(28, 56):
	set(v): cell_size = v; queue_redraw()
@export var cell_gap := 8.0:
	set(v): cell_gap = v; queue_redraw()
@export_range(0.0, 1.0) var value := 0.5:
	set(v):
		v = clampf(v, 0.0, 1.0)
		if value != v:
			value = v
			queue_redraw()
@export var style: LcdStyle:
	set(v):
		if style and style.changed.is_connected(queue_redraw):
			style.changed.disconnect(queue_redraw)
		style = v
		if style:
			style.changed.connect(queue_redraw)
		queue_redraw()

var _level := PackedFloat32Array()


func lit_count() -> int:
	return int(round(value * cells))


func _ensure() -> void:
	if _level.size() != cells:
		_level.resize(cells)
		for i in cells:
			_level[i] = 1.0 if i < lit_count() else 0.0


func _process(delta: float) -> void:
	if style == null:
		return
	_ensure()
	if Engine.is_editor_hint():
		return
	var n := lit_count()
	var changed := false
	for i in cells:
		var target := 1.0 if i < n else 0.0
		if _level[i] != target:
			_level[i] = style.approach(_level[i], target, delta)
			changed = true
	if changed:
		queue_redraw()


func _draw() -> void:
	if style == null:
		return
	_ensure()
	if Engine.is_editor_hint():
		for i in cells:
			_level[i] = 1.0 if i < lit_count() else 0.0
	for i in cells:
		if _level[i] > 0.0:
			var r := Rect2(Vector2(i * (cell_size.x + cell_gap), 0) + style.shadow_offset, cell_size)
			draw_rect(r, style.shadow_at(_level[i]))
	for i in cells:
		draw_rect(Rect2(Vector2(i * (cell_size.x + cell_gap), 0), cell_size), style.ink_at(_level[i]))
