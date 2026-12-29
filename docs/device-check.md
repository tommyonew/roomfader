# Check on a real iPhone

The iOS Simulator has no Bluetooth, and a simulated speaker proves nothing about a radio. So Bluetooth counts as working only when a person has gone through this list with an iPhone and a Mac, and each check has passed.

| | |
| --- | --- |
| Date | not done yet |
| iPhone | |
| Mac | |
| Commit | |

## Before

**The Mac**

1. In the folder of the project: `make speaker`.
2. Open `build/DerivedData/Build/Products/Debug/Roomfader Speaker.app`, and allow Bluetooth when it asks.
3. Choose a volume of the Mac that is comfortable. The speaker starts at 30 percent.

**The iPhone, only the first time**

1. In Xcode, under Settings, Accounts: sign in with an Apple account. A free one is enough.
2. Write a file `Apps/Phone/Local.xcconfig` with your team and a prefix of your own. Git ignores it.

   ```text
   DEVELOPMENT_TEAM = ABCDE12345
   BUNDLE_ID_PREFIX = com.yourname
   ```

3. `cd Apps/Phone && xcodegen generate`, then open `Roomfader.xcodeproj`.
4. Connect the iPhone with a cable, unlock it and trust the Mac.
5. On the iPhone, under Settings, Privacy & Security: turn on Developer Mode. The iPhone starts again.
6. In Xcode, choose the iPhone and press Run. If the iPhone refuses to open the app, trust your account there under Settings, General, VPN & Device Management.

With a free account, the app stops opening after seven days. Then press Run again.

**The iPhone, each time**

- Under Settings, Display & Brightness, Auto-Lock: choose Never, and change it back after the check. The app doesn't work in the background, so a locked screen ends the link.

## Checks

Write `passed`, or what happened instead. Write `not done` if you left one out.

| # | Do | Must happen | Result |
| --- | --- | --- | --- |
| 1 | **Find.** Tap "Find speakers". Allow Bluetooth when the iPhone asks. | The Mac appears above "Simulated speaker" within a few seconds, with the same name as in the window of the Mac. | |
| 2 | **Connect.** Tap the Mac, and not the simulated speaker. | "Connected" within 8 seconds. Volume, battery and bands are those of the Mac. The Mac says "1 phone connected". | |
| 3 | **Each control.** On the iPhone: play, volume, each of the five bands, each preset, pause. | The Mac shows the same values, and the sound follows. | |
| 4 | **A fast drag.** Drag the volume quickly up and down for ten seconds, then let go. | The slider never jumps back. In the end, iPhone and Mac show the same number. | |
| 5 | **A change on the Mac.** Let the finger rest on the volume of the iPhone. Turn the volume down on the Mac. Move the finger a little. | The iPhone goes to the value of the Mac and stays there. It gets no louder. | |
| 6 | **Walk away and back.** While you drag, walk away until the controls are locked. Somebody reads the volume on the Mac now. Come back within 20 seconds. | The app says which try it is. Then "Connected" by itself. The volume on the Mac is still the one that was read. | |
| 7 | **Quit the Mac app** during music. Wait until the iPhone says "Can’t reach", up to a minute. Open the Mac app again, then tap "Try again". | The music fades out without a click. The iPhone counts five tries. "Try again" connects. | |
| 8a | **Bluetooth off on the iPhone**, in Settings and not in Control Center. Then on again. | The iPhone says "Bluetooth is off". After that it connects by itself. | |
| 8b | **Bluetooth off on the Mac.** On again within 20 seconds. | The Mac says "Bluetooth is off". The iPhone says "Reconnecting", and then connects by itself. | |
| 9 | **A second phone.** Connect another iPhone, and change the volume on one of them. | The Mac says "2 phones connected". The other iPhone shows the new volume at once. | |
| 10 | **200 timed commands**, see below. | The first line of the file says "Speaker over Bluetooth: 200 of 200 commands answered". The numbers count as they are. | |

## The timed commands

The app measures from the write of a command to the state that names its number. It sends the next command when the answer is there. The volume goes to 20 percent for this. The iPhone lies one metre from the Mac, and nobody touches it.

`xcrun devicectl list devices` shows the id of the iPhone. The name of the app is your prefix with `.roomfader` behind it, for example `com.yourname.roomfader`.

```bash
xcrun devicectl device process launch --console --terminate-existing \
  --device <id> <name of the app> -- -timeCommands 200
```

1. The Terminal says "Will time 200 commands on the next connection". If it doesn't, the measurement is not on.
2. On the iPhone, tap "Find speakers" and the Mac.
3. Wait until the Terminal shows the numbers, then press Control-C.
4. Fetch the file. It stays in the project, whatever the numbers are.

```bash
mkdir -p docs/results
xcrun devicectl device copy from --device <id> \
  --domain-type appDataContainer --domain-identifier <name of the app> \
  --source Documents/command-times.txt --destination docs/results/command-times.txt
```

If the link ends in between, the measurement is over, and the file says how many commands were answered. Keep that file too, and measure again.

## Look at these too

No test can answer them. Write down what happens, also when it is fine.

- Does the first list already have the right name, or does it say "Speaker" for a moment?
- The Mac app shortens its name to ten bytes. Can you still tell which speaker it is?
- After stopping and starting the Mac app quickly, is the number of phones right?
- Is a speaker still in the list after its app was closed?
- After quitting and opening the Mac app, does the first drag on the iPhone work at once?
- VoiceOver on the iPhone: does it say a change of the screen, the names and the values, and do swipes move a slider?
- VoiceOver on the Mac: does it say the new value after each step?
- Do the numbers on the iPhone and on the Mac agree for the volume, each band and the battery?
- Is the filled part of each slider of the Mac green, and do its keys work?
