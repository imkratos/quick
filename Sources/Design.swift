import AppKit
import SwiftUI

enum QuickLayout {
    static let pageInset: CGFloat = 24
    static let spacing: CGFloat = 12
    static let iconSize: CGFloat = 22
    static let switcherCorner: CGFloat = 24
}

extension Entry {
    var icon: NSImage {
        let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    func matches(_ query: String) -> Bool {
        query.isEmpty || name.localizedStandardContains(query) || key.localizedStandardContains(query)
    }
}

struct AppName: View {
    let entry: Entry

    var body: some View {
        Label {
            Text(entry.name).lineLimit(1).truncationMode(.middle)
        } icon: {
            Image(nsImage: entry.icon)
                .resizable()
                .frame(width: QuickLayout.iconSize, height: QuickLayout.iconSize)
                .accessibilityHidden(true)
        }
        .help(entry.name)
    }
}

struct EmptyList: View {
    let title: String
    let symbol: String
    var detail: String? = nil

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title).font(.headline)
            if let detail {
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(QuickLayout.pageInset)
    }
}
