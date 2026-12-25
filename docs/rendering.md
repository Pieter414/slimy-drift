# Choosing a look in Slimmy Drift

Open **Settings → Graphics**. Pick a picture to try that style. The preview
uses the same car, paint, camera and stretch of road. The Realistic card
changes with your choice of renderer. Both looks use the same low-poly
models.

| Default | Realistic with Advanced effects |
| :---: | :---: |
| ![Red coupe on the original neon grid](media/default-v011.webp) | ![The same coupe in the city light](media/realistic-v011.webp) |

**Default** is the starting choice, including after an upgrade. **Realistic**
lets the sky light the scene. Paint, tinted glass, tires, stone, wood, ice,
water and lava react differently to that light. Rain changes the sheen of
the road and the varnish on cars. The jump markings stay matte so you can
read them as you approach.

You can change styles while playing. Your room, weather clock, car stats,
steering and records stay the same. These five new choices stay on your
device, even when you transfer a profile. Online races keep running while
you have settings open.

| Cold moonlight | Hot lava |
| :---: | :---: |
| ![Aurora and lighthouse above the icy shoreline](media/aurora-v011.webp) | ![Molten lava and glowing eyes below the volcano course](media/volcano-v011.webp) |

## Which settings should I use?

| Device or goal | Suggested starting point |
| --- | --- |
| Phone, tablet or Web | Try Realistic with Low and Auto resolution. Raise Quality to Balanced for smoother edges. |
| Desktop with integrated graphics | Try Balanced with Advanced effects off. Lower the mirror detail or switch off bloom if needed. |
| Desktop with a dedicated GPU | Try Realistic, Advanced effects and Balanced. Raise Reflections to High for nearby scenery, then try High shadows. |
| Four players sharing a desktop | Start with Balanced, Auto resolution and Motion blur off. Every camera draws its own view. |
| Prefer a sharp image while turning | Disable Motion blur. Try Temporal AA off with Balanced or High if you prefer crisper edges in motion. |

A desktop starts on the Compatibility renderer. Choosing Realistic enables
the new materials and lighting immediately. For **Advanced effects**, keep
the switch on and choose **Save & restart** from the main menu. The button
appears when a renderer change is pending and you are out of the room and
race. You can also close and reopen the game later. The message under the
pictures tells you what is active.

Turning off Advanced effects disables the extra passes immediately.
Restart to switch the renderer back to Compatibility. Phones, tablets
and browsers always use Compatibility. If a desktop falls back to it,
the unavailable switches stay hidden.

| Setting | What changes |
| --- | --- |
| **Reflections** | Auto keeps sky reflections on even at Low in Realistic. High with Advanced effects adds nearby objects visible on screen. Off turns off the reflective finish. The rear-view mirror has its own setting. |
| **Shadows** | Realistic follows the footprint and individual wheels. Higher shadow levels add directional shadows. Advanced effects add short-range occlusion at contact points. |
| **Bloom** | A soft glow surrounds highlights such as hot lava and lit signs. You can turn it off independently. |
| **Temporal AA** | Advanced effects can combine consecutive frames to reduce edge shimmer. When disabled, Balanced and High use 2× and 4× multisampling. |
| **Motion blur** | Advanced effects use screen velocity and depth to soften fast motion in the 3D race view. The HUD, mirror and still exports stay clear. **Accessibility → Reduced motion** always overrides this option. |

If the game cannot start after a driver change, launch the desktop executable
once with `--rendering-method gl_compatibility`. Select Default or switch off
Advanced effects, save and exit. Another recovery option is to close the game
and remove only `slimmy-renderer.cfg` from the game's
[Godot user data directory](https://docs.godotengine.org/en/stable/tutorials/io/data_paths.html#accessing-persistent-user-data-user).
Keep `driver.cfg`, your saves and the replay library.

## How the renderer works

- Six original HDR panoramas provide environment lighting for daylight,
  moonlight, cities, lava, orbit and the studio. Each sky retains the route's
  painted horizon, sun or moon direction and night effects. The weather layer
  reapplies its current state when you change settings.
- The materials use microfacet shading with normal, roughness and occlusion
  data packed into a single texture per surface.
  Realistic uses AgX tone mapping on Forward+ and a filmic curve on
  Compatibility. The sky supplies indirect light and reflections outside
  the camera view. Screen-space reflections can only trace visible surfaces.
  Off-screen vehicles and scenery have no exact reflected image.
- The desktop blur pass copies color and depth into a reusable buffer, then
  samples along pixel motion vectors. It rejects dissimilar depths and skips
  large camera cuts. Instruments are composed separately. Menus, photos and
  the mirror avoid the extra pass.
- `client/render/pipeline.gd` selects the renderer and camera effects.
  `client/render/lighting.gd` owns environment copies and
  `client/world/surface_finish.gd` applies materials to individual instances.
  The shared baked scenes remain usable by both styles.

## Rebuilding and testing

The image maps and preview cards ship in the repository. Only regenerating
them requires the following optional tools. Run the commands from the
repository root with Godot 4.7.2. The Python generators use NumPy and
Pillow. Run the picture commands with a graphical display.

```sh
python tools/render_maps.py
python tools/light_probes.py
godot --headless --editor --path . --import
godot --path . --rendering-method gl_compatibility --script tools/render_styles.gd -- --cards
godot --path . --rendering-method forward_plus --script tools/render_styles.gd -- --cards
godot --headless --editor --path . --import
godot --headless --path . --script tests/graphics.gd
godot --path . --rendering-method forward_plus --script tools/test_shutter.gd
```

For a visual comparison replace `--cards` with `all` or a list such as
`neon volcano aurora orbit`. The tool saves a flyover, grid and close-up
for each style in `build/looks/<renderer>/`. Also test a live race, the
mirror, a weather change, a driver swap, the garage and a rematch. Try
turning Advanced effects off, restarting and returning to Default.

[Playing guide](play.md) · [Build guide](builds.md)
