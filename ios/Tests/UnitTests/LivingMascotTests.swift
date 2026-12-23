import Foundation
import Testing
import UIKit

@testable import ATROX

struct LivingMascotTests {
    /// Every layer the rig names is in the app; a missing one would leave a mascot without a face.
    @Test func everyPoseHasItsPictures() {
        for pose in MascotPose.allCases {
            let rig = MascotRig.all[pose]
            #expect(rig != nil, "\(pose)")
            #expect(UIImage(named: pose.assetName) != nil, "\(pose)")
            for name in [rig?.body].compactMap({ $0 }) + (rig?.parts.values.map(\.image) ?? []) {
                #expect(UIImage(named: name) != nil, "\(name)")
            }
        }
    }

    @Test func theClockStaysInItsBounds() {
        var blinked = false, looked = false
        for step in 0..<3_000 {
            let time = Double(step) / 30
            let blink = MascotClock.blink(time), gaze = MascotClock.gaze(time)
            #expect((0...1).contains(blink))
            #expect(abs(gaze.x) <= 1 && abs(gaze.y) <= 1)
            #expect((0...1).contains(MascotClock.window(time, period: 3, from: 0.5, length: 1)))
            blinked = blinked || blink > 0.9
            looked = looked || abs(gaze.x) > 0.5
        }
        #expect(blinked && looked)
    }
}
