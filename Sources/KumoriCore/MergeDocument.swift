import Foundation
import Observation
import PDFKit

/// The page list behind the "合并为 PDF" window: one entry per output page, in output order.
@MainActor @Observable
public final class MergeDocument {
  public struct Page: Identifiable {
    public let id: UUID
    public let source: URL
    public let sourcePageIndex: Int
    /// Extra clockwise rotation chosen in the window: 0, 90, 180 or 270.
    public var rotation: Int
    public var state: State
  }

  public enum State {
    case loading
    case ready(PDFPage)
    case failed(String)
  }

  public enum ExportMode: String, CaseIterable, Sendable {
    case single, perFile
    public var title: String {
      switch self {
      case .single: L("合成一个 PDF", "One PDF")
      case .perFile: L("每个文件各一个 PDF", "One PDF per File")
      }
    }
  }

  public let inputs: [DropInput]
  public private(set) var pages: [Page] = []
  public var paper: PaperSize = .letter
  public var mode: ExportMode = .single
  /// Documents that had to use the system renderer because Word failed.
  public private(set) var fallbackSources: [URL] = []

  @ObservationIgnored private let converter: ImageConverter
  @ObservationIgnored private let documents: any DocumentPDFExporting
  /// Keeps source PDFs alive while their pages are shown.
  @ObservationIgnored private var openDocuments: [PDFDocument] = []

  public init(inputs: [DropInput], converter: ImageConverter = .init(), documents: any DocumentPDFExporting = WordExporter()) {
    self.inputs = inputs
    self.converter = converter
    self.documents = documents
  }

  public var isBusy: Bool { pages.contains { if case .loading = $0.state { true } else { false } } }

  private var readyPageCount: Int { pages.filter { if case .ready = $0.state { true } else { false } }.count }

  public var hasReadyPages: Bool { readyPageCount > 0 }

  public var subtitle: String { mergeSubtitle(pages: readyPageCount, files: inputs.count) }

  /// PDFs appear immediately; images and documents show a loading placeholder until prepared. Image decoding
  /// runs off the main thread so the window and Kumori's drag monitors stay responsive.
  public func load() async {
    var images: [(UUID, DropInput)] = []
    var placeholders: [(UUID, DropInput)] = []
    for input in inputs {
      switch input.format {
      case _ where input.format.isImage:
        let placeholder = page(input.url, 0, .loading)
        pages.append(placeholder)
        images.append((placeholder.id, input))
      case .pdf:
        if let pdf = PDFDocument(url: input.url), pdf.pageCount > 0 {
          openDocuments.append(pdf)
          for i in 0..<pdf.pageCount { if let p = pdf.page(at: i) { pages.append(page(input.url, i, .ready(p))) } }
        } else {
          pages.append(page(input.url, 0, .failed(ConversionError.unreadable(input.url).localizedDescription)))
        }
      default:
        let placeholder = page(input.url, 0, .loading)
        pages.append(placeholder)
        placeholders.append((placeholder.id, input))
      }
    }
    for (id, input) in images { await prepareImage(placeholder: id, input: input) }
    for (id, input) in placeholders { await expandDocument(placeholder: id, input: input) }
  }

  private func prepareImage(placeholder id: UUID, input: DropInput) async {
    let converter = self.converter
    let state: State
    do {
      let data = try await Task.detached { try PDFMaker.imagePageData(source: input.url, converter: converter) }.value
      guard let pdf = PDFDocument(data: data), let p = pdf.page(at: 0) else { throw ConversionError.unreadable(input.url) }
      openDocuments.append(pdf)   // a PDFPage must keep its document alive
      state = .ready(p)
    } catch {
      state = .failed(error.localizedDescription)
    }
    if let index = pages.firstIndex(where: { $0.id == id }) { pages[index].state = state }
  }

  private func expandDocument(placeholder id: UUID, input: DropInput) async {
    let tmp = FileManager.default.temporaryDirectory.appending(path: "kumori-\(UUID().uuidString).pdf")
    defer { try? FileManager.default.removeItem(at: tmp) }
    let outcome: Result<[Page], Error>
    do {
      let quality = try await documents.exportPDF(input.url, to: tmp)
      if quality == .fallback { fallbackSources.append(input.url) }
      guard let data = try? Data(contentsOf: tmp), let pdf = PDFDocument(data: data), pdf.pageCount > 0 else {
        throw ConversionError.unreadable(input.url)
      }
      openDocuments.append(pdf)
      outcome = .success((0..<pdf.pageCount).compactMap { i in pdf.page(at: i).map { page(input.url, i, .ready($0)) } })
    } catch {
      outcome = .failure(error)
    }
    guard let index = pages.firstIndex(where: { $0.id == id }) else { return }  // removed while loading
    switch outcome {
    case .success(let expanded): pages.replaceSubrange(index...index, with: expanded)
    case .failure(let error): pages[index].state = .failed(error.localizedDescription)
    }
  }

  private func page(_ source: URL, _ index: Int, _ state: State) -> Page {
    Page(id: UUID(), source: source, sourcePageIndex: index, rotation: 0, state: state)
  }

  // MARK: - Editing

  public func move(fromOffsets offsets: IndexSet, toOffset: Int) {
    let moving = offsets.map { pages[$0] }
    var rest = pages.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
    let insertAt = toOffset - offsets.filter { $0 < toOffset }.count
    rest.insert(contentsOf: moving, at: min(max(insertAt, 0), rest.count))
    pages = rest
  }

  public func remove(ids: Set<UUID>) {
    pages.removeAll { ids.contains($0.id) }
  }

  public func rotate(ids: Set<UUID>, clockwise: Bool) {
    for i in pages.indices where ids.contains(pages[i].id) {
      pages[i].rotation = (pages[i].rotation + (clockwise ? 90 : 270)) % 360
    }
  }

  // MARK: - Export

  /// Writes every ready page, in order, with rotation and paper applied, to one PDF.
  public func exportSingle(to url: URL) throws {
    let out = PDFDocument()
    for p in pages { if let page = outputPage(p) { out.insert(page, at: out.pageCount) } }
    guard out.pageCount > 0, out.write(to: url) else { throw ConversionError.writeFailed(url) }
  }

  /// One PDF per source file (pages keep their current order), next to the source. Never overwrites.
  public func exportPerFile() throws -> [URL] {
    var order: [URL] = []
    var groups: [URL: PDFDocument] = [:]
    for p in pages {
      guard let page = outputPage(p) else { continue }
      if groups[p.source] == nil { order.append(p.source); groups[p.source] = PDFDocument() }
      groups[p.source]!.insert(page, at: groups[p.source]!.pageCount)
    }
    let destinations = plannedOutputs(for: order, fileExtension: "pdf", isTaken: fileExists)
    var written: [URL] = []
    for (source, dest) in zip(order, destinations) {
      let temp = temporarySibling(of: dest)
      defer { try? FileManager.default.removeItem(at: temp) }
      guard groups[source]!.write(to: temp) else { throw ConversionError.writeFailed(dest) }
      written.append(try commitExclusive(temp, to: dest))
    }
    return written
  }

  private func outputPage(_ p: Page) -> PDFPage? {
    guard case .ready(let pdfPage) = p.state else { return nil }
    let fitted = PDFMaker.fittedPage(pdfPage, paper: paper)
    let copy = (fitted === pdfPage ? pdfPage.copy() as? PDFPage : fitted) ?? fitted
    copy.rotation = (copy.rotation + p.rotation) % 360
    return copy
  }
}

/// The merge window's subtitle: "5 页 · 来自 3 个文件" / "5 pages · from 3 files".
func mergeSubtitle(pages: Int, files: Int) -> String {
  L("\(pages) 页 · 来自 \(files) 个文件", "\(plural(pages, "page", "pages")) · from \(plural(files, "file", "files"))")
}
