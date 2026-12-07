import CoreGraphics
import Testing
@testable import WinModeCore

@Suite struct SnapGeometryTests {
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let visible = CGRect(x: 0, y: 25, width: 1440, height: 800) // menu bar + dock removed

    @Test func edgesMapToHalvesAndMaximize() {
        #expect(SnapGeometry.zone(at: CGPoint(x: 0, y: 450), in: screen) == .leftHalf)
        #expect(SnapGeometry.zone(at: CGPoint(x: 1439, y: 450), in: screen) == .rightHalf)
        #expect(SnapGeometry.zone(at: CGPoint(x: 720, y: 0), in: screen) == .maximize)
        #expect(SnapGeometry.zone(at: CGPoint(x: 720, y: 450), in: screen) == nil)
        #expect(SnapGeometry.zone(at: CGPoint(x: 720, y: 899), in: screen) == nil)
    }

    @Test func cornersMapToQuarters() {
        #expect(SnapGeometry.zone(at: CGPoint(x: 0, y: 10), in: screen) == .topLeft)
        #expect(SnapGeometry.zone(at: CGPoint(x: 30, y: 0), in: screen) == .topLeft)
        #expect(SnapGeometry.zone(at: CGPoint(x: 1440, y: 40), in: screen) == .topRight)
        #expect(SnapGeometry.zone(at: CGPoint(x: 0, y: 880), in: screen) == .bottomLeft)
        #expect(SnapGeometry.zone(at: CGPoint(x: 1400, y: 899), in: screen) == .bottomRight)
    }

    @Test func pointsOnOtherScreensAreIgnored() {
        #expect(SnapGeometry.zone(at: CGPoint(x: 2000, y: 10), in: screen) == nil)
    }

    @Test func secondaryScreenOffsetsAreRespected() {
        let right = CGRect(x: 1440, y: -200, width: 1920, height: 1080)
        #expect(SnapGeometry.zone(at: CGPoint(x: 1441, y: 300), in: right) == .leftHalf)
        #expect(SnapGeometry.frame(for: .rightHalf, in: right) ==
                CGRect(x: 2400, y: -200, width: 960, height: 1080))
    }

    @Test func framesTileTheVisibleAreaExactly() {
        let l = SnapGeometry.frame(for: .leftHalf, in: visible)
        let r = SnapGeometry.frame(for: .rightHalf, in: visible)
        #expect(l == CGRect(x: 0, y: 25, width: 720, height: 800))
        #expect(r == CGRect(x: 720, y: 25, width: 720, height: 800))
        #expect(SnapGeometry.frame(for: .maximize, in: visible) == visible)
        let quarters: [SnapZone] = [.topLeft, .topRight, .bottomLeft, .bottomRight]
        let area = quarters.map { SnapGeometry.frame(for: $0, in: visible) }
            .reduce(0) { $0 + $1.width * $1.height }
        #expect(area == visible.width * visible.height)
        #expect(SnapGeometry.frame(for: .bottomRight, in: visible) ==
                CGRect(x: 720, y: 425, width: 720, height: 400))
    }

    @Test func oddSizesLeaveNoGap() {
        let odd = CGRect(x: 0, y: 0, width: 1001, height: 701)
        let l = SnapGeometry.frame(for: .leftHalf, in: odd)
        let r = SnapGeometry.frame(for: .rightHalf, in: odd)
        #expect(l.maxX == r.minX)
        #expect(r.maxX == odd.maxX)
    }

    @Test func flipIsItsOwnInverse() {
        let rect = CGRect(x: 10, y: 20, width: 300, height: 200)
        let flipped = SnapGeometry.flip(rect, primaryHeight: 900)
        #expect(flipped == CGRect(x: 10, y: 680, width: 300, height: 200))
        #expect(SnapGeometry.flip(flipped, primaryHeight: 900) == rect)
    }
}
