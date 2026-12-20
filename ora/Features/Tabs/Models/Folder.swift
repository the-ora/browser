import Foundation
import SwiftData

// MARK: - Folder

/// A folder of pinned tabs in a space's sidebar (the-ora/browser#182).
///
/// The entity was already part of the store (through `TabContainer.folders`),
/// so `order` and `tabs` are new: `order` has a default and `tabs` is an
/// optional to-one on the tab side, which keeps the change a lightweight
/// migration.
@Model
class Folder: ObservableObject, Identifiable {
    var id: UUID
    var name: String
    /// Expanded in the sidebar; stored so a folder stays collapsed across launches.
    var isOpened: Bool
    /// Place among the space's folders, highest first, like tabs.
    var order: Int = 0

    /// Deleting a folder only takes its tabs out of it: they stay pinned.
    @Relationship(deleteRule: .nullify, inverse: \Tab.folder) var tabs: [Tab] = []
    @Relationship(inverse: \TabContainer.folders) var container: TabContainer

    init(
        id: UUID = UUID(),
        name: String,
        isOpened: Bool = true,
        order: Int = 0,
        container: TabContainer
    ) {
        self.id = id
        self.name = name
        self.isOpened = isOpened
        self.order = order
        self.container = container
    }
}
