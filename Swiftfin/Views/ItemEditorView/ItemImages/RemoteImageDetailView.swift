//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import JellyfinAPI
import SwiftUI

struct RemoteImageDetailView: View {

    @ObservedObject
    var viewModel: ItemImageViewModel

    @Router
    private var router

    @State
    private var cropImage: UIImage?
    @State
    private var isDownloadingForCrop = false
    @State
    private var downloadError: Error?

    let remoteImageInfo: RemoteImageInfo
    var targetImageType: ImageType? = nil

    private var requiresMobileCrop: Bool {
        targetImageType == .mobileBackdrop
    }

    @ContentBuilder
    var body: some View {
        List {
            Section {
                // RemoteImageInfo conforms to `Poster` but do not use `PosterImage` here
                // - This image is intentionally an unformatted version of the image
                // TODO: Figure out `AlternativeLayoutView` to reserve room while loading
                ImageView(remoteImageInfo.primaryImageSource)
                    .placeholder { _ in
                        Image(systemName: "photo")
                    }
                    .failure {
                        Image(systemName: "questionmark")
                    }
                    .pipeline(.Swiftfin.other)
            }
            .scaledToFit()
            .frame(maxHeight: 300)
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
            .listRowCornerRadius(0)
            .listRowInsets(.zero)

            Section(L10n.details) {
                if let provider = remoteImageInfo.providerName, provider.isNotEmpty {
                    LabeledContent(L10n.provider, value: provider)
                }

                if let language = remoteImageInfo.language, language.isNotEmpty {
                    LabeledContent(L10n.language, value: language)
                }

                if let width = remoteImageInfo.width, let height = remoteImageInfo.height {
                    LabeledContent(
                        L10n.dimensions,
                        value: "\(width) x \(height)"
                    )
                }
            }

            if let rating = remoteImageInfo.communityRating {
                Section(L10n.ratings) {
                    LabeledContent(L10n.rating, value: rating.formatted(.number.precision(.fractionLength(2))))

                    if let ratingVotes = remoteImageInfo.voteCount {
                        LabeledContent(L10n.votes, value: ratingVotes, format: .number)
                    }
                }
            }

            if let url = remoteImageInfo.url?.url {
                Section {
                    ChevronButton(
                        L10n.imageSource,
                        external: true
                    ) {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
        .toolbarTitleDisplayMode(.inline)
        .navigationTitle(L10n.image)
        .topBarTrailing {
            if viewModel.background.is(.updating) || isDownloadingForCrop {
                ProgressView()
            }

            let saveAction: () -> Void = {
                if requiresMobileCrop {
                    downloadForCrop()
                } else {
                    viewModel.saveRemoteImage(remoteImageInfo)
                }
            }

            Group {
                if #available(iOS 26, *) {
                    Button(requiresMobileCrop ? "Recortar (4:5)" : L10n.save, role: .confirm, action: saveAction)
                } else {
                    Button(requiresMobileCrop ? "Recortar (4:5)" : L10n.save, action: saveAction)
                        .backport
                        .buttonStyle(.glassProminent)
                        .controlSize(.small)
                }
            }
            .disabled(viewModel.background.is(.updating) || isDownloadingForCrop)
        }
        .sheet(
            isPresented: Binding(
                get: { cropImage != nil },
                set: { if !$0 { cropImage = nil } }
            )
        ) {
            if let image = cropImage {
                NavigationStack {
                    PhotoCropView(
                        isSaving: viewModel.background.is(.updating),
                        image: image,
                        cropShape: .rect,
                        presetRatio: .alwaysUsingOnePresetFixedRatio(ratio: 4.0 / 5.0),
                        onSave: { croppedImage in
                            viewModel.uploadImage(image: croppedImage, type: .mobileBackdrop)
                        },
                        onCancel: {
                            cropImage = nil
                        }
                    )
                }
            }
        }
        .onReceive(viewModel.events) { event in
            switch event {
            case .updated:
                UIDevice.feedback(.success)
                cropImage = nil
                router.dismiss()

            case .deleted:
                break
            }
        }
        .errorMessage($viewModel.error)
        .errorMessage($downloadError)
    }

    private func downloadForCrop() {
        guard let url = remoteImageInfo.url?.url else { return }

        isDownloadingForCrop = true

        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                guard let uiImage = UIImage(data: data) else {
                    throw ErrorMessage("Não foi possível carregar a imagem para recorte.")
                }

                await MainActor.run {
                    isDownloadingForCrop = false
                    cropImage = uiImage
                }
            } catch {
                await MainActor.run {
                    isDownloadingForCrop = false
                    downloadError = error
                }
            }
        }
    }
}
