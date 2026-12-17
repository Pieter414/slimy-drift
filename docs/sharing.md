# Race a friend’s ghost

Race a friend even when they're offline. Save a run, send the replay and
see who can beat the time. Use matching versions of Slimmy Drift for new
recordings.

## Try the trailer lap

Can you outrun an office chair on an icy Alpine pass? Pick either
**recorded autopilot run** below. Each driver completed one lap with
five jumps, no modifiers and zero recoveries. Nia's file is the original
v0.5.0 recording. Both laps are included in the v0.10.0 release.

| **Bean on Swiss Cheese** | **Nia on Aurora Fjord** |
| :---: | :---: |
| [![Bean's ghost on the alpine route](media/bean-v06.jpg)](media/bean-v06.jpg) | [![Nia’s ghost crosses the first gap](media/nia-v05.jpg)](media/nia-v05.jpg) |
| Chairman GT · **4:18.698** | Nassin GRT · **4:16.267** |
| [Download Bean’s ghost (130 KB)](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.10.0/Bean-Swiss-Cheese-v0.10.0.sdr) | [Download Nia’s ghost (128 KB)](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.10.0/Nia-Aurora-Fjord-v0.10.0.sdr) |

1. From home, choose **Studio → Replays → Import**. In an empty library,
   **Import replay** opens the same panel.
2. Press **Choose .sdr file** and open the download. If your device has
   no file picker, use a [replay code](#transfer-options) from a friend.
3. On the selected recording, press **Ghost race**. Use the **Ghost**
   arrows to pick a finisher, then preview a model under **Your car**.
4. Press **Race ghost**. A card under the camera controls shows the target
   time throughout the lap. Try the two narrow shortcuts on Swiss Cheese.
   The ghost can’t knock you off the bridge.

## Rescue the night bus

[Download Sari’s race at Pasar Malam (1.67 MB)](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.10.0/Sari-Pasar-Malam-v0.10.0.sdr).
This five-car race uses the built-in drivers, seven jumps and no extra
rules. Sari’s **Truk Oleng** finished in **4:27.000** without a recovery.
All five drivers finished, so any of them can be your ghost.

1. Import the file as above and choose **Watch replay**. Press **Studio**
   in the player to pause, then drag the timeline to the start.
2. Open [**Hits → Hit ›**](replays.md#inspect-a-hit). The camera picks
   up **Pudding** in the Tranz Jakarto at **0:14.100**. Choose **Compare**
   to watch another driver at the same instant.
3. Choose **Hits → What If?**. You take the wheel at **0:09.100**, five
   seconds earlier. See if you can save the bus without changing the
   original race. Choose **Retry** for another attempt.

| **Find the first hit** | **Take the wheel five seconds earlier** |
| :---: | :---: |
| ![Replay Studio pauses at Pudding’s front left impact](media/night-bus-v08.jpg) | ![The bus, a cargo truck and a fridge approach the bend in What If mode](media/night-bus-try-v08.jpg) |

## Save and share a race

1. On the results screen, choose **Save replay**.
2. From home, open **Studio → Replays**. Find the circuit thumbnail and
   the UTC time you saved or imported it. Check the event, lap count,
   duration and number of cars to pick the right recording.
3. Choose **Export → Save .sdr file**. Send the file to your friend using
   your preferred messenger or file sharing app.
4. Your friend opens **Studio → Replays → Import → Choose .sdr file**
   and selects the file. It appears in their own library. Importing the
   same recording twice selects the existing copy.

**Check the names before sharing.** Recordings include display names,
cars, outfits, horn events, race action and recording time. On a custom
circuit, the replay includes its [Workshop code](circuits.md#track-workshop).
Your friend can play the recording without importing the track separately.
The library stays on your device. Voice, crew calls, licenses, room codes
and session credentials stay out of the recording.

## Watch or challenge

**Watch replay** opens the [race player](replays.md#watch-a-race).
**Ghost race** lets you see a finisher’s car and time alongside your own
3D preview. **Race ghost** starts the challenge and selects that car in
your garage too. **Cancel** keeps your previous garage selection.

Ghost races need a recording that starts within 0.2 seconds of the
green light and includes a finisher. Late spectator recordings, races
without finishers, **Sudden Death** and **Random Garage** are watch-only.
Use [Replay Studio](replays.md#replay-studio) for photos, highlight cards,
camera paths and stereo desktop AVI clips. Share the original replay to
let a friend change the view or drive a What If? take.
Watch **Highlights** on the results screen for the biggest hit or jump,
a tumble off the road or a photo finish. [See the replay controls](play.md#save-and-share-a-replay).

## Transfer options

| Platform | How to share |
| --- | --- |
| Windows, macOS and Linux | Choose a file in the save or open dialog. |
| Android | Choose a document or location in the system picker where supported. |
| Web | Allow the browser download and select the saved file on import. Export before leaving a private browsing session. |
| iOS or a device without a file picker | Use **Copy replay code** and **Paste replay code** where available. |

Select the recording and choose **Export → Copy replay code**. The code
contains the entire recording as plain text. It can be longer than a chat
app’s message limit, so use a text document if needed. On the receiving
device, copy all the text, including `SLIMMY-REPLAY:`, then choose
**Studio → Replays → Import → Paste replay code**.
The game reads or writes the clipboard only when you press the corresponding
button. Browser clipboard access may require HTTPS and permission.

## Storage and troubleshooting

- The library holds **24 replays or 96 MiB**, whichever fills first. Each
  recording can be up to 16 MiB. The game never removes an older replay
  to make room.
- To free space, export anything you want to keep. Select **Delete**,
  then **Delete forever**. **Keep replay** cancels. Deletion affects the
  selected local copy only.
- A damaged file or a changed circuit or car catalog can make a replay
  unreadable. Check that both players use the same release and ask for
  a fresh export. Only import files from people you trust.
- v0.10.0 can play earlier recordings from their original circuits. New
  exports use SDR4, even when you export a classic lap. Keep the
  original file if you also play on an older version.
- Profile backups and replays travel separately. To bring your garage,
  times and settings to another device, [move your save](play.md#move-your-save).

See [the replay format](replays.md) for details on validation and playback.
[Godot’s file picker](https://docs.godotengine.org/en/stable/classes/class_filedialog.html)
and [browser bridge](https://docs.godotengine.org/en/stable/classes/class_javascriptbridge.html)
handle the transfer on supported platforms.
