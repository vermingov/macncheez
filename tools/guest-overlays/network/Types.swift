// SPDX-License-Identifier: GPL-3.0-or-later
import Darwin
public enum NWError: Error {
    case posix(POSIXErrorCode)
    case dns(Int32)
    case tls(Int32)
}
