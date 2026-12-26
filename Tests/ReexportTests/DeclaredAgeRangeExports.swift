import DeclaredAgeRange

// This file imports only DeclaredAgeRange, which on iOS brings no Foundation: its own types are all it uses. It
// doesn't import Testing (see ReexportTests.swift).

/// DeclaredAgeRange's names, through `import DeclaredAgeRange` alone.
func namesThroughDeclaredAgeRange() -> [String] {
    let range = AgeRangeService.AgeRange(lowerBound: 18, upperBound: nil, activeParentalControls: [.communicationLimits])
    let feature: AgeRangeService.RegulatoryFeature = .declaredAgeRangeRequired
    let error: AgeRangeService.Error = .network
    return [String(range.lowerBound ?? 0), String(describing: feature), String(describing: error)]
}
