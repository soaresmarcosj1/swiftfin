//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if !os(tvOS)
import Combine
import Defaults
import FactoryKit
import JellyfinAPI
import SwiftUI

struct MobileHeroSliderContentGroup: ContentGroup {

    let id: String = "mobile-hero-slider"

    func body(with viewModel: Empty) -> Body {
        Body()
    }

    struct Body: View {

        @Default(.Customization.Home.heroSliderSource)
        private var sliderSource
        @Default(.Customization.Home.heroSliderCollectionName)
        private var collectionName

        @Router
        private var router

        @State
        private var items: [BaseItemDto] = []
        @State
        private var selectedIndex: Int = 0
        @State
        private var favoriteStates: [String: Bool] = [:]
        @State
        private var lastManualInteraction: Date = .distantPast
        @State
        private var hasLoaded = false

        private let autoAdvanceTimer = Timer.publish(every: 7, on: .main, in: .common).autoconnect()

        private func loadItems() async {
            guard let userSession = Container.shared.currentUserSession() else { return }

            do {
                let fetched: [BaseItemDto]

                switch sliderSource {
                case .recentlyAdded:
                    var parameters = Paths.GetItemsByUserIDParameters()
                    parameters.fields = [.overview, .genres, .mediaSources]
                    parameters.includeItemTypes = [.movie, .series]
                    parameters.isRecursive = true
                    parameters.limit = 10
                    parameters.sortBy = [ItemSortBy.dateCreated.rawValue]
                    parameters.sortOrder = [.descending]

                    let request = Paths.getItemsByUserID(userID: userSession.user.id, parameters: parameters)
                    let response = try await userSession.client.send(request)
                    fetched = response.value.items ?? []

                case .random:
                    var parameters = Paths.GetItemsByUserIDParameters()
                    parameters.fields = [.overview, .genres, .mediaSources]
                    parameters.includeItemTypes = [.movie, .series]
                    parameters.isRecursive = true
                    parameters.limit = 10
                    parameters.sortBy = [ItemSortBy.random.rawValue]

                    let request = Paths.getItemsByUserID(userID: userSession.user.id, parameters: parameters)
                    let response = try await userSession.client.send(request)
                    fetched = response.value.items ?? []

                case .collection:
                    var boxSetParams = Paths.GetItemsByUserIDParameters()
                    boxSetParams.includeItemTypes = [.boxSet]
                    boxSetParams.isRecursive = true
                    if collectionName.trimmingCharacters(in: .whitespacesAndNewlines).isNotEmpty {
                        boxSetParams.searchTerm = collectionName.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    boxSetParams.limit = 5

                    let boxSetRequest = Paths.getItemsByUserID(userID: userSession.user.id, parameters: boxSetParams)
                    let boxSetResponse = try await userSession.client.send(boxSetRequest)

                    let targetCollection = boxSetResponse.value.items?.first { item in
                        guard collectionName.trimmingCharacters(in: .whitespacesAndNewlines).isNotEmpty else {
                            return true
                        }
                        return item.name?.localizedCaseInsensitiveCompare(
                            collectionName.trimmingCharacters(in: .whitespacesAndNewlines)
                        ) == .orderedSame
                    } ?? boxSetResponse.value.items?.first

                    if let parentID = targetCollection?.id {
                        var childParams = Paths.GetItemsByUserIDParameters()
                        childParams.fields = [.overview, .genres, .mediaSources]
                        childParams.parentID = parentID
                        childParams.limit = 10

                        let childRequest = Paths.getItemsByUserID(userID: userSession.user.id, parameters: childParams)
                        let childResponse = try await userSession.client.send(childRequest)
                        fetched = childResponse.value.items ?? []
                    } else {
                        fetched = []
                    }
                }

                await MainActor.run {
                    self.items = fetched
                    self.selectedIndex = 0
                    for item in fetched {
                        if let id = item.id {
                            self.favoriteStates[id] = item.userData?.isFavorite ?? false
                        }
                    }
                    self.hasLoaded = true
                }
            } catch {
                await MainActor.run {
                    self.hasLoaded = true
                }
            }
        }

        private func toggleFavorite(for item: BaseItemDto) {
            guard let itemID = item.id,
                  let userSession = Container.shared.currentUserSession()
            else { return }

            let current = favoriteStates[itemID] ?? (item.userData?.isFavorite ?? false)
            let next = !current
            favoriteStates[itemID] = next
            UIDevice.impact(.light)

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
                        favoriteStates[itemID] = current
                    }
                }
            }
        }

        @ContentBuilder
        private func metadataLine(for item: BaseItemDto) -> some View {
            HStack(spacing: 6) {
                if let typeLabel = itemTypeLabel(for: item) {
                    Text(typeLabel)
                }

                if let genres = item.genres?.prefix(2), !genres.isEmpty {
                    ForEach(Array(genres), id: \.self) { genre in
                        Text("·")
                        Text(genre)
                    }
                }

                if let rating = item.officialRating, rating.isNotEmpty {
                    Text(rating)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.white.opacity(0.88))
            .lineLimit(1)
        }

        private func itemTypeLabel(for item: BaseItemDto) -> String? {
            switch item.type {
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

        @ContentBuilder
        private func slideView(for item: BaseItemDto, width: CGFloat) -> some View {
            let height = width * 1.25 // 4:5 aspect ratio
            let isFavorite = item.id.flatMap { favoriteStates[$0] } ?? (item.userData?.isFavorite ?? false)

            ZStack(alignment: .bottom) {
                ImageView(
                    item.mobileBackdropImageSource(
                        environment: ImageSourceOptions(maxWidth: max(width, 600))
                    )
                )
                .image { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }
                .placeholder { _ in
                    Color.black
                }
                .failure {
                    Color.black
                }
                .frame(width: width, height: height)
                .clipped()

                // Bottom Apple TV style gradient scrim
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.35),
                        .init(color: .black.opacity(0.55), location: 0.72),
                        .init(color: .black.opacity(0.95), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Top subtle scrim for status bar / navigation bar legibility
                LinearGradient(
                    colors: [.black.opacity(0.45), .clear],
                    startPoint: .top,
                    endPoint: .center
                )
                .frame(height: 120)
                .frame(maxHeight: .infinity, alignment: .top)

                // Foreground overlay
                VStack(spacing: 12) {
                    ImageView(
                        item.imageSource(
                            .logo,
                            itemID: item.id,
                            environment: ImageSourceOptions(maxHeight: 80)
                        )
                    )
                    .image { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: width * 0.72, maxHeight: 74, alignment: .bottom)
                    }
                    .placeholder { _ in
                        EmptyView()
                    }
                    .failure {
                        Text(item.displayTitle)
                            .font(.title.weight(.bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .padding(.horizontal, 24)
                    }

                    metadataLine(for: item)

                    HStack(spacing: 12) {
                        Button {
                            router.route(to: .item(item: item))
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "play.fill")
                                    .font(.subheadline.weight(.semibold))
                                // swiftlint:disable:next hard_coded_display_string
                                Text("Reproduzir")
                                    .font(.headline.weight(.semibold))
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 32)
                            .frame(height: 46)
                            .background(.white, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            toggleFavorite(for: item)
                        } label: {
                            Image(systemName: isFavorite ? "checkmark" : "plus")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 46, height: 46)
                                .background(.white.opacity(0.22), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 4)
                }
                .padding(.bottom, 34)
                .padding(.horizontal, 20)
            }
            .frame(width: width, height: height)
            .contentShape(Rectangle())
            .onTapGesture {
                router.route(to: .item(item: item))
            }
        }

        @ContentBuilder
        var body: some View {
            if !items.isEmpty {
                let width = UIScreen.main.bounds.width
                let height = width * 1.25

                ZStack(alignment: .bottom) {
                    TabView(selection: $selectedIndex) {
                        ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                            slideView(for: item, width: width)
                                .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(width: width, height: height)
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 10)
                            .onChanged { _ in
                                lastManualInteraction = Date()
                            }
                    )

                    // Apple TV style page indicator dots
                    if items.count > 1 {
                        HStack(spacing: 6) {
                            ForEach(0 ..< items.count, id: \.self) { index in
                                Capsule()
                                    .fill(index == selectedIndex ? Color.white : Color.white.opacity(0.35))
                                    .frame(width: index == selectedIndex ? 18 : 6, height: 6)
                                    .animation(.easeInOut(duration: 0.25), value: selectedIndex)
                            }
                        }
                        .padding(.bottom, 12)
                    }
                }
                .frame(height: height)
                .preference(key: ContentGroupCustomizationKey.self, value: .ignoreSafeAreaTop)
                .onReceive(autoAdvanceTimer) { _ in
                    guard items.count > 1,
                          Date().timeIntervalSince(lastManualInteraction) > 10
                    else { return }

                    withAnimation(.easeInOut(duration: 0.45)) {
                        selectedIndex = (selectedIndex + 1) % items.count
                    }
                }
                .task(id: "\(sliderSource.rawValue)-\(collectionName)") {
                    await loadItems()
                }
            } else if !hasLoaded {
                Color.clear
                    .frame(height: 1)
                    .task(id: "\(sliderSource.rawValue)-\(collectionName)") {
                        await loadItems()
                    }
            }
        }
    }
}
#endif
