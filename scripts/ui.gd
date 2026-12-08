extends Control
## The screen's drawing (over the 3D): whatever it's given, every frame.

var paint: Callable


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if paint.is_valid():
		paint.call(self)
