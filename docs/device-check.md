# Check on a real iPhone

The iOS Simulator has no Bluetooth, and a simulated speaker proves nothing about a radio. So Bluetooth counts as working only when a person has gone through this list with an iPhone and a Mac.

| | |
| --- | --- |
| Date | not done yet |
| iPhone | |
| Mac | |
| Commit | |

## Before

1. On the Mac: `make speaker`, then open `build/DerivedData/Build/Products/Debug/Roomfader Speaker.app` and allow Bluetooth.
2. On the iPhone: install the app `Roomfader` from Xcode, open it and allow Bluetooth when it asks.
3. Put the Mac at a volume that is comfortable. The speaker starts at 30 percent.

## Checks

Write `passed`, or what happened instead.

| # | Do | Must happen | Result |
| --- | --- | --- | --- |
| 1 | **Find.** Tap "Find speakers". | The Mac appears above "Simulated speaker" within a few seconds, with the same name as in the window of the Mac. | |
| 2 | **Connect.** Tap the Mac. | "Connected" within 8 seconds. Volume, battery and bands are those of the Mac. The Mac says "1 phone connected". | |
| 3 | **Each control.** On the iPhone: play, volume, each of the five bands, each preset, pause. | The Mac shows the same values, and the sound follows. | |
| 4 | **A fast drag.** Drag the volume quickly up and down for ten seconds, then let go. | The slider never jumps back. In the end, iPhone and Mac show the same number. | |
| 5 | **A change on the Mac.** Let the finger rest on the volume of the iPhone. Turn the volume down on the Mac. Move the finger a little. | The iPhone goes to the value of the Mac and stays there. It gets no louder. | |
| 6 | **Walk away and back.** While you drag, walk away until the link ends. Come back within 20 seconds. | The controls are locked, and the app says which try it is. Then "Connected" by itself, with the values of the Mac. Nothing is sent by itself. | |
| 7 | **Quit the Mac app** during music. Open it again, then tap "Try again". | The music fades out without a click. The iPhone tries five times and then says "Can't reach". "Try again" connects. | |
| 8 | **Bluetooth off and on**, first on the iPhone in Settings, then on the Mac. | Each side says that Bluetooth is off. When it is on again, both go on by themselves or offer the next step. | |
| 9 | **A second phone.** Connect another iPhone, and change the volume on one of them. | The Mac says "2 phones connected". The other iPhone shows the new volume at once. | |
| 10 | **200 timed commands**, see below. | The file is in `docs/results/`, whatever the numbers are. | |

## The timed commands

The app measures from the write of a command to the state that names its number. It sends the next command when the answer is there. The iPhone lies one metre from the Mac, and nobody touches it.

```bash
xcrun devicectl device process launch --terminate-existing --device <id> <bundle id> -- -timeCommands 200
# Tap "Find speakers" and the Mac, and wait for about half a minute.
xcrun devicectl device copy from --device <id> --domain-type appDataContainer \
  --domain-identifier <bundle id> --source Documents/command-times.txt --destination docs/results/command-times.txt
```

`xcrun devicectl list devices` shows the id.

## Look at these too

No test can answer them. Write down what happens, also when it is fine.

- Does the first list already have the right name, or does it say "Speaker" for a moment?
- What does a name longer than ten bytes look like?
- After stopping and starting the Mac app quickly, is the number of phones right?
- Is a speaker still in the list after its app was closed?
- After quitting and opening the Mac app, does the first drag on the iPhone work at once?
- VoiceOver on the iPhone: does it say a change of the screen, the names and the values, and do swipes move a slider?
- Do the numbers on the iPhone and on the Mac agree for the volume, each band and the battery?
- Is the filled part of each slider of the Mac green, and do its keys and VoiceOver work?
