extends Button
const Art = preload("res://scripts/ui_style.gd")
var map_id: String = "banquet"
var accent := Color("edc879")
func _ready() -> void:
	Art.set_button(self)
	custom_minimum_size=Vector2(272,36)
	add_theme_stylebox_override("normal",Art.box(Color("e9e4d3"),2,6,false,Color("5b7068")))
	add_theme_stylebox_override("hover",Art.box(Color("fff4d9"),2,6,false,Color("efb956")))
	add_theme_stylebox_override("pressed",Art.box(Color("fff1cd"),2,6,false,Color("f7c454")))
	toggled.connect(func(_pressed: bool) -> void: queue_redraw())

func _draw() -> void:
	# Six accessible rows fit in the same panel; thumbnails retain their shapes.
	draw_set_transform(Vector2(1,1),0,Vector2(0.55,0.50))
	var ground := Color("748c76")
	if map_id in ["laundry", "laundry_small"]:
		ground=Color("85ada3")
	elif map_id in ["station", "station_small"]:
		ground=Color("718a9e")
	draw_rect(Rect2(8,8,78,54),ground)
	if map_id=="shop_small":
		for x in range(2):
			draw_rect(Rect2(17+x*37,15,26,39),Color("29444d"))
			for y in range(3):
				draw_rect(Rect2(19+x*37,18+y*12,22,7),Color("f3bd5b"))
	elif map_id=="banquet":
		for x in range(3):
			for y in range(2):
				draw_circle(Vector2(24+x*23,22+y*24),6,Color("e4c896"))
				draw_arc(Vector2(24+x*23,22+y*24),9,0,TAU,12,Color("2d4a4b"),2)
	elif map_id in ["laundry", "laundry_small"]:
		for x in range(2):
			for y in range(2):
				draw_rect(Rect2(16+x*37,14+y*24,27,18),Color("e0e1c2"))
				draw_circle(Vector2(29+x*37,24+y*24),6,Color("466967"))
	else:
		draw_rect(Rect2(15,18,65,3),Color("dfc8a0"))
		draw_rect(Rect2(15,48,65,3),Color("dfc8a0"))
		draw_rect(Rect2(22,28,22,12),Color("d4d8c8"))
		draw_rect(Rect2(53,28,22,12),Color("d4d8c8"))
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	if button_pressed:
		draw_rect(Rect2(0,0,size.x,size.y),Color("f7c454"),false,2)

