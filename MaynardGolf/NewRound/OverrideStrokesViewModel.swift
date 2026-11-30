//
//  OverrideStrokesViewModel.swift
//  MaynardGolf
//

import Foundation
import Observation

/// The Override strokes sheet over New round (NR-OV-01…05, #331): a stepper per player for their strokes, or a typed
/// index that `PlayingHandicaps` turns into strokes. Every change goes straight into `NewRoundViewModel`'s round-local
/// overrides, so Done only dismisses and the overrides outlive the sheet; nothing here touches `Player.handicapIndex`.
@MainActor
@Observable
final class OverrideStrokesViewModel {
    /// What each row edits: the strokes stepper, or the index field (NR-OV-03).
    enum Mode: Equatable, Sendable { case strokes, index }

    /// One player in card order: first name over "HCP {index}", and the strokes they get (NR-OV-02).
    struct Row: Identifiable, Equatable, Sendable {
        let id: UUID
        let firstName: String
        /// "HCP 8.4", or "HCP —"; an index override shows the typed index (NR-HC-06).
        let handicapCaption: String
        /// The strokes the main table shows: the override, or the calculation (a scramble share in scramble).
        let strokes: Int
        let canDecrement: Bool
        let canIncrement: Bool
        /// The index field's text in index mode (AP-HC-02's format: one decimal, "+" for a plus handicap).
        let indexText: String
        /// "Enter a number from +10.0 to 54.0" while the typed index can't be accepted, else nil (AP-HC-03).
        let indexError: String?
    }

    /// The Strokes override's bounds (MP-HC-11).
    static let strokesRange = -10...54

    private(set) var mode: Mode = .strokes
    /// What's typed in each index field, kept even while invalid so the field shows it (NR-OV-03).
    private var indexTexts: [UUID: String] = [:]
    /// The override each index field had when its current edit began. The field applies as it's typed, so every prefix
    /// of an entry passes through (clearing then typing "60" passes "6"); an invalid entry goes back to this, not to
    /// the last valid prefix. Cleared when the edit ends (`endEditing`), so the next edit starts from what it left.
    private var editBaselines: [UUID: EditBaseline] = [:]
    @ObservationIgnored private let setup: NewRoundViewModel

    init(setup: NewRoundViewModel) { self.setup = setup }

    /// Every selected player in card order, with the values the main table shows (NR-OV-02). Empty without a course.
    var rows: [Row] {
        let results = setup.handicapSection?.rows ?? []
        return results.compactMap { result in
            guard let player = setup.players.first(where: { $0.id == result.id }) else { return nil }
            let text = indexTexts[result.id] ?? seededIndexText(for: result.id)
            return Row(id: result.id, firstName: player.firstName, handicapCaption: setup.handicapCaption(for: result.id),
                       strokes: result.strokes,
                       canDecrement: result.strokes > Self.strokesRange.lowerBound,
                       canIncrement: result.strokes < Self.strokesRange.upperBound,
                       indexText: text, indexError: Self.isBlank(text) || Self.parse(text) != nil ? nil : Self.indexErrorText)
        }
    }

    /// "Change by Index" in strokes mode, "Change by strokes" in index mode (NR-OV-03).
    var modeToggleTitle: String {
        switch mode {
        case .strokes: String(localized: "Change by Index", comment: "Override strokes sheet: switches every row to typing the player's handicap index.")
        case .index: String(localized: "Change by strokes", comment: "Override strokes sheet: switches every row back to the strokes stepper.")
        }
    }

    /// The index field's binding (`$model[indexTextFor: id]`): reads what's typed, writes through `setIndexText`.
    subscript(indexTextFor id: UUID) -> String {
        get { indexTexts[id] ?? seededIndexText(for: id) }
        set { setIndexText(newValue, for: id) }
    }

    // MARK: Actions

    /// One more stroke than the row shows, as a Strokes override, up to 54 (NR-OV-02).
    func increment(_ id: UUID) { step(id, by: 1) }

    /// One fewer stroke than the row shows, as a Strokes override, down to −10 (NR-OV-02).
    func decrement(_ id: UUID) { step(id, by: -1) }

    /// Switches every row between the stepper and the index field. Index fields start from the index in use (NR-OV-03).
    func toggleMode() {
        indexTexts = [:]
        editBaselines = [:]
        mode = mode == .strokes ? .index : .strokes
    }

    /// A typed index (AP-HC-02's input rules). Valid text becomes an Index override, replacing a Strokes one; blank
    /// clears the player's override; invalid text is kept for the field and puts back the override the field had when
    /// this edit began, so a valid prefix typed on the way never sticks (NR-OV-01/05).
    func setIndexText(_ text: String, for id: UUID) {
        guard text != (indexTexts[id] ?? seededIndexText(for: id)) else { return }
        if editBaselines[id] == nil { editBaselines[id] = EditBaseline(override: setup.overrides[id]) }
        indexTexts[id] = text
        if Self.isBlank(text) {
            setup.setOverride(nil, for: id)
        } else if let index = Self.parse(text) {
            setup.setOverride(.index(index), for: id)
        } else {
            setup.setOverride(editBaselines[id]?.override, for: id)
        }
    }

    /// The field lost focus: what it holds now is where its next edit starts (NR-OV-05).
    func endEditing(_ id: UUID) { editBaselines[id] = nil }

    /// The ± key over the decimal pad, which has no "+": adds or removes the leading "+" (AP-HC-02).
    func togglePlus(for id: UUID) {
        let trimmed = (indexTexts[id] ?? seededIndexText(for: id)).trimmingCharacters(in: .whitespaces)
        setIndexText(trimmed.hasPrefix("+") ? String(trimmed.dropFirst()) : "+" + trimmed, for: id)
    }

    /// Reset to calculated: clears every override and any typed index (NR-OV-04).
    func reset() {
        setup.resetOverrides()
        indexTexts = [:]
        editBaselines = [:]
    }

    // MARK: Helpers

    /// An edit's starting override, which may be none (a dictionary of optionals would blur "none" and "no edit").
    private struct EditBaseline { let override: PlayingHandicaps.Override? }

    private static var indexErrorText: String {
        String(localized: "Enter a number from +10.0 to 54.0", comment: "Inline error under an invalid handicap index.")
    }

    private func step(_ id: UUID, by delta: Int) {
        guard let current = setup.handicapSection?.rows.first(where: { $0.id == id })?.strokes else { return }
        let value = min(Self.strokesRange.upperBound, max(Self.strokesRange.lowerBound, current + delta))
        guard value != current else { return }
        setup.setOverride(.strokes(value), for: id)
        indexTexts[id] = nil
        editBaselines[id] = nil
    }

    /// The index in use (an Index override, else the manager's), as the field shows it; blank without one.
    private func seededIndexText(for id: UUID) -> String {
        let index: Double?
        if case .index(let value) = setup.overrides[id] { index = value } else { index = setup.handicap(for: id).index }
        return index.map(PlayerFormViewModel.handicapText) ?? ""
    }

    private static func isBlank(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }

    /// The typed index, stored sign (plus handicaps negative), or nil when it can't be accepted (AP-HC-02).
    private static func parse(_ text: String) -> Double? { try? Player.parseHandicapIndex(text) }
}
