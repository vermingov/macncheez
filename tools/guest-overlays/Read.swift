// SPDX-License-Identifier: GPL-3.0-or-later
extension NSFileHandle {
    @nonobjc
    public func read(upToCount count: Int) throws -> Data? {
        // Use the error-returning Objective-C API for both files and pipes.
        // Swift represents a successful zero-byte read as nil.
        let block = try readBlock(UInt(count))
        return block.length() == 0 ? nil : Data(referencing: block)
    }
}
