//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

enum HomeHeroSliderSource: String, CaseIterable, Displayable, Storable {

    case recentlyAdded
    case random
    case collection

    // swiftlint:disable:next hard_coded_display_string
    var displayTitle: String {
        switch self {
        case .recentlyAdded:
            "Recém-adicionados"
        case .random:
            "Aleatórios"
        case .collection:
            "Coleção"
        }
    }
}
