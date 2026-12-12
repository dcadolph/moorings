import MooringsCore
import MooringsEngine

extension DragFollower {
    // handDrag runs move between a press at p and its release, with the pointer traveling twice the
    // follower's travel while the button is down, the way a person drags a window by its title bar.
    // The press is told it sizes no window, so the drop snaps nothing.
    public func handDrag(at p: Point, _ move: () -> Void) {
        began(moving: false, at: p)
        move()
        moved(Point(x: p.x + 2 * Self.travel, y: p.y), held: [])
        ended(held: [])
    }
}
