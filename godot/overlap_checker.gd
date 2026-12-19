extends Node2D
## 디버그용: LCD 세그먼트끼리 겹치는 영역을 빨간색으로 표시.
## 실제 LCD는 전극이 한 층이라 세그먼트가 겹칠 수 없음.

const CELL := 4.0  # 검사 격자 크기(px). 작을수록 정확하지만 느림

var _hits: Array[Rect2] = []
var _pairs := {}


func check(root: Node) -> void:
	var vp := get_viewport_rect().size
	var w := int(ceil(vp.x / CELL))
	var h := int(ceil(vp.y / CELL))
	# 칸마다 그 칸을 덮는 세그먼트들의 비트마스크 (세그먼트 63개까지)
	var mask := PackedInt64Array()
	mask.resize(w * h)
	var shapes := _collect(root)
	if shapes.size() > 63:
		push_warning("세그먼트가 63개를 넘어 일부만 검사합니다.")
		shapes.resize(63)
	var hit := PackedByteArray()
	hit.resize(w * h)

	for si in shapes.size():
		var sh: Dictionary = shapes[si]
		var xf: Transform2D = sh.xf
		var inv := xf.affine_inverse()
		var local: Rect2 = sh.rect
		var aabb := xf * local
		var x0 := clampi(int(aabb.position.x / CELL), 0, w - 1)
		var x1 := clampi(int(aabb.end.x / CELL), 0, w - 1)
		var y0 := clampi(int(aabb.position.y / CELL), 0, h - 1)
		var y1 := clampi(int(aabb.end.y / CELL), 0, h - 1)
		var img: Image = sh.get("img")
		for gy in range(y0, y1 + 1):
			for gx in range(x0, x1 + 1):
				var p := inv * Vector2((gx + 0.5) * CELL, (gy + 0.5) * CELL)
				if not local.has_point(p):
					continue
				if sh.has("inner") and sh.inner.has_point(p):
					continue
				if img:
					var uv := p - local.position
					if img.get_pixel(int(uv.x), int(uv.y)).a < 0.5:
						continue
				var k := gy * w + gx
				var m := mask[k]
				if m != 0 and (m >> si) & 1 == 0:
					hit[k] = 1
					for oi in si:
						if (m >> oi) & 1:
							_pairs["%s  x  %s" % [shapes[oi].name, sh.name]] = true
				mask[k] = m | (1 << si)

	for k in hit.size():
		if hit[k]:
			_hits.append(Rect2((k % w) * CELL, (k / w) * CELL, CELL, CELL))
	z_index = 100
	queue_redraw()
	if _pairs.is_empty():
		print("[overlap] 겹치는 세그먼트 없음")
	else:
		print("[overlap] 겹침: ", _pairs.size(), "쌍")
		for k in _pairs:
			print("  ", k)


func _draw() -> void:
	for r in _hits:
		draw_rect(r, Color(1, 0, 0, 0.6))
	var y := 300.0
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(20, y), "OVERLAP: %d pairs (F2 to close)" % _pairs.size(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.RED)
	for k in _pairs:
		y += 26
		draw_string(font, Vector2(20, y), k, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.RED)


## 화면의 모든 LCD 요소를 (변환, 로컬 영역, 마스크 이미지)로 모음
func _collect(node: Node, out: Array = []) -> Array:
	for c in node.get_children():
		if c is LcdSegment and c.texture and c.visible:
			var size: Vector2 = c.texture.get_size()
			var img: Image = c.texture.get_image()
			if img and img.is_compressed():
				img.decompress()
			out.append({name = _path(c), xf = c.get_global_transform(),
				rect = Rect2(-size * 0.5, size), img = img})
		elif c is LcdFrame and c.visible:
			# 테두리는 선 부분만: 바깥 사각형에서 안쪽 사각형을 뺀 고리 (모서리 둥근 부분은 근사)
			var fw: float = c.line_width
			out.append({name = _path(c), xf = c.get_global_transform(),
				rect = Rect2(Vector2.ZERO, c.size), inner = Rect2(Vector2(fw, fw), c.size - Vector2(fw, fw) * 2)})
		elif c is LcdBar and c.visible:
			var bw: float = c.cells * (c.cell_size.x + c.cell_gap) - c.cell_gap
			out.append({name = _path(c), xf = c.get_global_transform(),
				rect = Rect2(Vector2.ZERO, Vector2(bw, c.cell_size.y))})
		elif c is SegmentDisplay and c.visible:
			var tw: float = c._text_width()
			var r := Rect2((c.size.x - tw) * 0.5, (c.size.y - c.digit_height) * 0.5,
				tw + c.digit_height * c.slant, c.digit_height)
			out.append({name = _path(c), xf = c.get_global_transform(), rect = r})
		_collect(c, out)
	return out


func _path(n: Node) -> String:
	var p := str(n.name)
	if n.get_parent() and n.get_parent().name != "Main":
		p = str(n.get_parent().name) + "/" + p
	return p
