# Negotiation room refinement

The room is a fictional formal interior for the existing Paris 1919 scenario. Its
finishes, paintings and furnishings are original studies. The flags and seat
ordering follow the existing negotiation scene.

## Files and ownership

- `art_source/output/versailles_room.blend` contains the editable room study,
  including packed textures and a preview camera and lights.
- `art_source/output/v3/senior_mediator/` and
  `art_source/output/v3/scholarly_delegate/` contain the editable delegate
  sources. Their matching runtime GLBs are in `godot/assets/characters/`.
- `godot/scripts/room_architecture.gd` builds the room finishes and table
  details in Godot. `versailles_room_decor.gd` owns the gallery, plants and
  other decoration. The Blender study follows the same dimensions and design.
- `godot/scripts/versailles_room_preview.gd` owns the cameras.
  `negotiation_seating.gd` owns the participant places and flags.
  `game_client.gd` places the occupied chairs and plays the seated clips.
- `godot/scripts/import_delegate_colors.gd` enables the exported vertex colors
  on the fitted hair, brows and beard in Godot.

The source head and neck are separate overlapping shells. The refinement keeps
the source head and neck, tucks the upper neck inside the jaw, blends the neck
weights and fits the folded collar around the opening. The tabletop reach is
baked into copies of the seated actions. The player eye remains at its original
seat position.

## Rebuilding

Run the following from the repository root with Blender 4.2. The artifact root
keeps generated trials away from the checked-in assets.

```text
blender -b --python art_source/scripts/build_suited_negotiator.py -- --persona senior_mediator --artifact-root D:/path/to/staging --skip-previews
blender -b --python art_source/scripts/build_suited_negotiator.py -- --persona scholarly_delegate --artifact-root D:/path/to/staging --skip-previews
```

`generate_room_textures.py` requires NumPy and Pillow. It writes deterministic
textures into `godot/assets/versailles/refined/`. To rebuild the room study,
run `build_blender_room.py` from the repository root and save the active scene
as a new Blender file. The room script leaves any existing scenes intact.

```text
blender -b --python art_source/scripts/build_blender_room.py --python-expr "import bpy; bpy.ops.wm.save_as_mainfile(filepath='D:/path/to/room-study.blend')"
```

The Godot room uses the compatibility renderer. For an offline UI review, open
`godot/tests/fixtures/room_web_review.tscn`. The capture script writes the
overview, speaker, notes and close views to a supplied directory.

```text
godot --path godot --rendering-method gl_compatibility --script res://tests/capture_room_refinement.gd -- D:/path/to/screenshots
```

## Review images

The `screenshots/` directory contains the game interface at 1280×800 and
1920×1080, both speaker views, notes, and front, profile, three-quarter and
rear views of each delegate in both seated clips. Close views hide the HUD
and table flags to expose the geometry. The original comparison renders remain
in `D:/projects/CASES-room-review-20261215` on Marcus’ computer.

## Verification

Run the Godot scripts with `godot --headless --path godot --script
res://tests/<name>.gd`. The checks cover room cameras, integration, seating,
dialogue-driven camera follow, all four character rigs, fitted surface colors
and wrist heights. The Blender
neck contract and clean GLB reimport checks take the artifact path after `--`.

The following checks passed on the saved assets with Godot 4.7.2 and Blender
4.2.2.

| Check | Result |
| --- | --- |
| `validate_room_camera.gd` | Pass |
| `validate_dialogue_camera_follow.gd` | Pass. French and Chinese dialogue turns the camera from the player eye, while player dialogue restores the overview |
| `validate_room_integration.gd` | Pass |
| `validate_negotiation_stage.gd` | Pass, including the expected warning for an unsupported test country |
| `validate_suit.gd` | Pass for all four assets |
| `validate_room_delegate_geometry.gd` | Pass for both refined delegates |
| `test_neck_repair_contract.py` | Two tests passed for each source blend |
| `test_exported_delegate.py` | Pass for both GLBs, each with 65 bones and both seated clips |
| Web release export | Pass |

The exported game menu and an offline build of the review fixture were opened
in Chrome. The fixture showed the room and speaker view with the dialogue
interface. The fixture uses sample dialogue and makes no backend requests.

The table fill light has shadows disabled to avoid visible shadow-map artifacts
on the collar in the compatibility renderer. The directional window light
retains shadows for grounding.

The models retain the stylized source faces. Close inspection can still reveal
faceted jaw and neck shading, simplified hair and angular garment edges.
The normal player view is the primary composition target.
