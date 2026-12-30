# Roomfader

An iPhone app that controls a speaker over Bluetooth, and a Mac app that is the speaker. The Mac plays real sound, so moving the bass on the phone changes what you hear.

**It works over Bluetooth between a real iPhone 11 and a Mac.** All but one of the checks in [the list](docs/device-check.md) passed on 2026-12-30. Two phones at the same time were not tried yet.

<img src="docs/pictures/video.gif" width="560" alt="Moving picture: the iPhone finds the Mac, connects, and changes volume and sound; both windows show the same values">

The screen of a real iPhone 11 next to the window of the Mac, connected over Bluetooth, 42 seconds without sound. [Download the video with sound](https://github.com/tommyonew/roomfader/raw/main/docs/video/roomfader.mp4), which was only shortened and made louder.

| iPhone | Mac |
| --- | --- |
| <img src="docs/pictures/phone.png" width="260" alt="The iPhone app with volume, five presets and five bands, connected to the simulated speaker"> | <img src="docs/pictures/mac.png" width="260" alt="The Mac app with the same controls, one phone connected, the music plays"> |
| In the iOS Simulator, with the simulated speaker | With a real iPhone 11 connected over Bluetooth |

[More screenshots](docs/screenshots.md) · [Test and build results](docs/results/tests.md)

- The phone finds the speakers nearby, connects to one and shows its real state: volume, five equalizer bands, playing or paused, battery.
- A control moves at once under the finger and doesn't jump back while the speaker catches up.
- A change made on the Mac appears on the phone.
- When the link drops, the phone connects again by itself. It shows what the speaker says then, and sends nothing old.
- Without a speaker, the phone app offers a simulated one. It is called "Simulated speaker" on the screen, and it is not Bluetooth.

It is a personal project. It copies no brand or product.

## What is proven, and what is not

| | |
| --- | --- |
| Logic, sound and the Mac window | [329 package tests](docs/results/tests.md), without a radio or a loudspeaker |
| Phone app | [24 unit tests and 6 interface tests](docs/results/tests.md) in the iOS Simulator, with Apple's accessibility audit in light, dark and the largest text size |
| Bluetooth on a real iPhone | [Checked by hand](docs/device-check.md): finding, connecting, each control, a fast drag, changes from both sides, walking away and back, quitting the Mac app, Bluetooth off and on. **Not checked yet:** a second phone |
| Time from a command to its answer | [200 of 200 commands answered](docs/results/command-times-1.txt), one after the other: median 80 ms, the slowest 5 percent from 119 ms, the slowest 210 ms |

What it doesn't do:

- **No pairing.** Any device nearby that speaks Bluetooth LE can connect to the speaker and change its sound.
- No music from the phone. The Mac makes its own loop.
- No work in the background, no stereo pair, no firmware updates.
- The battery of the speaker is a pretend one.

## Run it

You need a Mac with Xcode 26 or later (it was built with 27.3, older ones were not tried) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). There are no other packages.

```bash
make test      # package tests, no simulator
make app       # the phone app and its tests in the simulator "iPhone 17"
make speaker   # builds the Mac app and doesn't start it
```

**The speaker:** after `make speaker`, open `build/DerivedData/Build/Products/Debug/Roomfader Speaker.app` and allow Bluetooth.

**The phone, in the simulator:** after `make app`, open `Apps/Phone/Roomfader.xcodeproj`, choose the simulator "iPhone 17" and run it. The simulator has no Bluetooth, so it offers only the simulated speaker.

**The phone, on an iPhone:** it needs your team and a prefix of your own in `Apps/Phone/Local.xcconfig`. [The check on a real iPhone](docs/device-check.md) begins with each step for that. A free Apple account is enough.

## How it works

```mermaid
graph TD
    Phone[Apps/Phone] --> RemoteFeature
    Phone --> SpeakerBluetooth
    Phone --> SpeakerSimulator
    Mac[Apps/Speaker] --> SpeakerFeature
    RemoteFeature --> SpeakerClient
    RemoteFeature --> SpeakerViews
    SpeakerFeature --> SpeakerViews
    SpeakerFeature --> SpeakerClient
    SpeakerFeature --> SpeakerHost
    SpeakerFeature --> SpeakerAudio
    SpeakerFeature --> SpeakerBluetooth
    SpeakerSimulator --> SpeakerClient
    SpeakerSimulator --> SpeakerHost
    SpeakerBluetooth --> SpeakerClient
    SpeakerBluetooth --> SpeakerHost
    SpeakerViews --> SpeakerProtocol
    SpeakerClient --> SpeakerProtocol
    SpeakerHost --> SpeakerProtocol
    SpeakerAudio --> SpeakerProtocol
```

Only `SpeakerBluetooth` knows CoreBluetooth. Everything else runs and is tested without a radio.

**The speaker owns the state.** The phone shows the last state that it received, with its own unanswered commands on top. Each state names the last command that it already contains. So an older state that arrives late can't pull the slider back.

**A slider never floods the link.** One write is under way at a time, and of the commands that wait, only the newest for each control is kept.

**Nothing old comes back.** When the link drops, unanswered commands are thrown away. A volume from a minute ago can't return as a suddenly loud speaker.

**Bytes are never trusted.** Every frame fits in 20 bytes, and one with a wrong length, version, code or value is refused and changes nothing.

| | Bytes |
| --- | --- |
| Command 9: volume 70 | `01 09 01 46` |
| Command 9: treble -3 dB | `01 09 02 04 FA` |
| State: contains command 7, playing, volume 45, battery 88, bass 1 dB, treble -1 dB | `01 07 01 2D 58 02 00 00 00 FE` |

**The sound is made by code:** drums, bass and chords in a loop, through five peak filters at 80, 250, 1,000, 3,500 and 10,000 Hz. The tests let the engine write into memory and measure the result.

Swift 6 with strict concurrency, SwiftUI, CoreBluetooth and AVAudioEngine. iOS 18 and macOS 15 or later.

## How it was built

With Claude Code, in small slices. The code of the apps started with failing tests. Then an agent that had not written it reviewed it. For most slices, errors were planted on purpose to see whether the tests notice them.
