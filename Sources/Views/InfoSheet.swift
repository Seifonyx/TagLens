import SwiftUI
import Photos
import MapKit
import CoreLocation

struct InfoSheet: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore
    @Environment(\.dismiss) private var dismiss

    let item: MediaItem

    @State private var exif: ExifSummary?
    @State private var fileName: String?
    @State private var fileSize: Int64?
    @State private var address: String?
    @State private var editingTags = false

    private struct Pin: Identifiable {
        let id = 0
        let coordinate: CLLocationCoordinate2D
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(fileName ?? "—").font(.headline)
                        Text("\(Format.day(item.creationDate)) at \(Format.time(item.creationDate))")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    let tags = tagStore.tags(for: item.id)
                    if tags.isEmpty {
                        Text("No tags yet").foregroundStyle(.secondary)
                    } else {
                        FlowLayout(spacing: 6) {
                            ForEach(tags, id: \.self) { TagChip(tag: $0) }
                        }
                        .padding(.vertical, 4)
                    }
                    Button("Edit Tags") { editingTags = true }
                } header: {
                    Text("Tags")
                }

                Section("Storage") {
                    row("Stored In", storageDescription)
                    let names = albums.albums.filter { $0.itemIDs.contains(item.id) }.map(\.name)
                    if !names.isEmpty { row("TagLens Albums", names.joined(separator: ", ")) }
                }

                if let exif, exif.camera != nil || exif.settingsLine != nil {
                    Section("Camera") {
                        if let camera = exif.camera { row("Device", camera) }
                        if let lens = exif.lens { row("Lens", lens) }
                        if let line = exif.settingsLine { row("Settings", line) }
                    }
                }

                Section("Details") {
                    row("Type", typeDescription)
                    row("Dimensions", "\(item.pixelWidth) × \(item.pixelHeight)")
                    row("Resolution", String(format: "%.1f MP", Double(item.pixelWidth * item.pixelHeight) / 1_000_000))
                    if item.isVideo { row("Duration", Format.duration(item.duration)) }
                    if let fileSize { row("File Size", Format.bytes(fileSize)) }
                }

                if let location = item.location {
                    Section("Location") {
                        Map(coordinateRegion: .constant(MKCoordinateRegion(center: location.coordinate,
                                                                           latitudinalMeters: 1500,
                                                                           longitudinalMeters: 1500)),
                            interactionModes: [],
                            annotationItems: [Pin(coordinate: location.coordinate)]) { pin in
                            MapMarker(coordinate: pin.coordinate, tint: Color.brand)
                        }
                        .frame(height: 180)
                        .listRowInsets(EdgeInsets())
                        if let address { Text(address) }
                        Button("Open in Maps") {
                            let c = location.coordinate
                            if let url = URL(string: "https://maps.apple.com/?ll=\(c.latitude),\(c.longitude)&q=Photo") {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $editingTags) {
                TagEditorView(ids: [item.id]).environmentObject(tagStore)
            }
        }
        .task { await load() }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 16)
            Text(value).multilineTextAlignment(.trailing)
        }
    }

    private var storageDescription: String {
        switch (item.asset != nil, kept.isKept(item.id)) {
        case (true, true): return "Photos + TagLens copy"
        case (true, false): return "Photos library"
        default: return "TagLens only"
        }
    }

    private var typeDescription: String {
        guard let asset = item.asset else { return item.isVideo ? "Video" : "Photo" }
        let sub = asset.mediaSubtypes
        if sub.contains(.photoScreenshot) { return "Screenshot" }
        if sub.contains(.photoLive) { return "Live Photo" }
        if sub.contains(.photoPanorama) { return "Panorama" }
        if sub.contains(.photoDepthEffect) { return "Portrait" }
        if sub.contains(.videoHighFrameRate) { return "Slo-mo Video" }
        if sub.contains(.videoTimelapse) { return "Time-lapse" }
        return asset.mediaType == .video ? "Video" : "Photo"
    }

    private func load() async {
        switch item {
        case .asset(let asset):
            if let resource = PhotoLibrary.primaryResource(for: asset) {
                fileName = resource.originalFilename
                // "fileSize" is a long-standing, widely used key on PHAssetResource.
                if let size = resource.value(forKey: "fileSize") as? Int64 { fileSize = size }
                else if let size = resource.value(forKey: "fileSize") as? Int { fileSize = Int64(size) }
            }
        case .kept(let copy):
            fileName = copy.fileName
            let url = kept.fileURL(for: copy)
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize { fileSize = Int64(size) }
        }

        if let location = item.location,
           let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first {
            let parts = [placemark.name, placemark.locality, placemark.administrativeArea, placemark.country]
                .compactMap { $0 }
            var unique: [String] = []
            for part in parts where !unique.contains(part) { unique.append(part) }
            address = unique.joined(separator: ", ")
        }

        switch item {
        case .asset(let asset):
            exif = await library.exif(for: asset)
        case .kept(let copy):
            if !copy.isVideo { exif = ExifSummary(fileURL: kept.fileURL(for: copy)) }
        }
    }
}
