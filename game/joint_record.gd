class_name JointRecord
extends RefCounted
## What the treatment knows about one joint during a visit.

var problem := false                 # it is (or was) stuck this visit
var found := false                   # you know where it's stuck (told, or felt)
var touched := false                 # your hand has felt the stuck spot (the body shows it from then on)
var hurt := 0                        # times you hurt it

