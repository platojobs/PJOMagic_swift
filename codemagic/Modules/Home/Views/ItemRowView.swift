import SwiftUI

/// 最近动态行：纯展示的 SwiftUI 叶子视图，不持有状态、不参与导航。
struct ItemRowView: View {
    let item: Item

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.title)
                .font(.headline)
                .foregroundColor(.primary)
                .lineLimit(1)

            Text(item.subtitle)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .lineLimit(2)

            Text(item.timestamp.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
