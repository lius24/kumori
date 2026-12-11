import KumoriCore
import PDFKit
import SwiftUI

/// L("合并为 PDF", "Combine into PDF"): Preview-style sidebar of page thumbnails (drag to reorder) + large preview of the selected page.
struct MergeView: View {
  @Bindable var document: MergeDocument
  let onExport: () -> Void

  @State private var selection: Set<UUID> = []
  @State private var focused: UUID?
  @State private var dropTarget: UUID?
  @State private var dropAtEnd = false

  var body: some View {
    NavigationSplitView {
      sidebar
        .navigationSplitViewColumnWidth(min: 150, ideal: 170, max: 240)
    } detail: {
      detail
    }
    .navigationTitle(L("合并为 PDF", "Combine into PDF"))
    .navigationSubtitle(document.subtitle)
    .toolbar { toolbar }
    .tint(Palette.accentColor)
    .onChange(of: document.pages.map(\.id)) { _, ids in
      selection.formIntersection(ids)
      if let f = focused, !ids.contains(f) { focused = nil }
      if focused == nil { focused = ids.first }
    }
  }

  // MARK: - Sidebar

  private var sidebar: some View {
    ScrollView {
      LazyVStack(spacing: 6) {
        ForEach(Array(document.pages.enumerated()), id: \.element.id) { index, page in
          row(page, number: index + 1)
        }
        Color.clear
          .frame(height: 40)
          .overlay(alignment: .top) { insertionLine.opacity(dropAtEnd ? 1 : 0) }
          .dropDestination(for: String.self) { items, _ in
            move(items, before: nil)
          } isTargeted: { dropAtEnd = $0 }
      }
      .padding(.vertical, 10)
      .padding(.horizontal, 12)
    }
  }

  private func row(_ page: MergeDocument.Page, number: Int) -> some View {
    let isSelected = selection.contains(page.id)
    return VStack(spacing: 4) {
      thumbnailContent(page)
        .frame(width: 110, height: 110)
        .padding(6)
        .background(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(isSelected ? Palette.accentColor.opacity(0.22) : .clear)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(isSelected ? Palette.accentColor : .clear, lineWidth: 2)
        )
      Text("\(number)")
        .font(.caption)
        .foregroundStyle(isSelected ? Palette.accentColor : .secondary)
    }
    .frame(maxWidth: .infinity)
    .contentShape(Rectangle())
    .overlay(alignment: .top) { insertionLine.offset(y: -4).opacity(dropTarget == page.id ? 1 : 0) }
    .onTapGesture { click(page.id) }
    .draggable(page.id.uuidString) {
      thumbnailContent(page).frame(width: 80, height: 80)
    }
    .dropDestination(for: String.self) { items, _ in
      move(items, before: page.id)
    } isTargeted: { dropTarget = $0 ? page.id : (dropTarget == page.id ? nil : dropTarget) }
  }

  @ViewBuilder
  private func thumbnailContent(_ page: MergeDocument.Page) -> some View {
    switch page.state {
    case .ready(let pdfPage):
      PageThumbnail(page: pdfPage, rotation: page.rotation)
    case .loading:
      VStack(spacing: 6) {
        ProgressView().controlSize(.small)
        Text(page.source.lastPathComponent).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
      }
    case .failed(let message):
      VStack(spacing: 4) {
        Image(systemName: "exclamationmark.triangle").foregroundStyle(.secondary)
        Text(message).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(4)
      }
    }
  }

  private var insertionLine: some View {
    Capsule().fill(Palette.accentColor).frame(height: 3)
  }

  /// Click selects one page; ⌘-click toggles; ⇧-click extends from the focused page.
  private func click(_ id: UUID) {
    let flags = NSEvent.modifierFlags
    if flags.contains(.command) {
      if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    } else if flags.contains(.shift), let anchor = focused,
              let a = document.pages.firstIndex(where: { $0.id == anchor }),
              let b = document.pages.firstIndex(where: { $0.id == id }) {
      selection = Set(document.pages[min(a, b)...max(a, b)].map(\.id))
    } else {
      selection = [id]
    }
    focused = id
  }

  /// Dragging a selected page moves the whole selection; otherwise just that page.
  private func move(_ items: [String], before target: UUID?) -> Bool {
    dropTarget = nil
    dropAtEnd = false
    guard let dragged = items.first.flatMap(UUID.init(uuidString:)) else { return false }
    let ids = selection.contains(dragged) ? selection : [dragged]
    let offsets = IndexSet(document.pages.indices.filter { ids.contains(document.pages[$0].id) })
    guard !offsets.isEmpty else { return false }
    let to = target.flatMap { t in document.pages.firstIndex { $0.id == t } } ?? document.pages.count
    withAnimation(.snappy(duration: 0.2)) { document.move(fromOffsets: offsets, toOffset: to) }
    return true
  }

  // MARK: - Detail

  @ViewBuilder
  private var detail: some View {
    if let id = focused, let page = document.pages.first(where: { $0.id == id }), case .ready(let pdfPage) = page.state {
      PagePreview(page: pdfPage, rotation: page.rotation)
        .padding(24)
        .background(Color(nsColor: .underPageBackgroundColor))
    } else {
      ContentUnavailableView(document.isBusy ? L("正在准备页面…", "Preparing pages…") : L("选择左侧的一页来预览", "Select a page on the left to preview it"),
                             systemImage: "doc.richtext")
    }
  }

  // MARK: - Toolbar

  /// Rotate/delete act on the selection, or on the previewed page if nothing is selected.
  private var targetIDs: Set<UUID> { selection.isEmpty ? Set([focused].compactMap { $0 }) : selection }

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    ToolbarItemGroup(placement: .primaryAction) {
      Button { document.rotate(ids: targetIDs, clockwise: false) } label: {
        Label(L("向左旋转", "Rotate Left"), systemImage: "rotate.left")
      }
      .disabled(targetIDs.isEmpty)
      Button { document.rotate(ids: targetIDs, clockwise: true) } label: {
        Label(L("向右旋转", "Rotate Right"), systemImage: "rotate.right")
      }
      .disabled(targetIDs.isEmpty)
      Button { delete() } label: {
        Label(L("删除", "Delete"), systemImage: "trash")
      }
      .keyboardShortcut(.delete, modifiers: [])
      .disabled(targetIDs.isEmpty)

      Picker(L("纸张", "Paper"), selection: $document.paper) {
        ForEach(PaperSize.allCases, id: \.self) { Text($0.title).tag($0) }
      }
      .pickerStyle(.menu)
      .fixedSize()

      Picker(L("导出方式", "Export As"), selection: $document.mode) {
        ForEach(MergeDocument.ExportMode.allCases, id: \.self) { Text($0.title).tag($0) }
      }
      .pickerStyle(.menu)
      .fixedSize()

      Button(L("导出…", "Export…"), action: onExport)
        .buttonStyle(.borderedProminent)
        .disabled(document.isBusy || !document.hasReadyPages)
    }
  }

  private func delete() {
    let ids = targetIDs
    let next = document.pages.firstIndex { ids.contains($0.id) }
    withAnimation(.snappy(duration: 0.2)) { document.remove(ids: ids) }
    selection = []
    if let next, !document.pages.isEmpty { focused = document.pages[min(next, document.pages.count - 1)].id }
  }
}
