# Tune your controls

[Driving defaults](play.md#controls) · [Local keyboard seats](play.md#local-play) · [Gamepad](#gamepad) · [Touch](#touch) · [Dashboard](play.md#read-the-dashboard)

Choose **Settings** from home. For a quick first adjustment, start with
the problem you're trying to solve.

| What happens | Where to look |
| --- | --- |
| My car turns or creeps with my hands off the pad | **Controls → Controller setup → Calibration**. Check the live meters and [adjust the deadzones](#calibration). |
| Full steering takes too much thumb travel | **Driving → Steering**. Raise the sensitivity a little and try the same corner again. |
| My phone buttons sit too close to the edge | **Mobile → Edge spacing**. Increase it, then use **Edit & try controls** to fine-tune individual buttons. |
| I want less movement or clearer colors | **Accessibility → Reduced motion** steadies the camera. Try the **Color assist** samples to find a readable palette. |
| I want fewer gauges or more driving data | **Race HUD → HUD preset**. Preview **Minimal**, **Standard** or **Detailed**. |

## Menus and text entry

Use the sidebar in Settings, **Page Up / Page Down** on a keyboard or
**LB / RB** on a pad. Touch players can swipe sideways across a label to
change pages or scroll vertically. Each page remembers its scroll position
while Settings stays open. Choose **?** for help with an option.

| Menu action | Keyboard | Gamepad |
| --- | --- | --- |
| Move between items | Arrows | D-pad or left stick |
| Select | Enter or Space | A |
| Go back | Esc | B |
| Cycle cars, gallery pages or settings tabs | Page Up / Page Down | LB / RB |

To enter text with a controller, highlight the field and press **A**.
Use the D-pad or stick to select a character and **A** to type it.
**X** deletes one character and **Clear** empties the field. **Y**
switches case and **RB** inserts a space, or a slash in the server field.
The room-code keyboard offers only valid characters. **Start** keeps the
entry and **B** cancels it. After entering a code, choose **Join**.

### Keyboard

In **Settings → Controls**, scroll to **Keyboard**. Select the key beside
an action and press its replacement. A key already in use swaps jobs.
**Esc** cancels the change. The arrow keys always drive, and the
[split-screen keyboard seats](play.md#local-play) keep their fixed layouts.

**Reset keyboard** asks before restoring all keyboard bindings. If a
reset or swap moves your talk key, check **Audio → Proximity chat** and
choose **Hold to talk** again when you're ready. **Reset page** on
Controls restores only the stick deadzone and gamepad vibration.

## Gamepad

A gamepad works on any supported platform that recognizes it. Press a
button to wake a connected pad, especially in a browser. Phones and
tablets keep one player per screen, even with a keyboard or controller.

Open **Settings → Controls → Controller setup**. Choose the controller
above the diagram. **LB / RB** switches between **Driving buttons** and
**Calibration**. The diagram uses standard A/B/X/Y positions. Your
controller may have different labels.

![Controller setup with the driving actions and live meters for steering, LT and RT](media/controller-v08.png)

### Driving buttons

1. Select a driving action. Its current input lights up on the diagram.
2. Press the new button or squeeze a trigger firmly. If it already has an action, the two swap. Check the message below the diagram. **Esc**, **B** or **Start** cancels a pending assignment.
3. **Save** applies the layout to every local controller, including split-screen seats. **Cancel** discards the draft.

| Race action | Standard | Button pedals |
| --- | --- | --- |
| Gas | RT | A |
| Brake or reverse | LT | X |
| Turn left / right | D-pad left / right | D-pad left / right |
| Drift | A | RB |
| Recover | Y | Y |
| Camera | X | D-pad down |
| Look back | RB | LT |
| Horn | LB | LB |
| Shift up / down in Manual | R3 / L3 | R3 / L3 |

**Button pedals** is a one-tap starting layout. **Reset buttons** brings back the standard assignments. You can use A, X, Y, LB, RB, LT, RT, L3, R3, D-pad left, right or down, and any rear paddles the device reports as P1–P4. Triggers give proportional input for gas, brake and steering. For a one-press action such as the horn, release the trigger between presses.

The left stick always steers. **Start** opens the race menu. The right
stick and **Back / Select** handle [crew calls](play.md#share-a-car) and
[reactions](play.md#react-to-other-cars). D-pad up stays reserved for
[push to talk](play.md#talk-to-nearby-drivers) online. Menu controls
stay fixed. Remapping preserves each teammate’s assigned driving actions.

### Calibration

If a released stick turns the car, or a fully squeezed trigger gives partial throttle, open **Calibration**. Watch **Raw** for the physical signal and **Output** for the corrected one. The steering sensitivity in **Driving** still applies after this step.

1. Select **Calibrate**. Release the stick and both triggers for 1.3 seconds.
2. When prompted, move the left stick fully left and right and squeeze both triggers through their full travel within six seconds.
3. Check that output is near zero at rest and reaches 100% at full travel. A failed sweep keeps your previous readings.
4. Adjust **Stick deadzone** (0–45%, default 13%) or **Trigger deadzone** (0–35%, default 4%) if the input still moves at rest. A larger deadzone means you move farther before the game responds.
5. **Test rumble** sends a short pulse at your chosen vibration strength. It requires a connected controller and a nonzero **Gamepad vibration** setting. Some devices and browsers do not provide vibration.
6. Press **Save**. To start over, **Reset** in this tab restores both deadzones and clears the selected model's calibration. Your button layout stays intact.

The deadzones apply to every local pad. Travel is measured separately per controller model, so two pads with the same reported model share a calibration. The eight most recently added models fit on one device. Driver backups include assignments and deadzones. Calibration and model keys stay local.

## Touch

Hold your device in landscape. Under **Settings → Mobile**, start with
**Touch controls → Auto** for a detected touchscreen or **On** to show
the buttons in races. Use **Off** if you drive with a gamepad and want
the buttons hidden. Choose a **Layout**, then adjust **Edge spacing**.
The preview shows how the controls fit around the dashboard.

The status below the preview shows your platform, whether race touch is
active, connected pads and the canvas size in game layout units. Matching
side margins leave room for a cutout in either landscape direction.

| Steering style | Try this |
| --- | --- |
| Buttons | Hold an arrow to turn. Slide between brake and gas. |
| 360° joystick | Push up and right to accelerate into a right turn. Pull down to brake or reverse. |
| Steering wheel | Rotate the rim or drag across the center. Lift to straighten. |
| Slide | Drag sideways. Distance from center sets steering strength. |
| Gyro | Lower one edge of the phone to turn. Use the slider for a quick override or if motion access is unavailable. |

Press **Drift** or hold the open road between the controls. The buttons
light up on contact. The pedal bars show how much gas or brake you're
applying, including when you move the joystick. Shared crews see the
driving controls for their current job. Everyone can honk.

![Mobile controls and dashboard in landscape](media/touch-v09.jpg)

### Fit and test the layout

**Edit & try controls** opens a separate layout for each steering style.
Drag a control into either thumb area, nudge it with the arrows or resize
it from 70% to 140%. **Swap sides** moves both groups and keeps the
steering arrows in reading order. If the dashboard leaves less room on one
side, the editor tries to fit the controls and tells you if it shrank any.
A layout that will not fit leaves your previous arrangement in place.

**Undo** and **Redo** keep 32 edits during this visit. A drag counts once. **Reset control** restores the selected button when its original space is free. **Reset layout** starts this steering style over. Both resets can be undone.

Choose **Try controls** to check the draft. Hold gas, turn and press
Drift together. Tap Horn and Recover to check their feedback. The test
uses the same inputs as a race, works even when race touch is off and
keeps inputs on this device. **Back to edit** returns to the layout.
**Save** keeps it and **Cancel** discards changes.

For manual gears, set **Settings → Driving → Transmission → Manual**.
Swipe up or down while holding the gas pedal. Return your thumb to the
starting point between shifts. In a shared car the teammate on gas
usually shifts. In [Remote Mechanic](play.md#crew-challenges), helpers
shift for the driver.

### Gyro

Choose **Mobile → Layout → Gyro**. Hold your phone comfortably in
landscape, tap **Center gyro** and tilt left and right while watching
the preview. In a browser, choose **Enable gyro** and allow motion
access if prompted. The horizontal slider can override tilt and keeps
steering available if your device has no motion signal.

**Full turn** sets how far to tilt for maximum steering. Start with 28°
and adjust between 12° and 50°. A higher value makes a small tilt gentler.
Motion readings stay on the device. Centering during **Try controls**
lasts only for that test.

### Vibration

On a phone or tablet use **Mobile → Impact vibration** for short pulses
on hits and landings. Set **Controls → Gamepad vibration** separately
for a connected controller. Pads can also respond to slides and rough
shoulders. Each split-screen pad follows its own car. Set a slider to
zero to mute that device's feedback. Support varies by device and browser.

## Verification

Automated checks cover [controller bindings and calibration](../tests/gamepad.gd),
[settings navigation, dashboard presets and reset behavior](../tests/dashboard.gd),
[layout history and live trials](../tests/touch_editor.gd),
[multi-touch and tilt](../tests/touch.gd), [Web motion](../tests/web_motion.mjs)
and [save validation](../tests/archive.gd).

For real-device checks, test trigger travel and vibration on the target
controller, both landscape orientations on a phone, a blocked motion
permission and a disconnect during a race.
