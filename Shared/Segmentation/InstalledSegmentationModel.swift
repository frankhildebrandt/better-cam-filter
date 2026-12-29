import Foundation

struct InstalledSegmentationModel: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let catalogID: String?
    let name: String
    let modelURL: URL

    /// Old catalogs may disappear while an installed copy is still usable.
    var currentCatalogID: String? {
        guard let catalogID, SegmentationModelCatalog.models.contains(where: { $0.id == catalogID }) else { return nil }
        return catalogID
    }
}
