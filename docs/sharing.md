# Race a friend’s ghost

You can race a saved run even when your friend is offline. Both players
should use the same version of Slimmy Drift.

## Try the trailer lap

[Download Nia’s Aurora Fjord ghost (128 KB)](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.5.0/Nia-Aurora-Fjord-v0.5.0.sdr).
In v0.5.0, open **Replays → Import → Choose .sdr file** and select the
download. Choose **Ghost race → Nia**, pick your car and press **Race
ghost**. A card under the camera controls shows the target time throughout
the lap. The recording is a complete run in the Nassin GRT with scripted
inputs. There are five jumps, no modifiers and no recoveries.

[![An orange coupe races Nia’s green ghost across the first gap. The target is 4:16.267.](media/nia-v05.jpg)](media/nia-v05.jpg)

## Save and share a race

1. On the results screen, choose **Save replay**.
2. From the main menu, open **Replays** and select the circuit. The list
   shows when you saved or imported each recording in UTC.
3. Choose **Export → Save .sdr file**. Send the file to your friend using
   your preferred messenger or file sharing app.
4. Your friend opens **Replays → Import → Choose .sdr file** and selects
   the file. It appears in their own library. Importing the same recording
   twice selects the existing copy.

**Check the names before sharing.** Recordings include drivers’ display
names, cars, outfits, horn events, race action and recording time. The
game keeps the library on your device and never posts replays to a room
or a public feed. Room codes, messages and session credentials stay out
of the recording.

## Watch or challenge

**Watch replay** opens the race player. **Ghost race** lets you pick
a finisher, see their time and choose your own car. Select **Race ghost**
to start. Your opponent follows their recorded line. They cannot knock
you off course. Starting uses the selected car in your garage too.

Ghost races need a recording that starts within 0.2 seconds of the
green light and includes a finisher. Late spectator recordings, races
without finishers, **Sudden Death** and **Random Garage** are watch-only.

## Transfer options

| Platform | How to share |
| --- | --- |
| Windows, macOS and Linux | Choose a file in the save or open dialog. |
| Android | Choose a document or location in the system picker where supported. |
| Web | Allow the browser download and select the saved file on import. Export before leaving a private browsing session. |
| iOS or a device without a file picker | Use **Copy replay code** and **Paste replay code** where available. |

Replay codes contain the entire recording as plain text. They can be
longer than a chat app’s message limit. Use a text document that preserves
the full code if necessary. On the receiving device, copy all the text,
including `SLIMMY-REPLAY:`, then choose **Replays → Import → Paste replay code**.
The game reads or writes the clipboard only when you press the corresponding
button. Browser clipboard access may require HTTPS and permission.

## Storage and troubleshooting

- The library holds **24 replays or 96 MiB**, whichever fills first. Each
  recording can be up to 8 MiB. The game never removes an older replay
  to make room.
- To free space, export anything you want to keep. Select **Delete**,
  then **Delete forever**. **Keep replay** cancels. Deletion affects the
  selected local copy only.
- A damaged file or a changed circuit or car catalog can make a replay
  unreadable. Check that both players use the same release and ask for
  a fresh export. Only import files from people you trust.

See [the replay format](replays.md) for details on validation and playback.
[Godot’s file picker](https://docs.godotengine.org/en/stable/classes/class_filedialog.html)
and [browser bridge](https://docs.godotengine.org/en/stable/classes/class_javascriptbridge.html)
handle the transfer on supported platforms.
