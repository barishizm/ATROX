import Testing

@testable import ATROX

struct ProfileFiguresTests {
    @Test func timeIsWrittenInHoursOnceOneIsFull() {
        #expect(ProfileFigures.time(3_599).value == 60 && !ProfileFigures.time(3_540).isHours)
        #expect(ProfileFigures.time(3_540).value == 59)
        #expect(ProfileFigures.time(3_600).isHours && ProfileFigures.time(3_600).value == 1)
        #expect(ProfileFigures.time(201_600).value == 56)
        #expect(ProfileFigures.time(-5).value == 0)
    }
}
