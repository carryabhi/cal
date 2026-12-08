import SwiftUI
import PhotosUI
import AVKit
import CoreTransferable
import UniformTypeIdentifiers

/// Lets PhotosPicker hand over a video as a file (not loaded into memory).
struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(ext)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedMovie(url: copy)
        }
    }
}

struct PhotosVaultView: View {
    @EnvironmentObject private var vault: VaultStore
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var viewing: PhotoItem?
    @State private var progress: (done: Int, total: Int)?
    @State private var originalIDs: [String] = []
    @State private var askDeleteOriginals = false
    @State private var message: String?

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 2)]

    var body: some View {
        NavigationStack {
            Group {
                if vault.photos.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing hidden yet", systemImage: "photo.on.rectangle")
                    } description: {
                        Text("Tap + to hide photos and videos from your gallery.")
                    } actions: {
                        PhotosPicker(selection: $pickerItems,
                                     matching: .any(of: [.images, .videos]),
                                     photoLibrary: .shared()) {
                            Text("Add photos & videos")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(vault.photos) { item in
                                ThumbnailCell(item: item)
                                    .onTapGesture { viewing = item }
                            }
                        }
                    }
                }
            }
            .overlay {
                if let progress {
                    VStack(spacing: 12) {
                        ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                        Text("Hiding \(min(progress.done + 1, progress.total)) of \(progress.total)…")
                            .font(.subheadline)
                    }
                    .padding(24)
                    .frame(width: 240)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .navigationTitle("Photos & Videos")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    PhotosPicker(selection: $pickerItems,
                                 matching: .any(of: [.images, .videos]),
                                 photoLibrary: .shared()) {
                        Image(systemName: "plus")
                    }
                    .disabled(progress != nil)
                }
            }
            .lockToolbar()
            .onChange(of: pickerItems) {
                guard !pickerItems.isEmpty else { return }
                let items = pickerItems
                pickerItems = []
                Task { await importItems(items) }
            }
            .confirmationDialog("Hidden! Delete the originals from your Photos app too?",
                                isPresented: $askDeleteOriginals, titleVisibility: .visible) {
                Button("Delete from Photos", role: .destructive) { deleteOriginals() }
                Button("Keep them", role: .cancel) {}
            } message: {
                Text("Otherwise they're still visible in your gallery.")
            }
            .alert("Note", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") {}
            } message: {
                Text(message ?? "")
            }
            .fullScreenCover(item: $viewing) { item in
                MediaDetailView(item: item)
                    .environmentObject(vault)
            }
        }
    }

    private func importItems(_ items: [PhotosPickerItem]) async {
        progress = (0, items.count)
        var hiddenIDs: [String] = []
        var failed = 0

        for (index, item) in items.enumerated() {
            progress = (index, items.count)
            let isVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
            var ok = false
            if isVideo {
                if let movie = try? await item.loadTransferable(type: PickedMovie.self) {
                    ok = await vault.addVideo(from: movie.url)
                }
            } else if let data = try? await item.loadTransferable(type: Data.self) {
                ok = vault.addPhoto(data)
            }
            if ok, let id = item.itemIdentifier {
                hiddenIDs.append(id)
            } else if !ok {
                failed += 1
            }
        }

        progress = nil
        if failed > 0 {
            message = "\(failed) item(s) couldn't be hidden. If they're stored in iCloud, open them once in the Photos app and try again."
        }
        if !hiddenIDs.isEmpty {
            originalIDs = hiddenIDs
            askDeleteOriginals = true
        }
    }

    private func deleteOriginals() {
        let ids = originalIDs
        Task {
            let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            guard status == .authorized || status == .limited else {
                message = "Allow photo access in Settings → Calculator → Photos to delete originals automatically, or delete them yourself in the Photos app."
                return
            }
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
            guard assets.count > 0 else { return }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.deleteAssets(assets)
                }
                message = "Deleted from Photos. Also empty Albums → Recently Deleted in the Photos app so they're fully gone."
            } catch {
                // The user tapped "Don't Allow" on iOS's delete confirmation.
            }
        }
    }
}

private struct ThumbnailCell: View {
    @EnvironmentObject private var vault: VaultStore
    let item: PhotoItem

    var body: some View {
        Color.gray.opacity(0.2)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image = vault.thumbnail(for: item) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else if item.video {
                    Image(systemName: "video").foregroundStyle(.secondary)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if item.video {
                    Image(systemName: "play.fill")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(6)
                        .shadow(radius: 2)
                }
            }
            .clipped()
            .contentShape(Rectangle())
    }
}

private struct MediaDetailView: View {
    @EnvironmentObject private var vault: VaultStore
    @Environment(\.dismiss) private var dismiss
    let item: PhotoItem

    @State private var image: UIImage?
    @State private var videoURL: URL?
    @State private var player: AVPlayer?
    @State private var failed = false
    @State private var zoom: CGFloat = 1
    @State private var confirmDelete = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 24) {
                Button { dismiss() } label: { Image(systemName: "xmark") }
                Spacer()
                if let image {
                    let picture = Image(uiImage: image)
                    ShareLink(item: picture, preview: SharePreview("Photo", image: picture)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                } else if let videoURL {
                    ShareLink(item: videoURL) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                Button { confirmDelete = true } label: { Image(systemName: "trash") }
            }
            .font(.title3.weight(.semibold))
            .foregroundStyle(.white)
            .padding()

            ZStack {
                Color.black
                if failed {
                    Text("Couldn't open this item.").foregroundStyle(.secondary)
                } else if item.video {
                    if let player {
                        VideoPlayer(player: player)
                    } else {
                        ProgressView("Opening video…").tint(.white)
                    }
                } else if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(zoom)
                        .gesture(
                            MagnifyGesture()
                                .onChanged { zoom = max(1, $0.magnification) }
                                .onEnded { _ in withAnimation(.spring) { zoom = 1 } }
                        )
                } else {
                    ProgressView().tint(.white)
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .confirmationDialog("Delete this from the vault?",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                player?.pause()
                vault.deletePhoto(item)
                dismiss()
            }
        }
        .task {
            if item.video {
                if let url = await vault.playableURL(for: item) {
                    videoURL = url
                    let newPlayer = AVPlayer(url: url)
                    player = newPlayer
                    newPlayer.play()
                } else {
                    failed = true
                }
            } else {
                image = vault.fullImage(for: item)
                failed = image == nil
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
            vault.removePlaybackCopies()
        }
    }
}
