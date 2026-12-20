# Test a Stage 2 driver in Bot Lab

Use the `experiment/stage2-bot-lab` checkout. Bot Lab runs one lap offline
with the game's physics. You can play with the scripted **Teacher demo**
immediately. **Speed Demon** appears only when you import a learned driver
that the Stage 2 study selected.

## Start the game

On Linux, run `./build/linux/SlimmyDrift.x86_64` with `SlimmyDrift.pck` beside
it. To play the Web build, run the following command from this checkout and open
<http://127.0.0.1:8060>:

```sh
uv run --no-project python -m http.server 8060 --bind 127.0.0.1 --directory build/web
```

To build both versions, install [Godot 4.7.2 and its export templates](builds.md)
and run `uv run --no-project python tools/project.py export Linux Web`.
Use the project helper for Web. It sets up landscape touch input and a separate
browser database. To play from the editor, open `project.godot` and press F5.

Choose **Home → Bot Lab**. If you have a [driver pack](#export-a-driver-after-the-remote-study),
choose **Import .sdbot**. Check the method, base pilot and short file ID
above the start button. A rejected file leaves the current driver in place.
**Use demo** unloads the pack.

## Compare the bots on equal terms

1. Choose **Watch bots** and **Solo pace**. Each bot drives independently.
   They can pass through each other. Moving hazards and catch-up boosts are off.
2. Select the circuit picture to browse tracks. Choose **Forward** or **Reverse**.
   For a first run, try Tidepool Bay in the Nassin GRT.
3. Select the Stage 2 car, then **Match cars**. This copies the first listed
   driver's car to everyone on the grid. Each car keeps its factory specs.
4. Choose **Watch race**. Follow the Stage 2 car through a bend and a jump.
   Use the arrows to switch to Pro. Choosing a car turns off automatic switching.
5. After both bots finish, choose **Swap & race**. This repeats the same setup
   with the starting lanes reversed. Both bots must finish in matching cars,
   clear the jumps and avoid resets in each race. A fallback also rules out a pair.
6. Read **Both lanes** for each driver's left and right times, total and gap.
   The podium shows the winner of the second race. **Race again** starts a
   fresh comparison.

The first sector starts at green, including the run to the start line.
The remaining sectors run between accepted rings and the finish. Mint marks
the fastest comparable times. A driver who times out keeps completed sectors.
Use these runs to inspect handling. The remote study determines whether a
pace difference holds up across track families and seeds.

### Follow the controls

Use **Left/Right** or **LB/RB** to switch drivers, **Tab** or **Y** for the
automatic camera, and **Space** or **A** to toggle fast finish. **C** or **X**
cycles the camera angle for this race. On touch, use the buttons below the
car. Fast finish still simulates every driving tick.

Read the line under the driver's name:

- **Original Quick Pro** is the game's Pro pilot, even in a two-car race.
- **Stock plan** means the Stage 2 pilot is using its base plan. The game
  protects launches, jumps and recoveries from tactical changes.
- **Target** shows the requested percentage change to corner speed before
  the speed cap. **Line** shifts the target in meters. Positive is right.
- A direct driver shows steering, gas or brake, and **Drift** when it requests
  the handbrake.
- **Stock fallback** means an invalid action ended policy control for this race.
  Discard the comparison.

## Take the wheel

Choose **Race Stage 2**, **Race Pro** or **Race both**. The first button reads
**Race Speed Demon** when a selected learned driver is loaded. In a three-car
race you start behind both bots. **Swap lanes** exchanges the two front cars.
Choose **Start race** and use the [normal controls](play.md#controls).

Try **Contact** to see how the cars react to other drivers and moving hazards.
Stage 2 trains solo pace. Leave overtaking and defense for Stage 3.

Press **Esc** or **Start** to pause. **Back to Bot Lab** keeps the current
setup and driver in memory. **Home** clears both. The experimental build uses
its own profile. Exhibitions award no progress or records and write no ghosts,
replays or Quick Race settings.

## Export a driver after the remote study

Follow `docs/stages/02-reinforcement-learning.md` in the private research
repository on the remote machine. Finish the study through `driftbots stage2 final`.
Keep the registered research checkout, environment and pinned game unchanged.
Copy [export_stage2.py](../tools/export_stage2.py) outside those checkouts,
for example to `../export_stage2.py` relative to the research root.

From the research root, run:

```sh
uv run --frozen --extra train python ../export_stage2.py \
	--run runs/speed-demon-01 --game ../slimy-drift-research-game
```

Use the run path, game path and dependency extra from registration.
The game path must point to the pinned simulation checkout at
`cfa4703b98996246e85bc15616f3db9444558109`. The Bot Lab branch has a different revision.

Transfer only `runs/speed-demon-01/selected.sdbot` privately to the device
you play on. Keep the splits, checkpoints and run reports on the remote machine.
The game checks the pack's format, size, checksum and compatibility.
The checksum detects damage. Only import packs from a trusted source.

After importing, check that **Selected**, the method and the base pilot
match the final decision. For learned drivers, also compare the displayed
seed with `representative_seed`. Use the same file ID when repeating a race.

The selection can also be stock, tuned rules or the scripted teacher.
The game labels each separately. A blocked decision produces no selection.
To inspect a specific trained driver after a valid decision, add
`--inspect clone`, `--inspect ppo-speed`, `--inspect ppo-line` or `--inspect direct`.
The resulting `diagnostic-<method>.sdbot` carries a **Diagnostic** label.
Direct controls require the study's launch checks to pass.
