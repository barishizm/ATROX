@testable import DesignSystem
import Testing

struct FigureTextTests {
    private func cut(_ text: String) -> [String] {
        FigureText.runs(of: text).map { $0.isUnit ? "(\($0.text))" : $0.text }
    }

    @Test func unitsStandApartFromTheirDigits() {
        #expect(cut("1 sa 04 dk") == ["1 ", "(sa)", " 04 ", "(dk)"])
        #expect(cut("102.776 kg") == ["102.776 ", "(kg)"])
        #expect(cut("1h 04m") == ["1", "(h)", " 04", "(m)"])
        #expect(cut("62,5 kg × 8") == ["62,5 ", "(kg)", " × 8"])
    }

    @Test func aFigureWithoutUnitAndAWordStayWhole() {
        #expect(cut("%49") == ["%49"])
        #expect(cut("4/4") == ["4/4"])
        #expect(cut("Bacaklar") == ["Bacaklar"])
        #expect(cut("—") == ["—"])
        #expect(cut("") == [""])
    }
}
