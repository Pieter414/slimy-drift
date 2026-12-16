# Tune your controls

See the [driving defaults](play.md#controls) and [split-screen keyboard layouts](play.md#local-play). A gamepad can drive a car on any supported platform that recognizes it. Phones and tablets keep one player per screen, even with a keyboard or controller connected.

## Gamepad

Open **Settings → Controls → Controller setup**. Choose the controller above the diagram. Press a button to wake a connected controller, especially in a browser. The diagram uses standard A/B/X/Y positions. Your pad may have different names printed on those buttons.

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

The left stick always steers. Navigation stays familiar even after remapping. **A** selects in menus, **B** goes back, **Start** pauses and the bumpers switch tabs. The right stick and Back button support crew calls. D-pad up stays reserved for push to talk online. Remapping never grants a teammate's driving actions.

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

In **Settings → Mobile**, choose a steering style and adjust **Edge spacing** first. The status below the preview shows the platform, whether race touch is active, the number of pads, the logical canvas size and its safe margins. The canvas is measured in game layout units. The left and right margins match so a screen cutout stays clear in either landscape direction.

| Steering style | Try this |
| --- | --- |
| Buttons | Hold an arrow to turn. Slide between brake and gas. |
| 360° joystick | Push up and right to accelerate into a right turn. Pull down to brake or reverse. |
| Steering wheel | Rotate the rim or drag across the center. Lift to straighten. |
| Slide | Drag sideways. Distance from center sets steering strength. |
| Gyro | Lower one edge of the phone to turn. Use the slider for a quick override or if motion access is unavailable. |

**Edit & try controls** opens a separate layout for each steering style. Drag a control into either thumb area, step it with the arrows or resize it from 70% to 140%. **Swap sides** moves both groups and keeps the steering arrows in reading order. If the dashboard leaves less room on one side, the editor tries to fit the controls and tells you if it shrank any. A layout that will not fit leaves your previous arrangement in place.

**Undo** and **Redo** keep 32 edits during this visit. A drag counts once. **Reset control** restores the selected button when its original space is free. **Reset layout** starts this steering style over. Both resets can be undone.

![The touch trial showing full gas, partial steering, manual second gear and a held drift](media/touch-trial-v08.png)

Choose **Try controls** to check the draft before saving. Hold gas, turn and press Drift together. In Manual, swipe up or down while holding gas to shift, returning your thumb between shifts. The model responds to the same touch inputs as a race. You can also tap Horn and Recover for visual feedback. No lap starts and no input goes to a room. Gyro centering in this test expires when you leave it.

Use **Back to edit** to adjust the layout. **Save** keeps it and **Cancel** discards changes. The trial works even when race touch is off. If the buttons disappear in a race, set **Touch controls** to **On**, or use **Auto** on a detected touchscreen. Shared crews see only the controls for their current role, plus shared actions such as the horn.

## Verification

The automated checks cover [controller bindings, calibration, focus changes and local seats](../tests/gamepad.gd), [layout history, live trials and dashboard clearance](../tests/touch_editor.gd), [multi-touch and tilt](../tests/touch.gd), [Web motion](../tests/web_motion.mjs) and [save validation](../tests/archive.gd). Real-device checks should include trigger travel and vibration on the target controller, both landscape orientations on a phone, a blocked motion permission and a disconnect during a race.
