extends SceneTree
## Turns the animation data from vat.py into a Godot texture resource.
## godot --headless -s tools/models/vat_res.gd -- in_vat.bin res://assets/models/out_vat.res

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var f := FileAccess.open(args[0], FileAccess.READ)
	var width := f.get_32()
	var frames := f.get_32()
	var clips := f.get_32()
	var data := f.get_buffer(f.get_length() - 12)
	var img := Image.create_from_data(width, 2 * clips * frames, false, Image.FORMAT_RGBAH, data)
	var tex := ImageTexture.create_from_image(img)
	tex.set_meta("frames", frames)
	tex.set_meta("clips", clips)
	var err := ResourceSaver.save(tex, args[1], ResourceSaver.FLAG_COMPRESS)
	print("saved ", args[1], " ", width, "x", img.get_height(), " err ", err)
	quit()
