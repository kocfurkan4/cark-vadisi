class_name Burst
extends Control
## Ödül kutlaması: bir noktadan genişleyen pirinç halka ve saçılan kıvılcımlar.

var at := Vector2.ZERO
var t := 0.0
var sparks := []
const DUR := 0.9


func _init(pos := Vector2.ZERO) -> void:
	at = pos
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if at == Vector2.ZERO:
		at = get_viewport_rect().size * 0.5
	for i in 18:
		var a := i * TAU / 18.0 + randf_range(-0.12, 0.12)
		sparks.append({"d": Vector2(cos(a), sin(a)), "v": randf_range(260, 420), "s": randf_range(5, 9),
			"c": [Color("d4a73a"), Color("f2f0eb"), Color("e2c98a")][i % 3]})


func _process(delta: float) -> void:
	t += delta
	queue_redraw()
	if t > DUR:
		queue_free()


func _draw() -> void:
	var k := t / DUR
	var fade := 1.0 - k
	draw_arc(at, 30.0 + 170.0 * ease(k, 0.4), 0, TAU, 48, Color(0.83, 0.65, 0.23, fade * 0.9), 6.0 * fade + 1.0, true)
	for sp in sparks:
		var p: Vector2 = at + sp["d"] * sp["v"] * ease(k, 0.5) + Vector2(0, 160 * k * k)
		var c: Color = sp["c"]
		c.a = fade
		draw_circle(p, sp["s"] * (1.0 - k * 0.6), c)
