# Check on a real iPhone

The iOS Simulator has no Bluetooth, and a simulated speaker proves nothing about a radio. So Bluetooth counts as working only when a person has gone through this list with an iPhone and a Mac, and each check has passed.

| | |
| --- | --- |
| Date | 2026-12-30, all but check 9 |
| iPhone | iPhone 11, iOS 27.3.1 |
| Mac | Mac mini (M1), macOS 26.6.2 |
| Commit | the merge of S09, 2026-12-30, debug build |

## Before

**The Mac**

This needs Xcode and XcodeGen (`xcodegen --version`). Each command below starts in the folder of the project.

1. `make speaker`.
2. Open `build/DerivedData/Build/Products/Debug/Roomfader Speaker.app`, and allow Bluetooth when it asks.
3. Choose a volume of the Mac that is comfortable. The speaker starts at 30 percent.

**The iPhone, only the first time**

1. In Xcode, under Settings, Accounts: sign in with an Apple account. A free one is enough.
2. `(cd Apps/Phone && xcodegen generate)`, then open `Apps/Phone/Roomfader.xcodeproj`.
3. Choose the project, the target `Roomfader`, "Signing & Capabilities", and your team. Xcode writes the id of the team into the project: `grep -m 1 DEVELOPMENT_TEAM Apps/Phone/Roomfader.xcodeproj/project.pbxproj` shows it. A red error about the identifier is normal until step 5.
4. Write a file `Apps/Phone/Local.xcconfig` with this id and a prefix of your own. Git ignores it.

   ```text
   DEVELOPMENT_TEAM = ABCDE12345
   BUNDLE_ID_PREFIX = com.yourname
   ```

5. Close the project, `(cd Apps/Phone && xcodegen generate)` again, and open it. Now each new project has your team.
6. Connect the iPhone with a cable, unlock it and trust the Mac.
7. On the iPhone, under Settings, Privacy & Security: turn on Developer Mode. The iPhone starts again.
8. In Xcode, choose the iPhone and press Run. If the iPhone refuses to open the app, trust your account there under Settings, General, VPN & Device Management.
9. Press Stop in Xcode, and unplug the cable. From now on, open the app by its icon.

With a free account, the app stops opening after seven days. Then connect the cable and press Run again.

**The iPhone, each time**

- Under Settings, Display & Brightness, Auto-Lock: choose Never, and change it back after the check. In Low Power Mode it stays at 30 seconds, so turn that off. The app doesn't work in the background, so a locked screen ends the link.

## Checks

Write `passed`, or what happened instead. Write `not done` if you left one out.

| # | Do | Must happen | Result |
| --- | --- | --- | --- |
| 1 | **Find.** Tap "Find speakers". Allow Bluetooth when the iPhone asks. | The Mac appears above "Simulated speaker" within a few seconds, with the same name as in the window of the Mac. | passed |
| 2 | **Connect.** Tap the Mac, and not the simulated speaker. | "Connected" within 8 seconds. Volume, battery and bands are those of the Mac. The Mac says "1 phone connected". | passed |
| 3 | **Each control.** On the iPhone: play, volume, each of the five bands, each preset, pause. | The Mac shows the same values, and the sound follows. | passed |
| 4 | **A fast drag.** Drag the volume quickly up and down for ten seconds, then let go. | The slider never jumps back. In the end, iPhone and Mac show the same number. | passed |
| 5a | **A change on the Mac.** Let the finger rest on the volume of the iPhone. Turn the volume down on the Mac. Move the finger a little. | The iPhone goes to the value of the Mac and stays there. It gets no louder. | passed |
| 5b | **The same the other way round.** Hold the volume on the Mac with the mouse at about 80 for a few seconds. Set 10 on the iPhone. Move the mouse on, then let go. | The knob on the Mac goes to 10 and stays there. It gets no louder. | passed, with about 23 instead of 10 |
| 6 | **Walk away and back.** While you drag, walk away until the controls are locked. Somebody reads the volume on the Mac now. Come back within 20 seconds. | The app says which try it is. Then "Connected" by itself. The volume on the Mac is still the one that was read. | passed. The Mac had the phone back after 7 seconds, and its volume stayed at 12 |
| 7 | **Quit the Mac app** during music. Wait until the iPhone says "Can’t reach", up to a minute. Open the Mac app again, then tap "Try again". | The music fades out without a click. The iPhone counts five tries. "Try again" connects. | passed. The Mac app was closed for 68 seconds |
| 8a | **Bluetooth off on the iPhone**, in Settings and not in Control Center. Go back to Roomfader and look. Then the same with on. | The iPhone says "Bluetooth is off". After that it connects by itself. | passed |
| 8b | **Bluetooth off on the Mac.** On again within 20 seconds. A wireless mouse or keyboard stops working too, so have another way to turn it on. | The Mac says "Bluetooth is off". The iPhone says "Reconnecting", and then connects by itself. | passed. Bluetooth was off for 12 seconds, switched by a script. The iPhone was back 2 seconds after that |
| 9 | **A second phone.** Install the app on another iPhone, connect it too, and change the volume on one of them. | The Mac says "2 phones connected". The other iPhone shows the new volume at once. | not done, there was no second iPhone |
| 10 | **200 timed commands**, see below. | The first line of the file says "Speaker over Bluetooth: 200 of 200 commands answered". The numbers count as they are. | passed: 200 of 200, median 79.7 ms, see [the file](results/command-times-1.txt) |

## The timed commands

The app measures from the write of a command to the state that names its number. It sends the next command when the answer is there. The volume goes to 20 percent for this. The iPhone lies one metre from the Mac, and nobody touches it.

Unlock the iPhone, and connect the cable again or use the same Wi-Fi as the Mac. `xcrun devicectl list devices` shows the id of the iPhone. The name of the app is your prefix with `.roomfader` behind it, for example `com.yourname.roomfader`.

```bash
xcrun devicectl device process launch --console --terminate-existing \
  --device <id> <name of the app> -- -timeCommands 200
```

1. The Terminal says "Will time 200 commands on the next connection". If it doesn't, the measurement is not on. Then try the command without the `--` in front of `-timeCommands`.
2. On the iPhone, tap "Find speakers" and the Mac.
3. Wait until the Terminal shows the numbers, then press Control-C.
4. Fetch the file. It stays in the project, whatever the numbers are.

```bash
mkdir -p docs/results
xcrun devicectl device copy from --device <id> \
  --domain-type appDataContainer --domain-identifier <name of the app> \
  --source Documents/command-times.txt --destination docs/results/command-times-1.txt
```

If the link ends in between, the measurement is over, and the file says how many commands were answered. Keep that file too, and measure again. The next file is `command-times-2.txt`, because the app writes over its own.

## Look at these too

No test can answer them. Write down what happens, also when it is fine.

- Does the first list already have the right name, or does it say "Speaker" for a moment?
- The Mac app shortens its name to ten bytes. Can you still tell which speaker it is?
- After stopping and starting the Mac app quickly, is the number of phones right?
- Is a speaker still in the list after its app was closed?
- After quitting and opening the Mac app, does the first drag on the iPhone work at once?
- VoiceOver on the iPhone: does it say a change of the screen, the names and the values, and do swipes move a slider?
- VoiceOver on the Mac, at the volume: does it say "Volume", "30 percent" and that it is a slider? And the new value after each step?
- Do the numbers on the iPhone and on the Mac agree for the volume, each band and the battery?
- Is the filled part of each slider of the Mac green, and do its keys work?
- Close the window of the Mac app during music. Does the music fade out without a click?
