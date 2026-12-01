class_name RollGuide
extends RefCounted
## Rolling the patient over, in both games. Two rules:
##
## You can't roll them at will. The roll key only works while you hold a part, and only turns them
## to a way of lying that part can be worked in (GameData.part_poses): holding a shin turns them face
## down or onto their back, never onto a side; an arm can be worked any way, so holding one turns them
## a quarter either way. If there's no other way to lie for it (the neck, on their back), they say so.
##
## The patient leads you to it. Working a stuck joint you've found while they lie wrong for it, each
## failed try (pressing for TRY seconds: it can't give) takes them a step further: first they say it
## won't work like this, then they rock the way they need to turn, then they offer to turn over, and
## the roll key takes them up on it. A patient who says exactly what's wrong offers sooner.
##
## The game gives it what it needs as callables, and calls update() every frame and key() on the key.

const TRY := 2.0                         # pressing this long against a joint that can't give is one failed try
const OFFER_FOR := 10.0                  # their offer to turn over stands this long (seconds)

var _quarters: Callable                  # -> int: how they lie (0 on the back, 1 / -1 on a side, 2 face down)
var _is_rolling: Callable                # -> bool
var _roll: Callable                      # (dir: int) -> bool: start a quarter turn
var _rock: Callable                      # (dir: int): they rock that way and settle back
var _say: Callable                       # (text: String)
var _before: Callable                    # (their_idea: bool): a roll is about to start (let go, the grunt...)
var _after: Callable                     # (): the roll is over (they say how they lie now)

var _key := ""                           # the joint the tries are counted on
var _pressed := 0.0
var _tries := 0
var _offer := 0.0                        # their offer stands this much longer (0: none)...
var _offer_key := ""                     # ...to turn over for this joint
var _queue := 0                          # quarter turns still to go in the roll under way (signed)
var _busy := false                       # a roll this started is under way


func _init(quarters: Callable, is_rolling: Callable, roll: Callable, rock: Callable, say: Callable, before: Callable, after: Callable) -> void:
	_quarters = quarters
	_is_rolling = is_rolling
	_roll = roll
	_rock = rock
	_say = say
	_before = before
	_after = after


func reset() -> void:
	_key = ""
	_pressed = 0.0
	_tries = 0
	_offer = 0.0
	_queue = 0
	_busy = false


## they've offered to turn over (the roll key takes them up on it)
func offered() -> bool:
	return _offer > 0.0


## every frame. key: the stuck joint you're working that you've found and that can't be worked the
## way they lie ("" if none); pressing: you're pressing it; talk: how they talk (PatientProfile.talk)
func update(dt: float, key: String, pressing: bool, talk: String) -> void:
	_offer = maxf(0.0, _offer - dt)
	if _busy and not _is_rolling.call():
		if _queue != 0 and _roll.call(signi(_queue)):          # (a half turn is two quarter turns)
			_queue -= signi(_queue)
		else:
			_queue = 0
			_busy = false
			_after.call()
	if key != _key:
		_key = key
		_pressed = 0.0
		_tries = 0
	if key == "" or not pressing or _busy or _is_rolling.call():
		return
	_pressed += dt
	if _pressed < TRY:
		return
	_pressed = 0.0
	_tries += 1
	match _step(talk):
		1:
			_say.call(GameData.line("roll_words"))
		2:
			_rock.call(signi(GameData.roll_to(GameData.poses_for(key), _quarters.call(), 1)))
			_say.call(GameData.line("roll_cue"))
		_:
			_offer = OFFER_FOR
			_offer_key = key
			_say.call(GameData.line("roll_offer"))


## how far along they are after this many tries: 1 they say it, 2 they rock, 3 they offer
func _step(talk: String) -> int:
	var first_offer := 2 if talk == "specific" else 3
	if _tries < first_offer:
		return _tries
	return 3 if (_tries - first_offer) % 2 == 0 else 2          # (then, between offers, they rock again)


## the roll key (dir 1 / -1: which way round you'd rather they went). held: the joints of the part
## you hold ([] if you hold nothing). True if a roll started.
func key(dir: int, held: Array) -> bool:
	if _busy or _is_rolling.call():
		return false
	var turns := 0
	var their_idea := false
	if _offer > 0.0:
		turns = GameData.roll_to(GameData.poses_for(_offer_key), _quarters.call(), dir)
		their_idea = true
		_offer = 0.0
	elif held.is_empty():
		_say.call(GameData.line("roll_no_hold"))
		return false
	else:
		turns = GameData.roll_to(GameData.part_poses(held), _quarters.call(), dir)
		if turns == 0:
			_say.call(GameData.line("roll_fine"))
			return false
	if turns == 0:
		return false
	_before.call(their_idea)
	if not _roll.call(signi(turns)):
		return false
	_queue = turns - signi(turns)
	_busy = true
	_tries = 0
	_pressed = 0.0
	return true
