import PDFKit
import SwiftUI

/// Large single-page preview (right side), showing the page with the window's extra rotation applied.
struct PagePreview: NSViewRepresentable {
  let page: PDFPage
  let rotation: Int

  func makeNSView(context: Context) -> PDFView {
    let view = PDFView()
    view.displayMode = .singlePage
    view.autoScales = true
    view.displaysPageBreaks = false
    view.backgroundColor = .clear
    return view
  }

  func updateNSView(_ view: PDFView, context: Context) {
    guard let copy = page.copy() as? PDFPage else { return }
    copy.rotation = (copy.rotation + rotation) % 360
    let doc = PDFDocument()
    doc.insert(copy, at: 0)
    view.document = doc
    view.autoScales = true
  }
}

/// Sidebar thumbnail, rendered once per page and rotated for display.
struct PageThumbnail: View {
  let page: PDFPage
  let rotation: Int
  @State private var image: NSImage?

  var body: some View {
    ZStack {
      if let image {
        Image(nsImage: image)
          .resizable()
          .aspectRatio(contentMode: .fit)
          .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
          .rotationEffect(.degrees(Double(rotation)))
          .animation(.snappy(duration: 0.2), value: rotation)
      }
    }
    .task(id: ObjectIdentifier(page)) {
      image = page.thumbnail(of: NSSize(width: 240, height: 240), for: .mediaBox)
    }
  }
}
