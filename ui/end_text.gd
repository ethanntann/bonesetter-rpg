class_name EndText
## The words on the end screens (EndScreen): a patient's death, and how the day at court ended.

const ADVICE := "Move slowly, and stop when they say it hurts."


## a patient has died. day: the court's day, with someone still to come (null: none, or endless)
static func death(p: PatientProfile, stats: Dictionary, day: CourtDay) -> Dictionary:
	var who := NameReveal.split(p.display_name)
	var d := {"kanji": "殁", "title": "%s has died" % who[0], "under": who[1], "advice": ADVICE,
		"stats": [[stats.pains, "hurt" if stats.pains == 1 else "hurts"], [stats.flinches, "flinch" if stats.flinches == 1 else "flinches"], [stats.score, "merit"]]}
	if day != null:
		var next := NameReveal.split(day.spec().name)
		d.note = "Next: %s, %s" % [next[0], next[1]]
	return d


static func day_won(day: CourtDay) -> Dictionary:
	return {"kanji": "皇", "title": "The Emperor walks out loose", "under": CourtDay.rank(day.merit), "rows": rows(day), "merit": day.merit}


## outcome: "executed" or "dismissed"
static func day_lost(outcome: String, day: CourtDay) -> Dictionary:
	var d := {"rows": rows(day), "merit": day.merit}
	if outcome == "executed":
		d.merge({"kanji": "斩", "title": "Executed at dawn", "under": "The Emperor died on your table"})
	else:
		d.merge({"kanji": "逐", "title": "Dismissed from court", "under": "Two of the court died under your hands"})
	return d


## the day's patients: [name, what they are, walked out, merit]
static func rows(day: CourtDay) -> Array:
	return day.results.map(func(r: Array) -> Array:
		var who := NameReveal.split(str(r[0]))
		return [who[0], who[1], r[1], r[2]])
