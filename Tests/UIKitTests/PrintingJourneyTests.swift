import Foundation
import Rasterizer
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PrintingJourneyTests {
        @Test func pdfCropsCoverageAndEmbedsItsAlphaAsASoftMask() {
            let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 6, height: 5))
            let data = renderer.pdfData { context in
                context.beginPage()
                let ink = Rasterizer.Color(r: 1, g: 0, b: 0, a: 1)
                var mask = CoverageMask(width: 6, height: 5)
                context.cgContext.composite(mask, color: ink)
                mask.minY = 1
                mask.maxY = 2
                mask.values[1 * 6 + 2] = 0.5
                mask.values[2 * 6 + 4] = 1
                context.cgContext.composite(mask, color: ink)
            }
            let pdf = String(decoding: data, as: UTF8.self)
            #expect(pdf.components(separatedBy: "/Subtype /Image").count == 3)
            #expect(pdf.contains("/Width 3 /Height 2 /ColorSpace /DeviceGray"))
            #expect(pdf.contains("/Width 3 /Height 2 /ColorSpace /DeviceRGB"))
            #expect(pdf.contains("/SMask "))
        }

        @Test func archiveAndCopyPreservePrintSettingsWithoutSharingChanges() throws {
            let settings = UIPrintInfo(dictionary: ["jobName": "Schedule", "printerID": "lobby",
                                                    "outputType": UIPrintInfo.OutputType.grayscale.rawValue,
                                                    "orientation": UIPrintInfo.Orientation.landscape.rawValue,
                                                    "duplex": UIPrintInfo.Duplex.longEdge.rawValue])
            let snapshot = try #require(settings.copy(with: nil) as? UIPrintInfo)
            settings.jobName = "Revised"
            #expect(snapshot.jobName == "Schedule" && snapshot.printerID == "lobby")
            let destination = UIPrinterDestination(url: try #require(URL(string: "ipp://example.org/lobby")))
            destination.displayName = "Lobby printer"
            destination.txtRecord = Data([7, 2])
            let archive = NSKeyedArchiver(requiringSecureCoding: false)
            for (key, value) in snapshot.dictionaryRepresentation {
                if let name = key as? String {
                    if let integer = value as? Int { archive.encode(integer, forKey: name) }
                    else { archive.encode(value, forKey: name) }
                }
            }
            archive.encode(destination.url.absoluteString, forKey: "url")
            archive.encode(destination.displayName, forKey: "displayName")
            archive.encode(destination.txtRecord, forKey: "txtRecord")
            archive.finishEncoding()
            let decoder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
            decoder.requiresSecureCoding = false
            defer { decoder.finishDecoding() }
            let decoded = try #require(UIPrintInfo(coder: decoder))
            let restored = try #require(UIPrinterDestination(coder: decoder))
            #expect(decoded.orientation == .landscape && decoded.outputType == .grayscale)
            #expect(decoded.duplex == .longEdge && decoded.jobName == "Schedule" && decoded.printerID == "lobby")
            #expect(restored.url == destination.url && restored.displayName == destination.displayName)
            #expect(restored.txtRecord == destination.txtRecord)
        }

        @Test func paginatingTextAndMarkupProducesANavigableDocument() throws {
            useTestFonts()
            let intro = UISimpleTextPrintFormatter()
            intro.text = "City guide"
            let directions = UIMarkupTextPrintFormatter()
            directions.markupText = "<p>Walk to the station</p>"
            directions.startPage = 1
            let placeholder = UIPrintFormatter()
            let document = UIPrintPageRenderer()
            document.headerHeight = 12
            document.footerHeight = 16
            document.printFormatters = [intro, directions, placeholder]
            #expect(document.printFormatters?.count == 3 && intro.printPageRenderer === document)
            #expect(intro.text == "City guide" && placeholder.pageCount == 0 && placeholder.requiresMainThread)
            #expect(document.currentRenderingQuality(forRequested: .best) == .best)
            #expect(document.numberOfPages == 2)
            let paper = UIPrintPaper.bestPaper(forPageSize: document.printableRect.size, withPapersFrom: UIPrintPaper.standard)
            #expect(paper.printRect() == paper.printableRect)
            #expect(UIGraphicsPDFRenderer.rendererContextClass() == UIGraphicsPDFRendererContext.self)
            #expect(!UIGraphicsPDFRenderer().allowsImageOutput)
            let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
            defer { try? FileManager.default.removeItem(at: target) }
            let renderer = UIGraphicsPDFRenderer(bounds: document.paperRect)
            let link = CGRect(x: 20, y: 30, width: 60, height: 24)
            try renderer.writePDF(to: target) { context in
                context.beginPage()
                document.drawPage(at: 0, in: document.printableRect)
                placeholder.draw(in: link, forPageAt: 0)
                context.setDestinationWithName("station", for: link)
                context.beginPage()
                context.addDestination(withName: "station", at: link.origin)
                document.drawPage(at: 1, in: document.printableRect)
            }
            let data = try Data(contentsOf: target)
            let pdf = String(decoding: data, as: UTF8.self)
            #expect(UIPrintInteractionController.canPrint(data))
            #expect(pdf.contains("/Count 2") && pdf.contains("/Dest (station)") && pdf.contains("/Dests"))
            document.printFormatters = nil
            #expect(intro.printPageRenderer == nil && document.numberOfPages == 0)
        }

        @Test func contextFunctionsPersistExternalLinksAndPageTargets() throws {
            let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
            defer { try? FileManager.default.removeItem(at: target) }
            let site = try #require(URL(string: "https://example.org/map"))
            let bounds = CGRect(x: 0, y: 0, width: 250, height: 300)
            let rect = CGRect(x: 50, y: 10, width: 60, height: 30)
            let opened = UIGraphicsBeginPDFContextToFile(target.path, bounds, nil)
            try #require(opened)
            UIGraphicsBeginPDFPage()
            UIGraphicsSetPDFContextDestinationForRect("map", rect)
            UIGraphicsBeginPDFPage()
            UIGraphicsAddPDFContextDestinationAtPoint("map", rect.origin)
            UIGraphicsSetPDFContextURLForRect(site, rect)
            UIGraphicsEndPDFContext()
            let pdf = String(decoding: try Data(contentsOf: target), as: UTF8.self)
            #expect(pdf.contains("/Count 2") && pdf.contains("/Dest (map)") && pdf.contains("/XYZ"))
            #expect(pdf.contains("/URI (https://example.org/map)"))
        }

        @Test func emptyJobAndUnsupportedPrinterPickerNeverPresent() {
            let printer = UIPrinter()
            #expect(UIPrinterDestination().url == printer.url)
            #expect(printer.displayLocation == nil && printer.makeAndModel == nil)
            #expect(!printer.supportsColor && !printer.supportsDuplex && printer.supportedJobTypes == .unknown)
            let picker = UIPrinterPickerController()
            let anchor = UIBarButtonItem()
            let view = UIView()
            #expect(!picker.present(from: anchor, animated: false))
            #expect(!picker.present(from: .zero, in: view, animated: false))
            picker.dismiss(animated: false)
            #expect(picker.selectedPrinter == nil)
            let job = UIPrintInteractionController()
            var errors: [UIPrintError.Code] = []
            let completion: UIPrintInteractionController.CompletionHandler = { _, completed, error in
                if !completed, let failure = error as? UIPrintError { errors.append(failure.code) }
            }
            #expect(!job.present(from: anchor, animated: false, completionHandler: completion))
            #expect(!job.present(from: .zero, in: view, animated: false, completionHandler: completion))
            job.dismiss(animated: false)
            let expected = UIPrintInteractionController.isPrintingAvailable ? UIPrintError.noContent : UIPrintError.notAvailable
            #expect(errors == [expected, expected])
            let codes = [UIPrintError.notAvailable, UIPrintError.noContent, UIPrintError.unknownImageFormat, UIPrintError.jobFailed]
            #expect(codes.map { UIPrintError($0).errorCode } == [1, 2, 3, 4])
        }
    }
}

extension SharedStateTests.PrintingJourneyTests {
    private final class GenericDocument: UIGraphicsPDFRenderer {
        override var format: UIGraphicsRendererFormat { UIGraphicsRendererFormat() }
    }

    @Test func customPaperSizeReplacesTheDefaultAndPagesWithoutFormattersStillRender() {
        let page = CGRect(x: 0, y: 0, width: 140, height: 90)
        let renderer = GenericDocument(bounds: page)
        let pages = UIPrintPageRenderer()
        let pdf = renderer.pdfData { context in
            #expect(context.pdfContextBounds == .zero)
            context.beginPage(withBounds: page, pageInfo: [:])
            #expect(context.pdfContextBounds == page)
            pages.drawPage(at: 0, in: page)
            context.fill(CGRect(x: 2, y: 2, width: 14, height: 7))
        }
        #expect(pages.printFormattersForPage(at: 0) == nil)
        #expect(String(decoding: pdf.prefix(5), as: UTF8.self) == "%PDF-")
    }

    @Test func pageExtractionMovesAnInlineBadgeWithItsParagraphAndClipsItsBorder() throws {
        useTestFonts()
        let font = UIFont.systemFont(ofSize: 15)
        let text = NSMutableAttributedString(string: "First line\n", attributes: [.font: font])
        let attachment = NSTextAttachment()
        attachment.bounds = CGRect(x: 0, y: 0, width: 17, height: 13)
        attachment.image = .checkmark
        let start = text.length
        text.append(NSAttributedString(attachment: attachment))
        text.append(NSAttributedString(string: " Confirmed"))
        let paragraph = NSMutableParagraphStyle()
        let box = NSTextBlock()
        box.setWidth(2, type: .absolute, for: .border)
        box.backgroundColor = .green
        paragraph.textBlocks = [box]
        text.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: start, length: text.length - start))
        let block = _Text.textKitLayout(text, width: 280, maximumLines: 0, defaultFont: font, defaultColor: .black,
                                        alignment: nil, lineBreakMode: nil)
        let index = try #require(block.layout.lines.firstIndex { $0.utf16Range.contains(start) })
        try #require(index > 0)
        let earlier = UISimpleTextPrintFormatter._page(of: block, lines: 0..<index)
        let later = UISimpleTextPrintFormatter._page(of: block, lines: index..<(index + 1))
        let empty = UISimpleTextPrintFormatter._page(of: block, lines: 0..<0)
        #expect(earlier.attachments.isEmpty && empty.attachments.isEmpty)
        #expect(empty.layout.size.y == 0 && empty.decorations.isEmpty)
        let badge = try #require(later.attachments.first)
        let original = try #require(block.attachments.first)
        #expect(badge.index == start && badge.object === attachment)
        #expect(badge.frame.minY == original.frame.minY - CGFloat(block.layout.lines[index].origin.y))
        #expect(later.layout.lines.first?.origin.y == 0)
        #expect(!later.decorations.isEmpty)
        #expect(later.decorations.allSatisfy { $0.frame.minY >= 0 && $0.frame.maxY <= CGFloat(later.layout.size.y) + 0.01 })
    }

    @Test func printFormattersReadUnstyledTextAndTrailingMarkupWithoutChangingTheEditor() {
        useTestFonts()
        let text = UITextView()
        text.font = nil
        text.attributedText = NSAttributedString(string: "Platform two")
        let view = UIViewPrintFormatter(_view: text)
        let markup = UIMarkupTextPrintFormatter(markupText: "<b>Platform</b> two")
        let pages = UIPrintPageRenderer()
        pages.addPrintFormatter(view, startingAtPageAt: 0)
        pages.addPrintFormatter(markup, startingAtPageAt: 1)
        #expect(pages.numberOfPages == 2)
        #expect(text.font == nil && text.text == "Platform two")
        markup.markupText = nil
        #expect(markup.pageCount == 0)
    }
}
