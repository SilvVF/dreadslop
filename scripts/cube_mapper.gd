@tool
extends EditorScript

const OUTPUT_PATH := "res://skyboxes/DawnDusk/DawnDusk_cubemap.res"
const OUTPUT_DIR := "res://skyboxes/DawnDusk"

func _run() -> void:
	var cubemap := Cubemap.new()

	# Godot cubemap face order:
	# X+, X-, Y+, Y-, Z+, Z-
	var faces := [
		"right",
		"left",
		"up",
		"up", # Reuse up for down
		"back",
		"front"
	]

	var images: Array[Image] = []

	# Load and prepare all six faces.
	for face in faces:
		var path := "res://textures/Texture2D/DawnDusk_%s.png" % face

		var texture := load(path) as Texture2D

		if texture == null:
			push_error("Failed to load texture: " + path)
			return

		var image := texture.get_image()

		if image == null or image.is_empty():
			push_error("Failed to retrieve image: " + path)
			return

		# Decompress imported compressed images.
		if image.is_compressed():
			var decompress_error := image.decompress()

			if decompress_error != OK:
				push_error(
					"Failed to decompress image: "
					+ path
					+ " Error: "
					+ str(decompress_error)
				)
				return

		# Ensure every face uses the same format.
		image.convert(Image.FORMAT_RGBA8)
		# Cubemap faces must be square.
		if image.get_width() != image.get_height():
			push_error("Image is not square: " + path)
			return
		image.generate_mipmaps()
		images.append(image)

	# Validate that all faces have identical dimensions.
	var expected_size := images[0].get_size()

	for i in range(images.size()):
		if images[i].get_size() != expected_size:
			push_error(
				"Cubemap image dimensions do not match. Face index: "
				+ str(i)
			)
			return

	# Create the cubemap.
	var create_error := cubemap.create_from_images(images)

	if create_error != OK:
		push_error("Failed to create cubemap: " + str(create_error))
		return

	# Create the output directory if it doesn't exist.
	var dir_error := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(OUTPUT_DIR)
	)

	if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
		push_error("Failed to create output directory: " + str(dir_error))
		return

	# Save the cubemap resource.
	var save_error := ResourceSaver.save(cubemap, OUTPUT_PATH)

	if save_error != OK:
		push_error("Failed to save cubemap: " + str(save_error))
		return

	print("Cubemap successfully created: ", OUTPUT_PATH)
