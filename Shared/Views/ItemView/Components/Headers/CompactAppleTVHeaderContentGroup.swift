//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Defaults
import FactoryKit
import JellyfinAPI
import SwiftUI

extension ItemView {

    struct CompactAppleTVHeaderContentGroup: ContentGroup {

        let id: String = ItemView.Component.header
        let provider: ItemContentGroupProvider

        func body(with viewModel: Empty) -> Body {
            Body(provider: provider)
        }

        struct Body: View {

            @AdaptiveLayout
            private var viewLayout

            @Environment(\.frameForParentView)
            private var frameForParentView

            @ObservedObject
            var provider: ItemContentGroupProvider

            @StoredValue(.User.itemViewAttributes)
            private var attributes

            @State
            private var isFavoriteOverride: Bool?

            // 4:5 aspect ratio (width / height = 0.8)
            private let headerAspectRatio: CGFloat = 0.8

            private var artworkLayout: ViewLayout {
                guard let navigation = frameForParentView[.navigationStack], navigation.frame.width > 0 else {
                    return viewLayout
                }

                return viewLayout.resolving(size: navigation.sizeIncludingSafeArea)
            }

            private var isFavorite: Bool {
                isFavoriteOverride ?? (provider.item.userData?.isFavorite ?? false)
            }

            private var typeLabel: String? {
                switch provider.item.type {
                case .movie:
                    // swiftlint:disable:next hard_coded_display_string
                    "Filme"
                case .series:
                    // swiftlint:disable:next hard_coded_display_string
                    "Série"
                default:
                    nil
                }
            }

            private func toggleFavorite() {
                guard let itemID = provider.item.id,
                      let userSession = Container.shared.currentUserSession()
                else { return }

                let current = isFavorite
                let next = !current
                isFavoriteOverride = next
                #if !os(tvOS)
                UIDevice.impact(.light)
                #endif

                Task {
                    do {
                        if next {
                            let request = Paths.markFavoriteItem(userID: userSession.user.id, itemID: itemID)
                            _ = try await userSession.client.send(request)
                        } else {
                            let request = Paths.unmarkFavoriteItem(userID: userSession.user.id, itemID: itemID)
                            _ = try await userSession.client.send(request)
                        }
                    } catch {
                        await MainActor.run {
                            isFavoriteOverride = current
                        }
                    }
                }
            }

            @ContentBuilder
            private var logo: some View {
                ImageView(
                    provider.item.imageSource(
                        .logo,
                        itemID: provider.item.id,
                        environment: ImageSourceOptions(maxHeight: 80)
                    )
                )
                .image { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: artworkLayout.size.width * 0.72, maxHeight: 74, alignment: .bottom)
                }
                .placeholder { _ in
                    EmptyView()
                }
                .failure {
                    Text(provider.item.displayTitle)
                        .fixedSize(horizontal: false, vertical: true)
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .lineLimit(viewLayout.isAccessibilitySize ? nil : 2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                }
                .frame(minHeight: 70, alignment: .bottom)
                .accessibilityLabel(provider.item.displayTitle)
                .accessibilityRemoveTraits(.isImage)
            }

            @ContentBuilder
            private var genresLine: some View {
                HStack(spacing: 6) {
                    if let typeLabel {
                        Text(typeLabel)
                    }

                    if let genres = provider.item.genres?.prefix(2), !genres.isEmpty {
                        ForEach(Array(genres), id: \.self) { genre in
                            Text("·")
                            Text(genre)
                        }
                    }
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
            }

            @ContentBuilder
            private var primaryActionRow: some View {
                HStack(spacing: 12) {
                    ItemView.PlayButton(provider: provider)
                        .frame(maxWidth: 220)

                    Button {
                        toggleFavorite()
                    } label: {
                        Image(systemName: isFavorite ? "checkmark" : "plus")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 48, height: 48)
                            .background(.white.opacity(0.22), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }

            @ContentBuilder
            private var overlay: some View {
                let heroHeight = max(0, artworkLayout.size.width) / headerAspectRatio

                VStack(alignment: .center, spacing: 12) {
                    ZStack(alignment: .bottom) {
                        Color.clear
                            .frame(height: max(0, heroHeight - 130))

                        logo
                    }
                    .zIndex(10)

                    VStack(alignment: .center, spacing: 12) {
                        genresLine

                        primaryActionRow
                            .padding(.vertical, 2)

                        ItemView.Description(item: provider.item)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        ItemView.AttributesHStack(
                            attributes: attributes,
                            item: provider.item,
                            selectedMediaSource: provider.playbackIntent?.mediaSource,
                            alignment: .leading
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(.white.opacity(0.75))
                    }
                    .edgePadding(.horizontal)
                    .edgePadding(.bottom)
                    .background(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black.opacity(0.85), location: 0.25),
                                .init(color: .black, location: 0.55),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .zIndex(9)
                }
            }

            @ContentBuilder
            var body: some View {
                let width = artworkLayout.size.width
                let height = width / headerAspectRatio

                overlay
                    .frame(maxWidth: .infinity)
                    .colorScheme(.dark)
                    .backgroundParallaxHeader(multiplier: 0.3) {
                        AlternateLayoutView {
                            Color.clear
                        } content: {
                            ZStack(alignment: .bottom) {
                                ImageView(
                                    provider.item.mobileBackdropImageSource(
                                        environment: ImageSourceOptions(maxWidth: 1320)
                                    )
                                )
                                .image { (image: UIImage) in
                                    Image(uiImage: image)
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                }

                                LinearGradient(
                                    stops: [
                                        .init(color: .clear, location: 0.35),
                                        .init(color: .black.opacity(0.55), location: 0.68),
                                        .init(color: .black, location: 1.0),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            }
                        }
                        .frame(width: width, height: height)
                        .clipped()
                        .accessibilityHidden(true)
                        .backport
                        .backgroundExtensionEffect()
                    }
            }
        }
    }
}
