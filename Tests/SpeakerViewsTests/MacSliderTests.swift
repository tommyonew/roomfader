import AppKit
import Testing
@testable import SpeakerViews

/// The rules of a drag are those of the phone, whose slider is tested in Apps/Phone/Tests.
@MainActor @Suite struct MacSliderTests {
    private final class Sent { var values: [Double] = [] }

    private let slider = MouseSlider()
    private let sent = Sent()

    /// What the speaker has now. The volume knows whole percents, and a band knows half decibels.
    private func show(_ position: Double, grain: Double = 1) {
        slider.show(Fader(
            name: "Volume", spoken: "\(position) percent", position: position, range: 0...100, step: 5, grain: grain
        ) { [sent] in sent.values.append($0) })
    }

    /// What AppKit does when the mouse moves the knob, and also when the button comes up.
    private func moveKnob(to value: Double) {
        slider.doubleValue = value
        slider.send()
    }

    @Test func theKnobFollowsTheSpeakerWhileNobodyTouchesIt() {
        show(30)
        #expect(slider.doubleValue == 30)
        show(80)
        #expect(slider.doubleValue == 80)
        #expect(sent.values == [])
    }

    /// The speaker rounds, and that must not end the drag or move the knob away from the mouse.
    @Test(arguments: [(1, [41, 61, 100]), (0.5, [41.5, 60.5, 99.5])] as [(Double, [Double])])
    func aDragSendsWhatTheSpeakerCanHave(grain: Double, expected: [Double]) {
        show(30, grain: grain)
        slider.hold {
            for (mouse, value) in zip([41.4, 60.6, 99.6], expected) {
                moveKnob(to: mouse)
                show(value, grain: grain)
                #expect(slider.doubleValue == mouse)
            }
        }
        #expect(sent.values == expected)
        #expect(slider.doubleValue == expected.last)
    }

    /// A phone turns the speaker down while the mouse rests on the loud value.
    @Test func aDragIsOverWhenSomebodyElseChangesTheValue() {
        show(30)
        slider.hold {
            moveKnob(to: 80.2)
            show(80)
            show(10)
            #expect(slider.doubleValue == 10)
            moveKnob(to: 81)
            #expect(slider.doubleValue == 10)
            moveKnob(to: 82)
        }
        #expect(sent.values == [80])
        #expect(slider.doubleValue == 10)
        slider.hold { moveKnob(to: 12) }
        #expect(sent.values == [80, 12])
    }

    @Test func aMouseThatOnlyRestsLosesTheKnobToo() {
        show(60)
        slider.hold {
            show(10)
            moveKnob(to: 61)
        }
        #expect(sent.values == [])
        #expect(slider.doubleValue == 10)
    }

    /// The window is drawn a moment after the change. A button that comes up in between must not send the value again.
    @Test func aValueIsNotSentTwiceInOneDrag() {
        show(30)
        slider.hold {
            moveKnob(to: 80.2)
            moveKnob(to: 80.2)
        }
        #expect(sent.values == [80])
        #expect(slider.doubleValue == 80)
    }

    /// Two quick keys, before the window is drawn again: up and back down.
    @Test func eachKeyIsSentWithoutADrag() {
        show(30)
        moveKnob(to: 35)
        moveKnob(to: 30)
        #expect(sent.values == [35, 30])
    }

    @Test func aKeyIsSentAfterADragToo() {
        show(30)
        slider.hold { moveKnob(to: 40) }
        show(40)
        moveKnob(to: 45)
        #expect(sent.values == [40, 45])
    }

    @Test func voiceOverMovesInStepsAndStopsAtTheEnd() {
        show(93)
        #expect(slider.cell?.accessibilityPerformIncrement() == true)
        #expect(slider.cell?.accessibilityPerformIncrement() == true)
        #expect(slider.cell?.accessibilityPerformIncrement() == false)
        #expect(slider.cell?.accessibilityPerformDecrement() == true)
        #expect(sent.values == [98, 100, 95])
    }

    @Test func aLockedSliderDoesNotMove() {
        show(30)
        slider.isEnabled = false
        #expect(slider.cell?.accessibilityPerformIncrement() == false)
        #expect(sent.values == [])
        #expect(slider.doubleValue == 30)
    }

    @Test func voiceOverHearsTheNameAndTheValue() {
        show(30)
        #expect(slider.cell?.accessibilityLabel() == "Volume")
        #expect(slider.cell?.accessibilityValueDescription() == "30.0 percent")
    }
}
