import SwiftUI
import Photos
import MapKit
import CoreLocation

struct InfoSheet: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @Environment(\.dismiss) private var dismiss

    let asset: PHAsset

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
                        Text("\(Format.day(asset.creationDate)) at \(Format.time(asset.creationDate))")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    let tags = tagStore.tags(for: asset.localIdentifier)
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

                if let exif, exif.camera != nil || exif.settingsLine != nil {
                    Section("Camera") {
                        if let camera = exif.camera { row("Device", camera) }
                        if let lens = exif.lens { row("Lens", lens) }
                        if let line = exif.settingsLine { row("Settings", line) }
                    }
                }

                Section("Details") {
                    row("Type", typeDescription)
                    row("Dimensions", "\(asset.pixelWidth) × \(asset.pixelHeight)")
                    row("Resolution", String(format: "%.1f MP", Double(asset.pixelWidth * asset.pixelHeight) / 1_000_000))
                    if asset.mediaType == .video { row("Duration", Format.duration(asset.duration)) }
                    if let fileSize { row("File Size", Format.bytes(fileSize)) }
                    if let modified = asset.modificationDate, modified != asset.creationDate {
                        row("Modified", "\(Format.day(modified)) \(Format.time(modified))")
                    }
                }

                if let location = asset.location {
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
                TagEditorView(ids: [asset.localIdentifier]).environmentObject(tagStore)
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

    private var typeDescription: String {
        let sub = asset.mediaSubtypes
        if sub.contains(.photoScreenshot) { return "Screenshot" }
        if sub.contains(.photoLive) { return "Live Photo" }
        if sub.contains(.photoPanorama) { return "Panorama" }
        if sub.contains(.photoDepthEffect) { return "Portrait" }
        if sub.contains(.videoHighFrameRate) { return "Slo-mo Video" }
        if sub.contains(.videoTimelapse) { return "Time-lapse" }
        switch asset.mediaType {
        case .video: return "Video"
        case .audio: return "Audio"
        default: return "Photo"
        }
    }

    private func load() async {
        if let resource = PhotoLibrary.primaryResource(for: asset) {
            fileName = resource.originalFilename
            // "fileSize" is a long-standing, widely used key on PHAssetResource.
            if let size = resource.value(forKey: "fileSize") as? Int64 { fileSize = size }
            else if let size = resource.value(forKey: "fileSize") as? Int { fileSize = Int64(size) }
        }
        if let location = asset.location,
           let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first {
            let parts = [placemark.name, placemark.locality, placemark.administrativeArea, placemark.country]
                .compactMap { $0 }
            var unique: [String] = []
            for part in parts where !unique.contains(part) { unique.append(part) }
            address = unique.joined(separator: ", ")
        }
        exif = await library.exif(for: asset)
    }
}
