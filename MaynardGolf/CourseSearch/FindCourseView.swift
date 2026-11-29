//
//  FindCourseView.swift
//  MaynardGolf
//

import MaynardUI
import SwiftUI

/// Find course (19-handicap-screen §4, #301), pushed from Add score's + Add, as the iPhone C Find course boards draw it:
/// "‹ Score" and **Add manually** in the bar, the search field, the results, the activity view while a tapped course's
/// ratings load, then the tee sheet or the rating sheet.
struct FindCourseView: View {
    @State private var model: FindCourseViewModel
    @Environment(Router.self) private var router
    @FocusState private var searchFocused: Bool
    /// The running lookup, cancelled when the screen goes away so a late answer can't open a sheet over another screen.
    @State private var lookup: Task<Void, Never>?

    init(model: FindCourseViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: DSSpacing.m) {
            DSSearchField(Text("Search course name or city", comment: "Find course: the search field's placeholder."),
                          text: $model.query, identifier: "findCourse.search")
                .focused($searchFocused)
                .padding(.horizontal, DSSpacing.gutter)
            content
        }
        .padding(.top, DSSpacing.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.ds.background.ignoresSafeArea())
        .dsNavigationBar(Text("Find course", comment: "Find course screen title.")) {
            Button { router.pop() } label: {
                Label { Text("Score", comment: "Find course: the back link's title, back to Add score.") } icon: { Image(systemName: "chevron.left") }
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.dsTextLink)
            .disabled(model.isLookingUp)
            .accessibilityLabel(Text("Back to add score", comment: "Add course: the back button's accessibility label."))
            .accessibilityIdentifier("findCourse.back")
        } trailing: {
            addManually.disabled(model.isLookingUp).accessibilityIdentifier("findCourse.addManually")
        }
        // After the bar, so the activity view covers it too: nothing else can be tapped while the ratings load (HS-FC-05,
        // #310's review).
        .overlay { if model.isLookingUp { lookingUp } }
        .sheet(item: $model.sheet, onDismiss: model.dismissSheet) { sheet in
            switch sheet {
            case .tees(let course, let sections): teeSheet(course, sections)
            case .rating(let course, let reason): ratingSheet(course, reason)
            }
        }
        .task(id: model.query) { await model.search() }
        .task { await model.prepare() }
        .onAppear { searchFocused = true }
        .onDisappear { lookup?.cancel() }
        .onChange(of: model.didFinish) { _, finished in if finished { router.close(.findCourse) } }
        // A container, so the field, rows and buttons keep their own identifiers.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("findCourse.screen")
    }

    private var addManually: some View {
        Button { router.push(.addOutsideCourse) } label: { Text("Add manually", comment: "Find course: opens Add course, to type a course in.") }
            .buttonStyle(.dsCompactTextLink)
    }

    @ViewBuilder private var content: some View {
        if model.showsNoMatch {
            VStack(spacing: DSSpacing.xs) {
                Text("No courses found", comment: "Find course: nothing matches the search.").dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
                Text("Try another name or city, or add the course yourself.", comment: "Find course: under 'No courses found'.")
                    .dsFont(.body).foregroundStyle(Color.ds.textSecondary).multilineTextAlignment(.center)
                addManually.accessibilityIdentifier("findCourse.empty.addManually")
            }
            .padding(.horizontal, DSSpacing.xl)
            .padding(.top, DSSpacing.xxl)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("findCourse.empty")
            Spacer()
        } else if model.results.isEmpty {
            Spacer()
        } else {
            List {
                Section {
                    ForEach(model.results) { course in
                        Button { lookup = Task { await model.pick(course) } } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: course.name).dsFont(.body).foregroundStyle(Color.ds.textPrimary).lineLimit(1)
                                Text(verbatim: course.place).dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("findCourse.result.\(course.id)")
                    }
                } header: {
                    Text(verbatim: model.countLabel).dsFont(.caption).textCase(.uppercase).foregroundStyle(Color.ds.textSecondary)
                        .accessibilityIdentifier("findCourse.count")
                }
                .listRowBackground(Color.ds.surfaceCard)
                .listRowSeparatorTint(Color.ds.divider)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
    }

    /// The activity view while the ratings load (HS-FC-05): it blocks the screen.
    private var lookingUp: some View {
        ZStack {
            Color.ds.scrim.ignoresSafeArea()
            VStack(spacing: DSSpacing.s) {
                ProgressView().controlSize(.large)
                Text("Looking up ratings…", comment: "Find course: shown while a tapped course's ratings load.").dsFont(.body).foregroundStyle(Color.ds.textPrimary)
            }
            .padding(DSSpacing.xl)
            .background(RoundedRectangle(cornerRadius: DSRadius.card, style: .continuous).fill(Color.ds.surfaceCard))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("findCourse.loading")
    }

    // MARK: Tee sheet (HS-FC-06)

    private func teeSheet(_ course: CourseDirectoryEntry, _ sections: [TeeSheet.Section]) -> some View {
        List {
            Section {
                VStack(spacing: DSSpacing.xxs) {
                    Text(verbatim: course.name).dsFont(.section).foregroundStyle(Color.ds.textPrimary).multilineTextAlignment(.center)
                    Text("Choose your tees", comment: "Find course: the tee sheet's subtitle.").dsFont(.body).foregroundStyle(Color.ds.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            ForEach(sections) { section in
                Section {
                    ForEach(section.rows) { row in teeRow(row, of: course) }
                } header: {
                    if let title = section.title { Text(verbatim: title).dsFont(.caption).textCase(.uppercase).foregroundStyle(Color.ds.textSecondary) }
                }
                .listRowBackground(Color.ds.surfaceCard)
                .listRowSeparatorTint(Color.ds.divider)
            }
            if let error = model.sheetError {
                Text(verbatim: error).dsFont(.caption).foregroundStyle(Color.ds.underPar).listRowBackground(Color.clear)
                    .accessibilityIdentifier("findCourse.sheetError")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.ds.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("findCourse.tees")
    }

    private func teeRow(_ row: TeeSheet.Row, of course: CourseDirectoryEntry) -> some View {
        let isSaved = model.savedCourseID(for: row, of: course) != nil
        return Button { model.choose(row, of: course) } label: {
            HStack(spacing: DSSpacing.m) {
                TeeSwatchDot(swatch: row.swatch)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: row.title).dsFont(.body).foregroundStyle(Color.ds.textPrimary)
                    Text(verbatim: row.detail).dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                }
                Spacer(minLength: 0)
                if isSaved { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.ds.link).accessibilityHidden(true) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSaved ? .isSelected : [])
        .accessibilityIdentifier("findCourse.tee.\(row.savedTeeName)")
    }

    // MARK: Rating sheet (HS-FC-07, 08)

    private func ratingSheet(_ course: CourseDirectoryEntry, _ reason: FindCourseViewModel.ManualReason) -> some View {
        @Bindable var model = model
        return ScrollView {
            VStack(spacing: DSSpacing.m) {
                VStack(spacing: DSSpacing.xs) {
                    Group {
                        switch reason {
                        case .couldNotConnect: Text("Could Not Connect", comment: "Find course: the rating sheet's title when the lookup failed.")
                        case .notFound: Text("Rating Not Found", comment: "Find course: the rating sheet's title when the course has no rating.")
                        }
                    }
                    .dsFont(.section).foregroundStyle(Color.ds.textPrimary)
                    .accessibilityIdentifier("findCourse.manual.title")
                    Group {
                        switch reason {
                        case .couldNotConnect:
                            Text("The course rating could not be determined, this may be an API error. Please enter the slope and rating manually. It can be found on the score card.",
                                 comment: "Find course: the rating sheet's message when the lookup failed.")
                        case .notFound:
                            Text("This course's rating isn't available. Enter the rating and slope from the scorecard.",
                                 comment: "Find course: the rating sheet's message when the course has no rating.")
                        }
                    }
                    .dsFont(.body).foregroundStyle(Color.ds.textSecondary).multilineTextAlignment(.center)
                }
                .padding(.top, DSSpacing.l)
                ManualCourseFields(entry: $model.manual, identifier: "findCourse.manual")
                if let error = model.sheetError {
                    Text(verbatim: error).dsFont(.caption).foregroundStyle(Color.ds.underPar).accessibilityIdentifier("findCourse.sheetError")
                }
                Button { model.saveManual(for: course) } label: { Text("OK", comment: "Find course: saves the typed rating and slope.") }
                    .buttonStyle(.dsPrimary(height: .large, fullWidth: true))
                    .accessibilityIdentifier("findCourse.manual.ok")
            }
            .padding(.horizontal, DSSpacing.ml)
            .padding(.bottom, DSSpacing.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.ds.surfaceCard)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("findCourse.manual")
    }
}

/// Tee, Rating and Slope rows on gray fields, as the course rating needed board draws them (HS-FC-08); Add course
/// (#302) reuses them.
struct ManualCourseFields: View {
    @Binding var entry: ManualCourseEntry
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s) {
            row(Text("Tee", comment: "Add score: the label of the selected course's tee.")) {
                Picker(selection: $entry.tee) {
                    ForEach(ManualTee.allCases) { Text(verbatim: AddOutsideScoreViewModel.tees($0.name)).tag($0) }
                } label: { Text("Tee", comment: "Add score: the label of the selected course's tee.") }
                .pickerStyle(.menu)
                .tint(Color.ds.link)
                .accessibilityIdentifier("\(identifier).tee")
            }
            row(Text("Rating", comment: "Add course: the label of the course rating field, shown in caps.")) {
                TextField(text: $entry.ratingText, prompt: Text(verbatim: 71.2.formatted(.number.precision(.fractionLength(1)))).foregroundStyle(Color.ds.textTertiary)) {
                    Text("Rating", comment: "Add course: the label of the course rating field, shown in caps.")
                }
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .accessibilityIdentifier("\(identifier).rating")
            }
            if let error = entry.ratingError { message(error).accessibilityIdentifier("\(identifier).rating.error") }
            row(Text("Slope", comment: "Add course: the label of the slope rating field, shown in caps.")) {
                TextField(text: $entry.slopeText, prompt: Text(verbatim: "113").foregroundStyle(Color.ds.textTertiary)) {
                    Text("Slope", comment: "Add course: the label of the slope rating field, shown in caps.")
                }
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .accessibilityIdentifier("\(identifier).slope")
            }
            if let error = entry.slopeError { message(error).accessibilityIdentifier("\(identifier).slope.error") }
        }
    }

    private func row<Content: View>(_ label: Text, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            label.dsFont(.body).foregroundStyle(Color.ds.textPrimary)
            Spacer(minLength: DSSpacing.m)
            content().dsFont(.body).foregroundStyle(Color.ds.textPrimary)
        }
        .padding(.horizontal, DSSpacing.m)
        .frame(minHeight: 52)
        .background(RoundedRectangle(cornerRadius: DSRadius.card, style: .continuous).fill(Color.ds.surfaceRaised))
    }

    private func message(_ text: String) -> some View {
        Text(verbatim: text).dsFont(.caption).foregroundStyle(Color.ds.underPar).padding(.horizontal, DSSpacing.m)
    }
}

/// A tee's 22 pt color dot with a thin ring, so white and black read on any surface; a name without a color gets an
/// outlined dot (HS-FC-06).
struct TeeSwatchDot: View {
    let swatch: TeeSwatch

    var body: some View {
        Circle()
            .fill(fill)
            .overlay(Circle().strokeBorder(Color.ds.teeWhiteRing, lineWidth: 1.5))
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
    }

    private var fill: Color {
        switch swatch {
        case .white: Color.ds.teeWhite
        case .blue: Color.ds.teeBlue
        case .yellow: Color.ds.teeYellow
        case .red: Color.ds.teeRed
        case .black: Color.ds.teeBlack
        case .green: Color.ds.teeGreen
        case .neutral: Color.clear
        }
    }
}

#if DEBUG
@MainActor
private func findCourse(_ behavior: MockCourseRatingProvider.Behavior = .tees, query: String = "",
                        setup: @escaping (FindCourseViewModel) async -> Void = { _ in }) -> some View {
    let dependencies = AppDependencies.preview(.outsideScores)
    let model = FindCourseViewModel(directory: dependencies.courseDirectory, ratings: MockCourseRatingProvider(behavior: behavior, delay: .seconds(30)),
                                    outsideScores: dependencies.outsideScores, handoff: dependencies.courseHandoff, location: dependencies.location)
    model.query = query
    return NavigationStack { FindCourseView(model: model) }
        .environment(dependencies.router).environment(\.dependencies, dependencies)
        .task { await setup(model) }
}

private let pine = CourseDirectoryEntry.fixtures[1]

#Preview("Empty field") { findCourse() }
#Preview("Results") { findCourse(query: "pine") }
#Preview("No match") { findCourse(query: "zzz") }
#Preview("Looking up") { findCourse(.slow, query: "pine") { await $0.pick(pine) } }
#Preview("Tee sheet") { findCourse(query: "pine") { await $0.pick(pine) } }
#Preview("Tee sheet: layouts") { findCourse(.layouts, query: "pine") { await $0.pick(pine) } }
#Preview("Rating sheet: could not connect") { findCourse(.fail, query: "pine") { await $0.pick(pine) } }
#Preview("Rating sheet: not found, invalid") {
    findCourse(.none, query: "pine") { model in await model.pick(pine); model.manual.ratingText = "99"; model.manual.slopeText = "20" }
}
#Preview("Tee sheet, Dark") { findCourse(query: "pine") { await $0.pick(pine) }.preferredColorScheme(.dark) }
#Preview("Results, AX3") { findCourse(query: "pine").dynamicTypeSize(.accessibility3) }
#endif
