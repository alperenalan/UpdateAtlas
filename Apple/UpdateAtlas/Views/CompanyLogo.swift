import SwiftUI

/// Company marks are drawn as initials: bundling third-party logos in a public build needs
/// each owner's permission.
struct CompanyLogo: View {
    let name: String

    var body: some View {
        Group {
            if let symbol = InventoryBrand.symbolName(for: name) {
                Image(systemName: symbol)
            } else {
                Text(String(name.prefix(1)))
                    .font(.caption.weight(.semibold))
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}
