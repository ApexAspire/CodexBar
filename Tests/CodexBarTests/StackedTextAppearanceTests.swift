import AppKit
import Testing
@testable import CodexBar

@MainActor
struct StackedTextAppearanceTests {
    private func resolved(app: NSAppearance.Name, menuBar: NSAppearance.Name) throws -> NSAppearance {
        try StatusItemController.stackedTextAppearance(
            application: #require(NSAppearance(named: app)),
            menuBar: #require(NSAppearance(named: menuBar)))
    }

    /// Mean brightness of the opaque text pixels, right of the brand mark and severity dots.
    private func textBrightness(_ appearance: NSAppearance) throws -> CGFloat {
        let image = StackedTextStatusView.renderedImage(
            for: .init(
                provider: .codex,
                sessionText: "S:50%",
                weeklyText: "W:50%",
                sessionSeverity: .normal,
                weeklySeverity: .normal),
            appearance: appearance)
        let rep = try #require(image.representations.first as? NSBitmapImageRep)
        var samples: [CGFloat] = []
        for x in 54..<rep.pixelsWide {
            for y in 0..<rep.pixelsHigh {
                guard let color = rep.colorAt(x: x, y: y), color.alphaComponent > 0.6 else { continue }
                samples.append(color.redComponent)
            }
        }
        try #require(!samples.isEmpty)
        return samples.reduce(0, +) / CGFloat(samples.count)
    }

    @Test
    func `light mode with a dark menu bar draws white text`() throws {
        let appearance = try self.resolved(app: .aqua, menuBar: .vibrantDark)
        #expect(appearance.name == .darkAqua)
        #expect(try self.textBrightness(appearance) > 0.8)
    }

    @Test
    func `light mode with a light menu bar draws dark text`() throws {
        let appearance = try self.resolved(app: .aqua, menuBar: .vibrantLight)
        #expect(appearance.name == .aqua)
        #expect(try self.textBrightness(appearance) < 0.2)
    }

    @Test
    func `dark mode stays white before the button joins the menu bar`() throws {
        #expect(try self.resolved(app: .darkAqua, menuBar: .aqua).name == .darkAqua)
    }
}
