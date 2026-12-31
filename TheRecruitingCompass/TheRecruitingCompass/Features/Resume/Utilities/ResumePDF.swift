import PDFKit
import SwiftUI

/// Fits a resume on one US Letter page and draws it as a PDF.
@MainActor
enum ResumePDF {
  struct Layout: Equatable {
    let textSize: CGFloat
    /// Below 1 only when even the smallest text is too tall, so nothing is ever cut off.
    let scale: CGFloat
  }

  /// Largest first: the page uses the first size that fits. The same sizes as web, in points.
  static let textSizes: [CGFloat] = [11.25, 10.5, 9.75, 9, 8.25, 7.5, 6.75, 6, 5.25]

  static func layout(_ resume: Resume) -> Layout {
    var height: CGFloat = 0
    for textSize in textSizes {
      height = self.height(resume, textSize: textSize)
      if height <= ResumePage.size.height { return Layout(textSize: textSize, scale: 1) }
    }
    return Layout(textSize: textSizes.last ?? 9, scale: ResumePage.size.height / height)
  }

  static func render(_ resume: Resume) -> Data? {
    let layout = layout(resume)
    let data = NSMutableData()
    var mediaBox = CGRect(origin: .zero, size: ResumePage.size)
    guard let consumer = CGDataConsumer(data: data as CFMutableData),
          let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return nil }
    ImageRenderer(content: ResumeSheet(resume: resume, layout: layout)).render { _, draw in
      context.beginPDFPage(nil)
      draw(context)
      context.endPDFPage()
    }
    context.closePDF()
    guard let document = PDFDocument(data: data as Data), document.pageCount == 1 else { return nil }
    addLinks(resume, to: document)
    return document.dataRepresentation()
  }

  private static func height(_ resume: Resume, textSize: CGFloat) -> CGFloat {
    var height: CGFloat = 0
    ImageRenderer(content: ResumePage(resume: resume, textSize: textSize)).render { size, _ in height = size.height }
    return height
  }

  /// A drawn page has no links of its own, so the video address is made tappable here.
  private static func addLinks(_ resume: Resume, to document: PDFDocument) {
    for row in resume.sections.flatMap(\.rows) {
      guard let url = row.url, let address = row.detail else { continue }
      for line in document.findString(address, withOptions: []).flatMap({ $0.selectionsByLine() }) {
        guard let page = line.pages.first else { continue }
        let link = PDFAnnotation(bounds: line.bounds(for: page), forType: .link, withProperties: nil)
        link.url = url
        page.addAnnotation(link)
      }
    }
  }
}

/// The page at its full paper size, with anything left over staying white.
struct ResumeSheet: View {
  let resume: Resume
  let layout: ResumePDF.Layout

  var body: some View {
    ResumePage(resume: resume, textSize: layout.textSize)
      .scaleEffect(layout.scale, anchor: .topLeading)
      .frame(width: ResumePage.size.width, height: ResumePage.size.height, alignment: .topLeading)
      .background(Color.white)
      .clipped()
  }
}
