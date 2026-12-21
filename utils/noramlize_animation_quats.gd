@tool
extends EditorScript

# Option A: leave empty and select an AnimationPlayer in the Scene dock before running.
# Option B: set a path to an animation resource (.tres / .res), for example:
#   "res://animations/hold_phone.tres"
const ANIM_PATH := "res://FPSController/models/hold_phone.res"

func _run() -> void:
	var anims: Array[Animation] = []

	if ANIM_PATH != "":
		anims.append(load(ANIM_PATH) as Animation)
	else:
		for n in EditorInterface.get_selection().get_selected_nodes():
			if n is AnimationPlayer:
				for anim_name in n.get_animation_list():
					anims.append(n.get_animation(anim_name))

	if anims.is_empty():
		push_warning("No animations found. Select an AnimationPlayer or set ANIM_PATH.")
		return

	var fixed := 0
	for anim in anims:
		for t in anim.get_track_count():
			if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			for k in anim.track_get_key_count(t):
				var q: Quaternion = anim.track_get_key_value(t, k)
				if q.is_normalized():
					continue
				if q.length_squared() < 0.0001:
					q = Quaternion.IDENTITY
				else:
					q = q.normalized()
				anim.track_set_key_value(t, k, q)
				fixed += 1

		if ANIM_PATH != "":
			ResourceSaver.save(anim, ANIM_PATH)

	print("Normalized %d rotation keys across %d animation(s)." % [fixed, anims.size()])
