class_name CardText
## The words on the summary and death cards and the patient's to-do list, as BBCode for RichTextLabels.

static func _heading(glyph: String, glyph_color: String, title: String) -> String:
	return "[font=%s][font_size=46][color=%s]%s[/color][/font_size][/font]\n[b][font_size=30]%s[/font_size][/b]\n" % [UiKit.BRUSH.resource_path, glyph_color, glyph, title]   # the glyph in the brush font


## stats: {cracks, pains, flinches, score}
static func summary(p: PatientProfile, stats: Dictionary) -> String:
	var bad: int = stats.pains + stats.flinches * 2
	var t := _heading("通" if bad <= 2 else "松", "#e8b04a", p.display_name + " walks out loose")
	t += "[color=#e8b04a][font_size=22]%s[/font_size][/color]\n\n" % rank(bad)
	t += "Joints shifted: %d\nTimes you hurt them: %d\nTimes they flinched away: %d\nMerit: %d" % [stats.cracks, stats.pains, stats.flinches, stats.score]
	return t


## the card before the day begins
static func day_intro() -> String:
	var t := _heading("宫", "#e8b04a", "Your first day at court")
	var master := str(Tutorial.text().get("master", "Master Tan"))
	var family: String = master.split(" ")[-1]       # ("Master Tan": the Tan family)
	t += "\n[color=#c9b08f]You are my apprentice, and a bonesetter now. My hands have grown old and shaky, so today you go to the imperial palace in my place, to treat the people of the court.\n\n"
	t += "The Emperor himself asked for the hands of the %s family. Do not disgrace our name.\n\n" % family
	t += "Your first patient is Bo, the stable boy. I will teach you the techniques on him before I send you to the palace.[/color]\n\n"
	t += "[right][color=#e8b04a]%s[/color][/right]" % master
	return t


## a line for the end of a visit's card during the day: who's next, and the day's merit
static func day_line(day: CourtDay, outcome: String) -> String:
	var t := "\n\n[color=#e8b04a]Merit today: %d[/color]" % day.merit
	if outcome == "next":
		var next: Dictionary = day.spec()
		t += "   [color=#c9b08f]Next, patient %d of %d: %s[/color]" % [day.at + 1, day.count(), next.name]
	return t


## the card at the end of the day: outcome "won", "executed" or "dismissed"
static func day_end(outcome: String, day: CourtDay) -> String:
	var t := ""
	match outcome:
		"won":
			t = _heading("皇", "#e8b04a", "The Emperor walks out loose")
			t += "[color=#e8b04a][font_size=22]%s[/font_size][/color]\n\nYou are kept on at court.\n\n" % CourtDay.rank(day.merit)
		"executed":
			t = _heading("斩", "#ff5a36", "The Emperor has died on your table")
			t += "[color=#ff5a36][font_size=22]Executed at dawn[/font_size][/color]\n\n"
		_:
			t = _heading("逐", "#ff5a36", "Dismissed from court")
			t += "[color=#ff5a36][font_size=22]Two of the court died under your hands[/font_size][/color]\n\n"
	for r: Array in day.results:
		t += "%s · %s · %d\n" % [r[0], "walked out" if r[1] else "[color=#ff5a36]died[/color]", r[2]]
	t += "\n[color=#e8b04a]Merit for the day: %d[/color]" % day.merit
	return t


static func rank(bad: int) -> String:
	if bad == 0:
		return "Imperial physician"
	if bad <= 2:
		return "Court bonesetter"
	return "Apprentice" if bad <= 5 else "Back to the herb garden"


static func death(p: PatientProfile, stats: Dictionary) -> String:
	var t := _heading("殁", "#a89888", p.display_name + " has died")
	t += "[color=#ff5a36][font_size=22]Disgraced[/font_size][/color]\n\n"
	t += "Times you hurt them: %d\nTimes they flinched away: %d\nMerit: %d\n\n" % [stats.pains, stats.flinches, stats.score]
	t += "[color=#c9b08f]Move slowly, pin close to the joint, and stop when they say it hurts. A bonesetter's hands should calm the body, not fight it.[/color]"
	return t


## what the patient said was wrong, in their words
static func complaint(p: PatientProfile, problems: Array, patient: Patient) -> String:
	if problems.is_empty():
		return ""
	if p.talk == "region":
		var regions: Array = []
		for k in problems:
			if not GameData.region(k) in regions:
				regions.append(GameData.region(k))
		return "\"%s\"" % (GameData.line("complaint_region") % " and my ".join(regions))
	var k0: String = problems[0]
	if patient.get_joint(k0).walls[0].out:
		return "\"%s\"" % (GameData.line("complaint_out") % GameData.joint_name(k0).to_lower())
	return "\"%s\"" % (GameData.line("complaint_stuck") % [GameData.joint_name(k0).to_lower(), patient.get_joint(k0).walls[0].how])


## one line per problem: free, stuck (and how, the position it needs, cracks
## left, hurts), or still unknown
## the main game's joints with something to show on your case notes (ScrollPages.set_case): every
## stuck one (free, found by hand, known by their word, or not known where), and any other you've hurt
static func case_joints(p: PatientProfile, problems: Array, records: Dictionary, patient: Patient) -> Array:
	var out: Array = []
	for k: String in problems:
		var rec: JointRecord = records[k]
		var walls := patient.get_joint(k).walls
		var open := walls.filter(func(w): return not w.done)
		var w0: StuckWall = open[0] if not open.is_empty() else (walls[0] if not walls.is_empty() else null)
		var state := "free" if open.is_empty() else ("found" if rec.touched else ("said" if rec.found else "unknown"))
		var label := GameUI.part_of(GameData.joint_name(k))
		if state == "unknown":
			label = GameData.region(k).capitalize()
		out.append({"key": k, "label": label, "state": state, "total": w0.total if w0 else 1,
			"done": (w0.total - (w0.left if not open.is_empty() else 0)) if w0 else 1, "hurts": rec.hurt})
	for k: String in records:
		if not k in problems and (records[k] as JointRecord).hurt > 0:
			out.append({"key": k, "label": GameUI.part_of(GameData.joint_name(k)), "state": "hurt", "total": 1, "done": 0, "hurts": (records[k] as JointRecord).hurt})
	return out


static func todo(p: PatientProfile, problems: Array, records: Dictionary, patient: Patient) -> String:
	var lines: Array = []
	for k in problems:
		lines.append(_todo_line(p, k, records[k], patient.get_joint(k), patient.pose_index()))
	return "\n".join(lines)


static func _todo_line(p: PatientProfile, k: String, rec: JointRecord, j: Joint, pose: int) -> String:
	var pips := ""
	if rec.hurt > 0:
		pips = " [color=%s]%s%s[/color]" % [UiKit.HURT_PIPS, "●".repeat(rec.hurt), "○".repeat(maxi(0, p.harm_limit - rec.hurt))]
	var open := j.walls.filter(func(w): return not w.done)
	if open.is_empty():
		return "[color=#e8b04a]●[/color] [color=#f6ead6]%s: free[/color]%s" % [GameData.joint_name(k), pips]
	if not rec.found:
		return "[color=#6a4a3a]●[/color] [color=#c9b08f]Pain in the %s[/color]" % GameData.region(k)
	if not rec.touched:
		# they told you, but your hands haven't found it yet
		return "[color=#6a4a3a]●[/color] [color=#c9b08f]%s: %s · %s[/color]%s" % [GameData.joint_name(k), _what(open), GameData.PUT_RIGHT.get(k, "not found yet"), pips]
	var t := "[color=#ff5a36]●[/color] %s: %s" % [GameData.joint_name(k), _what(open)]
	var w0: StuckWall = open[0]
	if GameData.PUT_RIGHT.has(k) and not w0.out:
		t += " [color=#c9b08f]· %s[/color]" % GameData.PUT_RIGHT[k]
	if w0.total > 1:
		t += " [color=#ffd36a]%s%s[/color]" % ["◆".repeat(w0.total - w0.left), "◇".repeat(w0.left)]
	return t + pips


## what's wrong with a joint, from its stuck spots still to free: "stuck lifting it", or "out of its socket"
static func _what(open: Array) -> String:
	if (open[0] as StuckWall).out:
		return "out of its socket"
	return "stuck " + ", ".join(open.map(func(w): return w.how))
