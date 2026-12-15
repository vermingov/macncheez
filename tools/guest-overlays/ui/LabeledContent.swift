// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

extension LabeledContent where Label == Text, Content: View {
    @_silgen_name("$s7SwiftUI14LabeledContentVA2A4TextVRszAA4ViewR_rlE_7contentACyAEq_GAA18LocalizedStringKeyV_q_yXEtcfC")
    public init(_ titleKey: LocalizedStringKey, content: () -> Content) {
        self.init(content: content) {
            Text(titleKey, tableName: nil, bundle: nil, comment: nil)
        }
    }

    @_silgen_name("$s7SwiftUI14LabeledContentVA2A4TextVRszAA4ViewR_rlE_7contentACyAEq_Gqd___q_yXEtcSyRd__lufC")
    public init<S: StringProtocol>(_ title: S, content: () -> Content) {
        self.init(content: content) { Text(verbatim: String(title)) }
    }
}
