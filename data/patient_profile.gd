class_name PatientProfile
extends RefCounted
## Everything that makes one patient different (made by PatientGenerator): who they are, how many problems they bring,
## how hard their joints are to crack, how they react, and how much they tell you.

var display_name := ""
var mood := ""
var problem_count := 1               # how many stuck joints they come in with
var pool: Array[String] = []         # which joints may be stuck
var cracks := Vector2i(2, 2)         # cracks each stuck spot takes (min, max)
var two_way_chance := 0.0            # chance a limb is stuck in two directions
var threshold := 0.3                 # how hard you must press for a joint to give
var lets_go := true                  # handled well enough, a joint lets go without a reflex (GameData.SPARE_...); the hardest patients never do
var need_reflexes := 1               # reflexes to pass before each crack
var reflex_kinds: Array[String] = [] # which reflexes their body uses
var beat := 1.0                      # breathing beat: seconds per breath
var beats := 3                       # breathing beat: how many exhales to hit
var tug_time := 2.4                  # tug of war: seconds you have
var tug_drain := 0.4                 # tug of war: how fast they pull back
var dislocation_chance := 0.0        # chance a shoulder comes in dislocated instead of stuck (Reduction)
var frail := 1.0                     # how fast overstretching a joint hurts them (Overstretch: 1 ordinary, more is frailer)
var harm_limit := 3                  # hurts on one joint before it's fatal
var hard := 0.9                      # Space pressure above this is always too rough...
var band := 0.25                     # ...and so is more than this above where a stuck spot gives (with a good pin)
var rough_speed := 1500.0            # hand speed that resets the "too rough" warning when you stay below it
var calm_speed := 1400.0             # how calmly they take a limb moved fast (LimbSpeed.CALM_AT is ordinary; lower tenses sooner)
var tense_rate := 0.0005             # how fast rushing builds tension
var shift_chance := 0.0              # chance a full crack shifts tightness to a neighbour
var talk := "specific"               # what they tell you: "specific" (the joint and how it's stuck) or "region" (only the part of the body)
var size := 1.0                      # build: 1 = the model as it is (scales the body; bigger is heavier)
var emperor := false                 # the day's last patient: the Emperor
var body := ""                       # "woman" or "man" (CharacterModel; "": whichever is on the table)
var look := {}                       # their colours: {"skin", "top", "bottom"} (CharacterModel.dress)


func _init(d: Dictionary) -> void:
	display_name = d.name
	mood = d.mood
	problem_count = d.count
	pool.assign(d.pool)
	cracks = d.cracks
	two_way_chance = d.two_way
	threshold = d.threshold
	need_reflexes = d.need
	reflex_kinds.assign(d.reflexes)
	beat = d.beat
	beats = d.beats
	tug_time = d.tug_time
	tug_drain = d.tug_drain
	harm_limit = d.harm_limit
	hard = d.hard
	band = d.band
	rough_speed = d.rough
	calm_speed = d.calm
	tense_rate = d.tense
	shift_chance = d.shift
	talk = d.talk
	size = d.get("size", 1.0)
	lets_go = d.get("lets_go", true)
	frail = d.get("frail", 1.0)
	dislocation_chance = d.get("dislocation", 0.0)
	body = d.get("body", "")
	look = d.get("look", {})


func first_name() -> String:
	return display_name.split(",")[0]
