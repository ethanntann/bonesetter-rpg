extends WorldEnvironment
## The room for the Compatibility renderer, which the browser version uses. It adds the lights that throw
## shadows to the finished picture, so the same lights come out far too bright; these energies (measured
## against the Forward+ picture) bring it back to how the room looks in the download. And it's drawn
## lighter: one shadow map for the room instead of five, and never more of the room's own pixels than PIXELS_HIGH.

const KEY := 0.86
const MOON := 1.2                         # (the moon throws no shadow here: each light that does is the whole room drawn again)
const LAMPS := 0.52
const AMBIENT := 0.085
const SHADOWS_TO := 9.0                  # the key light's shadows reach this far (metres: the room)
const PIXELS_HIGH := 900.0


func _ready() -> void:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	environment.ambient_light_energy = AMBIENT
	var key := get_node("../KeyLight") as DirectionalLight3D
	key.light_energy = KEY
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = SHADOWS_TO
	(get_node("../LampL") as Light3D).light_energy = LAMPS
	(get_node("../LampR") as Light3D).light_energy = LAMPS
	for moon: Light3D in get_parent().find_children("*", "SpotLight3D", true, false):
		moon.light_energy = MOON
		moon.shadow_enabled = false
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var view := get_viewport()
	var high := float(get_window().size.y)
	view.scaling_3d_scale = clampf(PIXELS_HIGH / maxf(high, 1.0), 0.5, 1.0)
