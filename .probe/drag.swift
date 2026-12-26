import CoreGraphics
import Foundation
let from = CGPoint(x: 514, y: 226), to = CGPoint(x: 854, y: 226)
func send(_ t: CGEventType, _ p: CGPoint) { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); usleep(30_000) }
send(.mouseMoved, from); usleep(300_000); send(.leftMouseDown, from); usleep(400_000)
for i in 1...40 { let k = CGFloat(i) / 40; send(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * k, y: from.y)) }
usleep(900_000); send(.leftMouseUp, to)
