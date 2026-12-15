//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

enum ItemViewType: String, CaseIterable, Displayable, Storable {

    case appleTV
    case enhanced
    case simple

    var displayTitle: String {
        switch self {
        case .appleTV:
            // swiftlint:disable:next hard_coded_display_string
            "Apple TV (4:5)"
        case .enhanced:
            L10n.enhanced
        case .simple:
            L10n.simple
        }
    }
}
