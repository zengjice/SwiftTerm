#if os(iOS) || os(visionOS)
import Testing
import UIKit
@testable import SwiftTerm

@Suite("iOS selection tap routing", .serialized)
@MainActor
struct IOSSelectionTapTests {
    @Test(arguments: [2, 3])
    func defaultBehaviorStillSelects(tapCount: Int) {
        let view = makeView()
        tap(view, count: tapCount, column: 1)

        #expect(view.selection.active)
        #expect(view.selection.getSelectedText().trimmingCharacters(in: .whitespacesAndNewlines)
            == (tapCount == 2 ? "hello" : "hello world"))
        #expect(view.panSelectionGesture?.isEnabled == true)
        #expect(view.lastLongSelect == Position(col: 1, row: 0))
    }

    @Test(arguments: [2, 3], [1, 25])
    func vetoStillOpensMenuWithoutStartingSelection(tapCount: Int, column: Int) {
        let view = makeView()
        view.allowsSelection = false
        let offset = view.contentOffset
        let cursor = Position(col: view.getTerminal().buffer.x, row: view.getTerminal().buffer.y)

        let gesture = tap(view, count: tapCount, column: column)

        #expect(view.checkedPositions == [Position(col: column, row: 0)])
        #expect(!view.selection.active)
        #expect(view.panSelectionGesture == nil)
        #expect(view.lastLongSelect == Position(col: column, row: 0))
        #expect(view.lastLongSelectRegion == view.makeContextMenuRegionForTap(point: gesture.point))
        #expect(!view.canPerformAction(#selector(view.copy(_:)), withSender: nil))
        #expect(view.canPerformAction(#selector(view.paste(_:)), withSender: nil))
        #expect(view.canPerformAction(#selector(view.select(_:)), withSender: nil))
        #expect(view.canPerformAction(#selector(view.selectAll(_:)), withSender: nil))
        #expect(view.contentOffset == offset)
        #expect(Position(col: view.getTerminal().buffer.x, row: view.getTerminal().buffer.y) == cursor)
        // A rejected selection must not fail/disable its recognized multi-tap.
        #expect(gesture.state == .ended)
        #expect(gesture.isEnabled)
    }

    @Test(arguments: [2, 3])
    func vetoPreservesAnExistingSelectionAndHandleGesture(tapCount: Int) {
        let view = makeView()
        tap(view, count: 2, column: 1)
        let text = view.selection.getSelectedText()
        let handleGesture = view.panSelectionGesture
        view.allowsSelection = false

        tap(view, count: tapCount, column: 25)

        #expect(view.selection.active)
        #expect(view.selection.getSelectedText() == text)
        #expect(view.panSelectionGesture === handleGesture)
        #expect(view.panSelectionGesture?.isEnabled == true)
        #expect(view.lastLongSelect == Position(col: 25, row: 0))
        #expect(view.canPerformAction(#selector(view.copy(_:)), withSender: nil))
    }

    @Test(arguments: [2, 3])
    func explicitSelectAfterMenuOnlyTapStillSelectsTheTappedWord(tapCount: Int) {
        let view = makeView()
        view.allowsSelection = false
        tap(view, count: tapCount, column: 7)
        #expect(!view.selection.active)

        view.select(nil)

        #expect(view.selection.getSelectedText() == "world")
        #expect(view.panSelectionGesture?.isEnabled == true)
        #expect(view.canPerformAction(#selector(view.copy(_:)), withSender: nil))
        #expect(!view.canPerformAction(#selector(view.select(_:)), withSender: nil))
        #expect(view.checkedPositions.count == 1)
    }

    @Test
    func menuOnlyTapRetainsBufferCoordinatesAfterScrolling() {
        let view = makeView()
        view.allowsSelection = false
        for line in 0..<100 { view.feed(text: "\r\nline \(line)") }
        view.scroll(toPosition: 1)
        let row = view.getTerminal().buffer.y + view.getTerminal().buffer.yDisp
        let gesture = makeTap(view, count: 2, column: 1)
        gesture.point.y = (CGFloat(row) + 0.5) * view.cellDimension.height
        let offset = view.contentOffset

        view.doubleTap(gesture)

        #expect(view.lastLongSelect == Position(col: 1, row: row))
        #expect(view.lastLongSelectRegion == view.makeContextMenuRegionForTap(point: gesture.point))
        #expect(view.contentOffset == offset)
        #expect(!view.selection.active)
    }

    @Test
    func singleTapStillExitsSelectionWithoutTakingFocus() {
        let view = makeView()
        tap(view, count: 2, column: 1)
        view.allowsSelection = false
        #expect(!view.isFirstResponder)

        let gesture = makeTap(view, count: 1, column: 25)
        view.singleTap(gesture)

        #expect(!view.selection.active)
        #expect(view.panSelectionGesture?.isEnabled == false)
        #expect(!view.isFirstResponder)
        #expect(view.checkedPositions.count == 1)
    }

    @Test
    func selectionHandleHitTestingIsIndependentOfTapVeto() throws {
        let view = makeView()
        tap(view, count: 2, column: 1)
        view.allowsSelection = false
        let pan = try #require(view.panSelectionGesture)

        // An idle pan reports the origin: it is next to the "hello" start
        // handle, so dragging here still belongs to selection, not scrolling.
        #expect(view.gestureRecognizerShouldBegin(pan))
        view.setSelectionRange(start: Position(col: 20, row: 4), end: Position(col: 25, row: 4))
        #expect(!view.gestureRecognizerShouldBegin(pan))
        #expect(view.checkedPositions.count == 1)
    }

    @Test
    func programmaticSelectionIsNotVetoed() {
        let view = makeView()
        view.allowsSelection = false

        view.setSelectionRange(start: Position(col: 0, row: 0), end: Position(col: 5, row: 0))

        #expect(view.selection.active)
        #expect(view.selection.getSelectedText() == "hello")
        #expect(view.checkedPositions.isEmpty)
    }

    @Test(arguments: [2, 3])
    func mouseReportingDoesNotAskForLocalSelection(tapCount: Int) {
        let view = makeView()
        view.allowMouseReporting = true
        view.feed(text: "\u{1b}[?1000h")
        view.allowsSelection = false

        tap(view, count: tapCount, column: 1)

        #expect(view.checkedPositions.isEmpty)
        #expect(!view.selection.active)
    }

    @Test
    func unfinishedTapDoesNothing() {
        let view = makeView()
        let gesture = makeTap(view, count: 2, column: 1)
        gesture.state = .possible

        view.doubleTap(gesture)
        view.tripleTap(gesture)

        #expect(view.checkedPositions.isEmpty)
        #expect(!view.selection.active)
    }

    @Test
    func selectionPanIdentityIsVisibleInsideAddGestureRecognizer() throws {
        let view = makeView()
        tap(view, count: 2, column: 1)

        let pan = try #require(view.panSelectionGesture)
        #expect(view.observedSelectionPanOnAdd === pan)
        #expect(view.longPressGesture != nil)
        #expect(view.singleTapGesture != nil)
        #expect(view.doubleTapGesture != nil)
        #expect(view.tripleTapGesture != nil)
    }

    @Test
    func longPressIsRejectedOnSelectionHandleButAllowedElsewhere() throws {
        let view = makeView()
        let longPress = try #require(view.longPressGesture)

        // Idle recognizer reports (0, 0). Without selection, long-press works normally.
        #expect(view.gestureRecognizerShouldBegin(longPress))

        // Select "hello" at columns 0..5, row 0 so (0, 0) hits the start handle.
        tap(view, count: 2, column: 1)
        #expect(view.selection.active)
        #expect(!view.gestureRecognizerShouldBegin(longPress))

        // Move selection away from (0, 0): long-press away from handles still opens the menu.
        view.setSelectionRange(start: Position(col: 20, row: 4), end: Position(col: 25, row: 4))
        #expect(view.gestureRecognizerShouldBegin(longPress))

        // Clearing selection restores normal long-press everywhere.
        view.clearSelection()
        #expect(view.gestureRecognizerShouldBegin(longPress))
    }

    @Test
    func detachingOrClosingAnotherTerminalPreservesActiveMenu() async {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
        let viewA = makeView()
        let viewB = makeView()
        viewA.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
        viewB.frame = CGRect(x: 0, y: 300, width: 400, height: 300)
        window.addSubview(viewA)
        window.addSubview(viewB)
        defer { viewA.updateUiClosed() }

        tap(viewA, count: 2, column: 1)
        let pan = makeSelectionPan(viewA, column: 4, row: 0)
        pan.state = .began
        viewA.panSelectionHandler(pan)
        pan.point = point(in: viewA, column: 10, row: 0)
        pan.state = .changed
        viewA.panSelectionHandler(pan)
        pan.state = .ended
        viewA.panSelectionHandler(pan)

        // Detach and tear down sibling terminal B before viewA's deferred menu fires.
        viewB.clearSelection()
        viewB.removeFromSuperview()
        viewB.updateUiClosed()

        await flushMainQueue()

        #expect(viewA.selection.active)
        #expect(viewA.lastLongSelect == Position(col: 10, row: 0))
        #expect(viewA.lastLongSelectRegion == viewA.makeContextMenuRegionForSelection())
    }

    @Test
    func handleDragEndDefersContextMenuUntilNextMainQueueTurn() async {
        let view = makeView()
        tap(view, count: 2, column: 1)
        let initialPosition = view.lastLongSelect
        let initialRegion = view.lastLongSelectRegion

        let pan = makeSelectionPan(view, column: 4, row: 0)
        pan.state = .began
        view.panSelectionHandler(pan)

        pan.point = point(in: view, column: 10, row: 0)
        pan.state = .changed
        view.panSelectionHandler(pan)

        pan.state = .ended
        view.panSelectionHandler(pan)

        // Must not synchronously re-present inside touchesEnded; wait for next turn.
        #expect(view.lastLongSelect == initialPosition)
        #expect(view.lastLongSelectRegion == initialRegion)

        await flushMainQueue()

        #expect(view.selection.active)
        #expect(view.lastLongSelect == Position(col: 10, row: 0))
        #expect(view.lastLongSelectRegion == view.makeContextMenuRegionForSelection())
        #expect(!view.lastLongSelectRegion.isEmpty)
    }

    @Test(arguments: ["clearSelection", "singleTap", "copy", "newDrag", "close", "detach"])
    func staleDeferredSelectionMenuIsCancelled(reason: String) async {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        let view = makeView()
        window.addSubview(view)
        defer { view.updateUiClosed() }

        tap(view, count: 2, column: 1)
        let sentinelPosition = Position(col: 0, row: 0)
        let sentinelRegion = CGRect(x: 1, y: 2, width: 3, height: 4)
        view.lastLongSelect = sentinelPosition
        view.lastLongSelectRegion = sentinelRegion

        let pan = makeSelectionPan(view, column: 4, row: 0)
        pan.state = .began
        view.panSelectionHandler(pan)
        pan.point = point(in: view, column: 10, row: 0)
        pan.state = .changed
        view.panSelectionHandler(pan)
        pan.state = .ended
        view.panSelectionHandler(pan)

        switch reason {
        case "clearSelection":
            view.clearSelection()
        case "singleTap":
            view.singleTap(makeTap(view, count: 1, column: 15))
        case "copy":
            view.copy(nil)
        case "newDrag":
            pan.state = .began
            view.panSelectionHandler(pan)
        case "close":
            view.updateUiClosed()
        default:
            view.removeFromSuperview()
        }

        await flushMainQueue()

        #expect(view.lastLongSelect == sentinelPosition)
        #expect(view.lastLongSelectRegion == sentinelRegion)
    }

    @Test
    func selectionMenuRegionNormalizesCollapsedMultilineAndViewportClipping() {
        let outer = UIScrollView(frame: CGRect(x: 0, y: 0, width: 120, height: 80))
        outer.clipsToBounds = true
        let view = makeView()
        view.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
        view.feed(text: "\r\nsecond line\r\nthird line")
        outer.addSubview(view)
        outer.contentSize = view.frame.size
        outer.contentOffset = CGPoint(x: 40, y: 0)

        let cell = view.cellDimension

        // Collapsed single-cell selection stays non-empty.
        view.setSelectionRange(start: Position(col: 8, row: 0), end: Position(col: 8, row: 0))
        let collapsed = view.makeContextMenuRegionForSelection()
        #expect(collapsed.width == cell.width)
        #expect(collapsed.height == cell.height)

        // Reversed single-line selection normalizes start/end without negative width.
        view.setSelectionRange(start: Position(col: 12, row: 0), end: Position(col: 8, row: 0))
        let reversed = view.makeContextMenuRegionForSelection()
        #expect(reversed.minX == CGFloat(8) * cell.width)
        #expect(reversed.width == CGFloat(4) * cell.width)
        #expect(reversed.height == cell.height)

        // Multiline selection starts at column 0 and clips to the visible outer viewport.
        view.setSelectionRange(start: Position(col: 6, row: 0), end: Position(col: 3, row: 2))
        let multiline = view.makeContextMenuRegionForSelection()
        #expect(multiline.minX == 40)
        #expect(multiline.maxX == 160)
        #expect(multiline.minY == 0)
        #expect(multiline.height == min(CGFloat(3) * cell.height, 80))
    }

    private func makeView() -> SelectionPolicyTerminalView {
        let view = SelectionPolicyTerminalView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        view.allowMouseReporting = false
        view.feed(text: "hello world")
        return view
    }

    private func point(in view: TerminalView, column: Int, row: Int) -> CGPoint {
        CGPoint(
            x: (CGFloat(column) + 0.5) * view.cellDimension.width,
            y: (CGFloat(row) + 0.5) * view.cellDimension.height
        )
    }

    private func makeSelectionPan(_ view: TerminalView, column: Int, row: Int) -> TestSelectionPan {
        let pan = TestSelectionPan()
        pan.point = point(in: view, column: column, row: row)
        view.addGestureRecognizer(pan)
        return pan
    }

    private func flushMainQueue() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                continuation.resume()
            }
        }
    }

    @discardableResult
    private func tap(_ view: TerminalView, count: Int, column: Int) -> CompletedSelectionTap {
        let gesture = makeTap(view, count: count, column: column)
        if count == 2 {
            view.doubleTap(gesture)
        } else {
            view.tripleTap(gesture)
        }
        return gesture
    }

    private func makeTap(_ view: TerminalView, count: Int, column: Int) -> CompletedSelectionTap {
        let gesture = CompletedSelectionTap()
        gesture.numberOfTapsRequired = count
        gesture.point = CGPoint(
            x: (CGFloat(column) + 0.5) * view.cellDimension.width,
            y: view.cellDimension.height * 0.5
        )
        view.addGestureRecognizer(gesture)
        gesture.state = .ended
        return gesture
    }
}

@MainActor
private final class SelectionPolicyTerminalView: TerminalView {
    var allowsSelection = true
    var checkedPositions: [Position] = []
    weak var observedSelectionPanOnAdd: UIPanGestureRecognizer?

    override var canBecomeFirstResponder: Bool { false }

    override func addGestureRecognizer(_ gestureRecognizer: UIGestureRecognizer) {
        super.addGestureRecognizer(gestureRecognizer)
        if gestureRecognizer === panSelectionGesture, let pan = gestureRecognizer as? UIPanGestureRecognizer {
            observedSelectionPanOnAdd = pan
        }
    }

    override func shouldBeginSelection(at position: Position) -> Bool {
        checkedPositions.append(position)
        return allowsSelection && super.shouldBeginSelection(at: position)
    }
}

@MainActor
private final class TestSelectionPan: UIPanGestureRecognizer {
    var point = CGPoint.zero
    private var reportedState = UIGestureRecognizer.State.possible

    override var state: UIGestureRecognizer.State {
        get { reportedState }
        set { reportedState = newValue }
    }

    override func location(in view: UIView?) -> CGPoint { point }
}

/// Drive the real tap action with a completed recognizer and a deterministic
/// location; do not synthesize touches or depend on the multi-tap timeout.
@MainActor
private final class CompletedSelectionTap: UITapGestureRecognizer {
    var point = CGPoint.zero
    private var reportedState = UIGestureRecognizer.State.possible

    override var state: UIGestureRecognizer.State {
        get { reportedState }
        set { reportedState = newValue }
    }

    override func location(in view: UIView?) -> CGPoint { point }
}
#endif
