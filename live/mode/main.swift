import CoreGraphics

// Says how every display is, in a line each: its number, its mode, its place and the light at the top of its curves.
var ids = [CGDirectDisplayID](repeating: 0, count: 16)
var count: UInt32 = 0
CGGetOnlineDisplayList(16, &ids, &count)
for id in ids.prefix(Int(count)) {
  guard let mode = CGDisplayCopyDisplayMode(id) else { continue }
  let corner = CGDisplayBounds(id).origin
  var (red, green, blue) = (
    [Float](repeating: 0, count: 1024), [Float](repeating: 0, count: 1024),
    [Float](repeating: 0, count: 1024)
  )
  var steps: UInt32 = 0
  CGGetDisplayTransferByTable(id, 1024, &red, &green, &blue, &steps)
  let top = steps > 0 ? Int((red[Int(steps) - 1] * 100).rounded()) : -1
  print(
    id, "\(mode.width)x\(mode.height)/\(mode.pixelWidth)@\(Int(mode.refreshRate))",
    "\(Int(corner.x)),\(Int(corner.y))", top)
}
