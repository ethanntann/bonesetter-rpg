class_name HudPresenter
extends RefCounted
## Turns the treatment's state into what the screen shows each frame: merit, the crosshair, the
## force meter, the reflex bar and kanji, the "open" sign, the crack prompt, the vignette and the aim tag.
## (Nothing is written out about what to do next: how it's all done is on the case notes' last page.)
## Reads the treatment; never changes it.

const OVERSTRETCH_GLOW := 0.7            # how strongly the screen edge reddens with the overstretch meter full

func present(t: Treatment, ui: GameUI) -> void:
	var play := t.phase == Treatment.Phase.PLAY
	ui.set_hud_visible(t.phase == Treatment.Phase.PLAY or t.phase == Treatment.Phase.FINISH)
	ui.set_score(t.score)
	ui.set_tension(t.tension)
	ui.place_crosshair(_grip_or_null(t, t.hands.is_holding()))
	var work := t.held_work()
	var w: StuckWall = work[1] if not work.is_empty() else null
	var on_reflex := t.reflex != null and play
	var bar_up := on_reflex and not (t.reflex.done and t.reflex.result_ok)   # a won reflex clears away at once: CRACK is next
	ui.show_reflex_bar(t.reflex.bar(t.press) if bar_up else {}, t.pivot(t.reflex.key) if bar_up else Vector3.ZERO)
	var pressing: bool = play and t.can("press") and w != null and not on_reflex and work[0].at_wall and not w.ready and (not t.thrust.active() or (t.thrust.set_up() and not t.thrust.work().is_empty()))   # (one hand resting on the back presses nothing: no meter)   # only against the stop (and not once it's ready: then you flick; nor in the lessons before pressing is taught)
	ui.show_force(_force(t, w) if pressing else {}, t.patient.pressure_point(work[0]) if pressing else Vector3.ZERO)   # (over the joint's sore spot: where the force goes, not where your hand is)
	var kanji_over: String = t.reflex.key if t.reflex else (t.perfect_key if t.perfect_fx > 0.0 else t.hands.main_joint())   # (you may have let go by then)
	ui.show_kanji(_kanji_view(t) if play else ["", Color.WHITE, 0.0, 1.0], t.pivot(kanji_over))
	ui.show_open(t.open_strength(), t.pivot(t.open_joint()), t.game_time)
	var slash: bool = play and t.hands.is_holding() and ((w and w.ready) or (t.reflex != null and t.reflex.wants_slash()))
	ui.show_slash(_grip_or_null(t, slash), t.game_time, t.thrust.set_up())   # (a thrust's flick goes straight up or down)
	ui.set_vignette(_vignette(t))
	var aimed := t.hands.hovered_part() if play and not t.hands.is_holding() else ""
	ui.show_tag(GameData.part_name(aimed))


## the force meter: your pressure, where the joint you press starts to give (it takes more with a
## poor pin, a tense patient or a tight spot), and where it gets too rough
func _force(t: Treatment, w: StuckWall) -> Dictionary:
	var pin := StuckRules.pin_holds(t.hands.pin_hold(t.hands.main_joint()))
	var data := {"press": t.press, "need": StuckRules.give_press(w, t.profile, t.tension, pin), "rough": StuckRules.rough_press(w, t.profile)}
	if w.out:                                        # a dislocation: the needle shows how far off the line it is
		data.line = t.reduction.needle()
		data.lined = t.reduction.lined_up()
		data.eased = w.primed
		data.home = t.reduction.swing_done()
	return data


## where your grip is, when `want` (null otherwise: the screen uses its default spot)
func _grip_or_null(t: Treatment, want: bool) -> Variant:
	if want:
		return t.hands.grip_point()
	return null


## the gold kanji after a perfect read, otherwise the reflex's own
func _kanji_view(t: Treatment) -> Array:
	if t.perfect_fx > 0.0 and (t.reflex == null or t.reflex.perfect):
		return [t.perfect_char, Color("#ffd36a"), t.perfect_fx, 1.0 + 0.5 * (1.0 - t.perfect_fx)]
	if t.reflex:
		return t.reflex.kanji(t.game_time)
	return ["", Color.WHITE, 0.0, 1.0]


## the screen edge: a coming reflex's colour, gold on a perfect read, red when hurt or tense
func _vignette(t: Treatment) -> Color:
	var strength := 0.0
	var c := Color(1, 0.16, 0.08)
	if t.reflex and t.reflex.vignette(t.game_time) > 0.0:
		strength = t.reflex.vignette(t.game_time) * Vignette.REFLEX
		c = t.reflex.color()
	if t.perfect_fx > 0.0 and (t.reflex == null or t.reflex.perfect):
		c = Color(1, 0.82, 0.4)
		strength = maxf(strength, t.perfect_fx * Vignette.REFLEX)
	var pain: float = (t.pain_flash() - 0.6) * 1.5 if t.pain_flash() > 0.6 else 0.0
	var tense := Vignette.tension_glow(t.tension, t.game_time)
	var stretched := OVERSTRETCH_GLOW * t.stretch.level     # (a joint's overstretch meter, while you're past its limit: the edge reddens before it hurts)
	c.a = clampf(maxf(maxf(strength, stretched), maxf(pain, tense)), 0, 1)
	return c
