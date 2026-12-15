// SPDX-License-Identifier: GPL-3.0-or-later
import GuestGeometry

@_cdecl("checkGeometry")
public func checkGeometry(_ dictionary: CFDictionary, _ incomplete: CFDictionary, _ curve: CGPath) -> Int32 {
    guard let rect = CGRect(dictionaryRepresentation: dictionary),
          rect.origin.x == -3.25, rect.origin.y == 7.5, rect.size.width == 19, rect.size.height == 4.125,
          CGRect(dictionaryRepresentation: incomplete) == nil else { return 1 }
    let rough = curve.flattened(threshold: CGFloat(2))
    let fine = curve.flattened(threshold: CGFloat(0.1))
    let lines = countLines(rough)
    guard lines > 0, countLines(fine) > lines, countLines(curve) == -1 else { return 2 }
    return 0
}
