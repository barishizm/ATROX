@testable import DesignSystem
import Foundation
import Testing

@Suite struct PaletteTests {
    static let palettes: [(String, Palette)] = [("dark", .dark), ("light", .light)]

    @Test func contrastMath() {
        let white = RGB(hex: 0xFFFFFF), black = RGB(hex: 0x000000)
        #expect(abs(RGB.contrast(white, black) - 21) < 1e-9)
        #expect(abs(RGB.contrast(white, white) - 1) < 1e-9)
        // Known reference: #767676 on white is ~4.54:1
        #expect(abs(RGB.contrast(RGB(hex: 0x767676), white) - 4.54) < 0.01)
    }

    @Test(arguments: palettes) func textMeetsAAOnEverySurface(name: String, p: Palette) {
        for surface in [p.background, p.surface, p.surfaceRaised] {
            for text in [p.textPrimary, p.textSecondary, p.textTertiary] {
                #expect(RGB.contrast(text, surface) >= 4.5, "\(name) text \(text) on \(surface)")
            }
        }
    }

    @Test(arguments: palettes) func accentAndOnAccentMeetAA(name: String, p: Palette) {
        #expect(RGB.contrast(p.onAccent, p.accentFill) >= 4.5, "\(name) onAccent/accentFill")
        for surface in [p.background, p.surface, p.surfaceRaised] {
            #expect(RGB.contrast(p.accent, surface) >= 4.5, "\(name) accent on \(surface)")
        }
    }

    @Test(arguments: palettes) func highlightAndOnHighlightMeetAA(name: String, p: Palette) {
        #expect(RGB.contrast(p.onHighlight, p.highlightFill) >= 4.5, "\(name) onHighlight/highlightFill")
        for surface in [p.background, p.surface, p.surfaceRaised] {
            #expect(RGB.contrast(p.highlight, surface) >= 4.5, "\(name) highlight on \(surface)")
        }
    }

    /// The words of the streak and of XP, and the numbers on the flame's days, on every surface.
    @Test(arguments: palettes) func flameAndXPMeetAA(name: String, p: Palette) {
        #expect(RGB.contrast(p.onHighlight, p.flameFill) >= 4.5, "\(name) onHighlight/flameFill")
        #expect(RGB.contrast(p.onHighlight, p.iceFill) >= 4.5, "\(name) onHighlight/iceFill")
        for surface in [p.background, p.surface, p.surfaceRaised] {
            #expect(RGB.contrast(p.flame, surface) >= 4.5, "\(name) flame on \(surface)")
            #expect(RGB.contrast(p.ice, surface) >= 4.5, "\(name) ice on \(surface)")
            #expect(RGB.contrast(p.xp, surface) >= 4.5, "\(name) xp on \(surface)")
        }
        #expect(p.xp != p.water)
    }

    /// KARARLAR 16k: a white action on the dark ground, an ink one on the light, brass for what is earned.
    @Test func brandColorsAreExact() {
        #expect(Palette.dark.background == RGB(hex: 0x000000))
        #expect(Palette.light.textPrimary == RGB(hex: 0x171717))
        #expect(Palette.dark.accentFill == RGB(hex: 0xFFFFFF))
        #expect(Palette.light.accentFill == RGB(hex: 0x111111))
        for p in [Palette.dark, Palette.light] {
            #expect(p.highlightFill == RGB(hex: 0xE6C36B))
            #expect(p.onHighlight == RGB(hex: 0x171717))
        }
    }

    @Test(arguments: palettes) func statusAndLevelColorsReadableAsTextOnSurface(name: String, p: Palette) {
        for c in [p.success, p.warning, p.error] + p.levels {
            #expect(RGB.contrast(c, p.surface) >= 4.5, "\(name) \(c) on surface")
        }
    }

    @Test(arguments: palettes) func tintedChipsMeetAA(name: String, p: Palette) {
        let tints = [p.accent, p.highlight, p.success, p.warning, p.error, p.textSecondary] + p.levels
        for tint in tints {
            let chipBackground = tint.blended(over: p.background, alpha: TagChip.tintOpacity)
            #expect(RGB.contrast(tint, chipBackground) >= 4.5, "\(name) chip \(tint)")
        }
    }

    @Test(arguments: palettes) func levelColorsAreDistinctAndComplete(name: String, p: Palette) {
        #expect(p.levels.count == ScoreLevel.allCases.count)
        #expect(Set(p.levels.map { "\($0.r),\($0.g),\($0.b)" }).count == p.levels.count)
    }

    @Test(arguments: palettes) func surfacesAreLayeredByElevation(name: String, p: Palette) {
        // Dark: higher layers lighter. Light: surface (white) is the top, background the base.
        let l = [p.background, p.surface, p.surfaceRaised, p.surfaceOverlay].map(\.relativeLuminance)
        if name == "dark" {
            #expect(l == l.sorted())
        } else {
            #expect(l[1] > l[0] && l[2] < l[1] && l[3] < l[2])
        }
    }
}

@Suite struct NutritionPaletteTests {
    static let foreground: [(String, NutritionPalette.Pair)] = [
        ("green", NutritionPalette.green), ("water", NutritionPalette.water),
        ("protein", NutritionPalette.protein), ("carbs", NutritionPalette.carbs), ("fat", NutritionPalette.fat)
    ]

    /// Block and macro colours are used as text and icons on cards, so they hold AA there.
    @Test(arguments: foreground) func readableOnSurfaces(name: String, pair: NutritionPalette.Pair) {
        for surface in [Palette.dark.background, Palette.dark.surface, Palette.dark.surfaceRaised] {
            #expect(RGB.contrast(pair.dark, surface) >= 4.5, "dark \(name) on \(surface)")
        }
        for surface in [Palette.light.surface, Palette.light.surfaceRaised] {
            #expect(RGB.contrast(pair.light, surface) >= 4.5, "light \(name) on \(surface)")
        }
    }

    /// The diary's action buttons put ink on the dark-mode block colours.
    @Test func inkHoldsOnBlockFills() {
        for fill in [NutritionPalette.green.dark, NutritionPalette.water.dark, Palette.dark.highlightFill] {
            #expect(RGB.contrast(Palette.dark.onHighlight, fill) >= 4.5, "ink on \(fill)")
        }
    }

    /// The bin of a swiped row is white; it stood on the white tint of the app and could not be seen.
    @Test func theBinOfASwipedRowStandsOut() {
        #expect(RGB.contrast(Palette.light.error, RGB(hex: 0xFFFFFF)) >= 4.5)
        #expect(RGB.contrast(Palette.light.error, Palette.dark.surface) >= 1.8, "the red shape itself on the dark card")
    }
}
