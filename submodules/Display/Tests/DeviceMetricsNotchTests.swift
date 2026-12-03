import XCTest
import UIKit
@testable import Display

/// `hasTopNotch` is what the in-call status bar, the app badge and a few screens read to keep clear of a notch. Since
/// devices are matched by model identifier, the iPhone 13 family (and the 14, 16e and 17e that share its profiles) is
/// reached by its own profiles, which the notch list did not include: the in-call bar's text sat under the 16e's notch.
final class DeviceMetricsNotchTests: XCTestCase {
    func test_iPhone16e_hasTopNotch() {
        let metrics = DeviceMetrics(screenSize: CGSize(width: 390.0, height: 844.0), scale: 3.0, statusBarHeight: 47.0, onScreenNavigationHeight: 34.0, modelIdentifier: "iPhone17,5")
        XCTAssertEqual(metrics, .iPhone13)
        XCTAssertTrue(metrics.hasTopNotch)
        XCTAssertFalse(metrics.hasDynamicIsland)
    }

    /// The minis matched the iPhone X by screen size before devices were matched by model identifier, and the app
    /// badge in the notch was never shown on them.
    func test_minis_showNoAppBadge() {
        let miniIdentifiers = ["iPhone13,1", "iPhone14,4"]
        for identifier in miniIdentifiers {
            let metrics = DeviceMetrics(screenSize: CGSize(width: 375.0, height: 812.0), scale: 3.0, statusBarHeight: 50.0, onScreenNavigationHeight: 34.0, modelIdentifier: identifier)
            XCTAssertTrue(metrics.hasTopNotch, identifier)
            XCTAssertFalse(metrics.showAppBadge, identifier)
        }
    }

    /// iPhone 18 Pro and Pro Max share a screen size with the 16 Pro family, but the island is narrower.
    /// A badge built from the 16 Pro cutout (126 pt) spills past the real 18 Pro island.
    func test_iPhone18Pro_islandIsNarrowerThan16Pro() throws {
        let pro16 = DeviceMetrics(screenSize: CGSize(width: 440.0, height: 956.0), scale: 3.0, statusBarHeight: 54.0, onScreenNavigationHeight: 34.0, modelIdentifier: "iPhone17,2")
        XCTAssertEqual(pro16, .iPhone16ProMax)
        let island16 = try XCTUnwrap(pro16.cutoutFrame)
        XCTAssertEqual(island16.width, CGFloat(126.0), accuracy: CGFloat(0.1))

        let proMax = DeviceMetrics(screenSize: CGSize(width: 440.0, height: 956.0), scale: 3.0, statusBarHeight: 54.0, onScreenNavigationHeight: 34.0, modelIdentifier: "iPhone19,3")
        XCTAssertEqual(proMax, .iPhone18ProMax)
        let island = try XCTUnwrap(proMax.cutoutFrame)
        XCTAssertEqual(island.width, CGFloat(284.0 / 3.0), accuracy: CGFloat(0.01))
        XCTAssertEqual(island.height, CGFloat(110.0 / 3.0), accuracy: CGFloat(0.01))
        XCTAssertEqual(island.minY, CGFloat(14.0), accuracy: CGFloat(0.01))
        XCTAssertGreaterThan(island16.width - island.width, CGFloat(20.0))

        let proMaxAlt = DeviceMetrics(screenSize: CGSize(width: 440.0, height: 956.0), scale: 3.0, statusBarHeight: 54.0, onScreenNavigationHeight: 34.0, modelIdentifier: "iPhone19,7")
        XCTAssertEqual(proMaxAlt, .iPhone18ProMax)

        let pro = DeviceMetrics(screenSize: CGSize(width: 402.0, height: 874.0), scale: 3.0, statusBarHeight: 54.0, onScreenNavigationHeight: 34.0, modelIdentifier: "iPhone19,2")
        XCTAssertEqual(pro, .iPhone18Pro)
        let islandPro = try XCTUnwrap(pro.cutoutFrame)
        XCTAssertEqual(islandPro.width, CGFloat(284.0 / 3.0), accuracy: CGFloat(0.01))
        XCTAssertEqual(islandPro.midX, CGFloat(201.0), accuracy: CGFloat(0.1))
    }

    /// Every phone with a top cutout that is not a Dynamic Island has a notch.
    func test_everyCutoutThatIsNotAnIsland_isANotch() {
        for device in DeviceMetrics.allCases {
            guard device.cutoutFrame != nil, !device.hasDynamicIsland else {
                continue
            }
            XCTAssertTrue(device.hasTopNotch, "\(device)")
        }
    }
}
