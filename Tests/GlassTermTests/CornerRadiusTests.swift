import AppKit
import Testing

@testable import GlassTerm

struct CornerRadiusTests {
  private func resolved(override: CGFloat?, system: CGFloat?) -> CGFloat {
    GlassContainer.resolvedCornerRadius(override: override, system: system, fallback: 12)
  }

  @Test func overrideWinsEvenWithAValidSystemValue() {
    #expect(resolved(override: 30, system: 16) == 30)
    #expect(resolved(override: 30, system: nil) == 30)
  }

  @Test func systemValueIsUsedWhenWithinRange() {
    #expect(resolved(override: nil, system: 16) == 16)
    #expect(resolved(override: nil, system: 1) == 1)
    #expect(resolved(override: nil, system: 64) == 64)
  }

  @Test func fallbackAppliesWhenTheSystemValueIsMissingOrImplausible() {
    #expect(resolved(override: nil, system: nil) == 12)
    #expect(resolved(override: nil, system: 0) == 12)
    #expect(resolved(override: nil, system: 65) == 12)
  }
}
