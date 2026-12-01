# Bonesetter RPG

![Bonesetter RPG](assets/title/title_art.png)

**[Play or download it on itch.io](https://babyricoo.itch.io/bonesetter-rpg)**

For generations, the Tan family has set the bones of the empire with nothing but their hands. Their secret is that they listen. Every joint, every limb, and every breath holds a melody and only those who know the craft can hear it. To them, the body is but a mere instrument, to be tuned to its greatest potential. But Master Tan has grown old. His hands have begun to shake, and his hearing has begun to waver. With no children to carry on the craft, the old master took you in and taught you the dying family's tradition. Now the Emperor has asked for the hands of the Tan family. Today, those hands are yours.

Bonesetter RPG is a first-person, physics-driven game about healing with your bare hands in a Chinese imperial court. You have one day and five patients, from a nervous stable boy to the impatient Emperor.

Move each patient's limbs to feel where a joint is stuck. Pin the body with one hand, and put pressure with the other, then flick the mouse at the right moment to shift it back into place.

However, the body will fight back. Patients hold their breath, pull against you, and tense up if you handle them roughly. Hurt the same joint too many times and they die by your hands. Kill the Emperor and you're executed. Stay calm, listen to the body, and honor the Tan family.

## Play

- **In the browser:** open the [itch.io page](https://babyricoo.itch.io/bonesetter-rpg). A mouse and keyboard are needed.
- **On Windows:** download the zip from the [itch.io page](https://babyricoo.itch.io/bonesetter-rpg), unzip it and run `BonesetterRPG.exe`.
  If Windows says it protected your PC, choose *More info*, then *Run anyway*.

## Run from source

1. Install [Godot 4.7](https://godotengine.org/download) or later (the standard build is enough).
2. Clone this repository:
   ```
   git clone https://github.com/ethanntann/bonesetter-rpg.git
   ```
3. In Godot, choose *Import*, pick `project.godot`, then press F5.

## Controls

| Input | Does |
|---|---|
| W A S D / mouse | Walk / look, and move the limb you hold |
| Hold left-click | Take hold of a part |
| Right-click | Pin a part with your other hand |
| Hold Space | Press into a stuck joint |
| Space | Respond to a reflex (tap, mash or let go) |
| Flick the mouse | Shift a joint that is ready |
| R / Q | Turn the patient for the part you hold |
| Tab | Case notes |
| X | Bone vision |
| E | Continue |
| Esc | Pause, and the full list of controls |

## How it's built

Made in Godot 4.7 with GDScript.

- **Physics puppet:** the patient is a custom active ragdoll, not Godot's built-in one. Muscle, gravity and your hands drive each joint, and a custom contact solver keeps limbs out of the table and each other.
- **Procedural patients:** where a joint is stuck depends on how far that limb can really move from how the body lies.
- **Flick detection:** the game learns your usual mouse speed, so a flick is measured against you and works at any sensitivity.
- **Procedural music:** there are no fixed songs. Each stuck joint starts its own pentatonic melody on a synthesised zither, and your hands play it note by note until the joint is free.
- **First-person body:** full-body arms and legs with two-bone IK that reach for whatever you hold.

```
autoload/   sound and the game clock
data/       patients, joints and dialogue
game/       the rules, one mechanic per file
patient/    the patient's body, physics and x-ray
player/     your hands, body and movement
ui/         HUD, case notes, menus and shaders
scenes/     main.tscn, the whole game
tools/      dialogue editors, sound and title art scripts
```

## Credits

Character models: ["Rigged Characters"](https://sketchfab.com/3d-models/rigged-characters-482b7772d3544f70851305212cecc7f1)
by MotionStreamStudios, [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/), with the rig rebuilt and the parts
recoloured. Fonts: Noto Serif, Cinzel and Ma Shan Zheng, SIL Open Font License.

## License

The code is under the [MIT License](LICENSE). The character models and fonts keep the licenses above, and the MIT License doesn't cover the sound recordings.
