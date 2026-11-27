# Name Keychain Generator for PrusaSlicer

Create 3D-printable name keychains directly in PrusaSlicer. Enter one name, or a comma-separated list to get one keychain per name. Choose the font, the body shape, and where the ring goes, and print the raised letters in a second color.

![Two-color name keychain with a pill-shaped body and a ring on the left, on the build plate in PrusaSlicer](assets/example.png)

This plugin requires **PrusaSlicer 3.0.0-alpha13 or newer**, the first version with the in-app Plugin Marketplace. See the [PrusaSlicer release notes](https://github.com/prusa3d/PrusaSlicer/releases/tag/version_3.0.0-alpha13#plugin-marketplace).

## Quick start

1. Open **Plugins → Name Keychain Generator**.
2. Enter a name, such as `Alex`, or several names, such as `Alex, Mia, Noah`.
3. Pick a font and click **Run**.
4. With several names, PrusaSlicer stacks the keychains in the middle of the bed. Press **A** to arrange them.

## Settings

| Setting | Default | What it does |
| --- | --- | --- |
| Names | `Alex` | One keychain per comma-separated name. Up to 20 names of up to 32 characters each. |
| Font | PrusaSlicer's default | Any font PrusaSlicer can use for text. Bold fonts give the sturdiest keychains. |
| Text size (mm) | 14 | The font size. Capital letters are about 70% of it, so 14 mm gives capitals about 10 mm tall. |
| Raised text height (mm) | 1.2 | How far the letters stand above the base. |
| Base thickness (mm) | 3 | Thickness of the body under the letters. |
| Shape | Pill | See [Shapes](#shapes). |
| Border around the text (mm) | 3 | Space between the letters and the edge of the body. The outline shape needs 1 to 10 mm. The other shapes accept 0 to 30 mm. |
| Ring | Left | Puts the ring on the left, centered on the text, or on top, centered above it. **Ring: none** leaves it off, for a name tag or a magnet. |
| Ring hole diameter (mm) | 5 | Fits a split key ring. Use 2 to 15 mm. The wall around the hole is at least 2.5 mm. |
| Two colors | Off | See [Two-color prints](#two-color-prints). |

## Shapes

- **Pill:** A plate with fully rounded ends.
- **Rounded rectangle:** A plate with rounded corners. The corner radius matches the border, and is at least 1.5 mm.
- **Outline (follows the letters):** The body traces the letters at the border distance, like a sticker. The plugin builds it from copies of the letters set in two rings around the text, because PrusaSlicer has no outline tool for plugins. Small openings, such as inside an `o` or `e`, fill in once the border is about half their width.

Very thin fonts can leave a slightly wavy outline edge. Use a bolder font, or the rounded rectangle or pill.

## Two-color prints

Raised letters in a contrasting color are the classic look. Use the **Two colors** dropdown:

- **Two colors: color change (one nozzle):** The plugin inserts an `M600` filament change before the first layer that has only letters. It reads the layer heights from the print preset, so the change always lands on a real layer. The printer pauses, you swap the filament, and the letters print in the new color.

  **Preview shows only one layer in the new color.** Plugins can only insert custom G-code, so PrusaSlicer marks the change with a **G** on the layer slider but doesn't know the filament changed. The print is still correct: every layer after the change prints in the new filament. The filament change also isn't included in the print time estimate.

  For a preview in two colors, choose **Two colors: off** and add PrusaSlicer's own color change instead: in Preview, move the layer slider to the first layer above the base and click **+**.

  The change applies to every object on the bed, so print keychains on their own bed. Printers that don't support `M600` need a different command.
- **Two colors: second tool (multi-tool):** The letters print with tool 2 and the body with tool 1. This needs a printer with at least two tools, such as the Prusa CORE One INDX or XL.

## Limits

PrusaSlicer 3.0 alphas stop working at about 1,000 model parts in a scene, and each keychain is made of several parts. The plugin keeps a batch under 900 parts:

- An outline keychain with the default 3 mm border has 36 parts, so all 20 names fit.
- A larger border needs more copies of the letters. With a 10 mm border, about 9 names fit.
- Rounded rectangles and pills need only about 10 parts each.

Generate large batches in an empty project, because existing objects also count toward the limit.

Each keychain must stay under 1,000 mm on each side.

## Errors

PrusaSlicer doesn't show errors from plugins yet. If the plugin can't create the keychains, it puts a plate on the bed with the reason embossed on it instead. Delete the plate, change the settings, and run the plugin again.

## Development

Copy `.luarc.json.example` to `.luarc.json` and point it at your copy of the PrusaSlicer Lua API stubs for editor completion.

| Path | Contents |
| --- | --- |
| `name_keychain.lua` | The menu command and its dialog |
| `lib_spec.lua` | Reads and checks the dialog values |
| `lib_layout.lua` | Plans the body, ring, and outline copies as plain numbers |
| `lib_keychain_geometry.lua` | Turns the plan into PrusaSlicer volumes and objects |
| `lib_error_plate.lua` | Shows errors on the bed |

The bundle is flat: PrusaSlicer's Marketplace install fails on bundles with subfolders, so the shared modules sit next to the command as `lib_*.lua` files. Keep new files at the root too.

The **Check** workflow checks the Lua syntax on every push. Publishing a GitHub release whose tag matches the `version` in `manifest.json` signs the bundle and publishes it to the Plugin Marketplace.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
