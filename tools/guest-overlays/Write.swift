// SPDX-License-Identifier: GPL-3.0-or-later

extension NSFileHandle {
    @nonobjc
    public func write<Bytes: DataProtocol>(contentsOf bytes: Bytes) throws {
        for region in bytes.regions {
            try region.withUnsafeBytes { data in
                guard !data.isEmpty else { return }
                let block = NSData(bytes: data.baseAddress, length: UInt(data.count))
                try self.write(block)
            }
        }
    }
}
