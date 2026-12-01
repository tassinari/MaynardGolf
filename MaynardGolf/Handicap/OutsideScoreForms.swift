//
//  OutsideScoreForms.swift
//  MaynardGolf
//

import MaynardUI
import SwiftUI

/// Add score (19-handicap-screen §3, #253, #300), pushed from Handicap, as the iPhone C Add score board draws it: a text
/// back link and **Save** in the bar, the intro, the Score / Date / Tee / Holes played card, and the Courses list with
/// **+ Add** (which pushes Find course). An inset-grouped list, so a course row can be swiped away (HS-AS-04).
struct AddOutsideScoreView: View {
    @State private var model: AddOutsideScoreViewModel
    @Environment(Router.self) private var router
    @ScaledMetric(relativeTo: .body) private var holesWidth: CGFloat = 140

    init(model: AddOutsideScoreViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            Section { intro }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: DSSpacing.ml, bottom: 0, trailing: DSSpacing.ml))
            Section {
                scoreRow
                dateRow
                teeRow
                holesRow
            } footer: {
                if let error = model.scoreError {
                    Text(verbatim: error).dsFont(.caption).foregroundStyle(Color.ds.underPar).accessibilityIdentifier("addScore.score.error")
                }
            }
            .listRowBackground(Color.ds.surfaceCard)
            .listRowSeparatorTint(Color.ds.divider)
            courses
            if let error = model.saveError { saveError(error) }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.ds.background.ignoresSafeArea())
        .accessibilityIdentifier("addScore.screen")
        .dsNavigationBar(Text("Add score", comment: "Add score screen title.")) {
            Button { router.pop() } label: {
                Label { Text("Handicap", comment: "Add score: the back link's title, the screen it goes back to.") } icon: { Image(systemName: "chevron.left") }
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.dsTextLink)
            .accessibilityLabel(Text("Back to handicap", comment: "Add score: the back button's accessibility label."))
            .accessibilityIdentifier("addScore.back")
        } trailing: {
            Button(action: model.save) { Text("Save", comment: "Add score: saves the score (the navigation bar's button).").fontWeight(.semibold) }
                .buttonStyle(.dsTextLink)
                .disabled(!model.canSave)
                .accessibilityIdentifier("addScore.save")
        }
        .onAppear { model.didAppear() }
        .onChange(of: model.didSave) { _, saved in if saved { router.pop() } }
        .task { await model.observe() }
    }

    /// "Outside courses can be tracked here by manually adding" over the home-course note (HS-AS-02).
    private var intro: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text("Outside courses can be tracked here by manually adding", comment: "Add score: the intro above the form.")
                .dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
            if let note = model.homeCourseNote {
                Text(verbatim: note).dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var scoreRow: some View {
        @Bindable var model = model
        return HStack {
            Text("Score", comment: "Add score: the label of the gross score field.").dsFont(.body).foregroundStyle(Color.ds.textPrimary)
            TextField(text: $model.scoreText, prompt: Text(verbatim: "78").foregroundStyle(Color.ds.textTertiary)) {
                Text("Score", comment: "Add score: the label of the gross score field.")
            }
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
            .dsFont(.body)
            .foregroundStyle(Color.ds.textPrimary)
            .accessibilityIdentifier("addScore.score")
        }
        .frame(minHeight: 48)
    }

    private var dateRow: some View {
        @Bindable var model = model
        return DatePicker(selection: $model.playedOn, in: ...model.latestDate, displayedComponents: .date) {
            Text("Date", comment: "Add score: the label of the date played.").dsFont(.body).foregroundStyle(Color.ds.textPrimary)
        }
        .datePickerStyle(.compact)
        .frame(minHeight: 48)
        .accessibilityIdentifier("addScore.date")
    }

    /// Read-only: the tee belongs to the course (HS-AS-03).
    private var teeRow: some View {
        HStack {
            Text("Tee", comment: "Add score: the label of the selected course's tee.").dsFont(.body).foregroundStyle(Color.ds.textPrimary)
            Spacer()
            Text(verbatim: model.teeText).dsFont(.body).foregroundStyle(Color.ds.textSecondary)
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Tee", comment: "Add score: the label of the selected course's tee."))
        .accessibilityValue(Text(verbatim: model.teeText))
        .accessibilityIdentifier("addScore.tee")
    }

    private var holesRow: some View {
        @Bindable var model = model
        return HStack {
            Text("Holes played", comment: "Add score: the label of the 9 / 18 choice.").dsFont(.body).foregroundStyle(Color.ds.textPrimary)
            Spacer()
            DSSegmented(Text("Holes played", comment: "Add score: the label of the 9 / 18 choice."), selection: $model.holeCount,
                        options: HoleCount.allCases.map { ($0, Text(verbatim: "\($0.rawValue)")) }, compact: true, identifier: "addScore.holes")
                .frame(width: holesWidth)
        }
        .frame(minHeight: 48)
    }

    /// "COURSES" with + Add, then a row per course with a checkmark on the selected one, swipe to delete (HS-AS-04, 05).
    private var courses: some View {
        Section {
            if let error = model.loadError {
                HStack {
                    Text(verbatim: error).dsFont(.caption).foregroundStyle(Color.ds.underPar)
                    Spacer()
                    Button(action: model.loadCourses) { Text("Try again", comment: "Add score: reads the courses again after a failure.") }
                        .buttonStyle(.dsTextLink)
                        .accessibilityIdentifier("addScore.reloadCourses")
                }
                .frame(minHeight: 48)
                .accessibilityIdentifier("addScore.loadError")
            } else if model.hasNoCourses {
                Text("No courses yet. Tap Add to find one.", comment: "Add score: the Courses card when there are no outside courses yet.")
                    .dsFont(.body).foregroundStyle(Color.ds.textSecondary)
                    .frame(minHeight: 48)
                    .accessibilityIdentifier("addScore.noCourses")
            } else {
                ForEach(model.courses) { course in
                    courseRow(course)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) { model.delete(course) } label: {
                                Label { Text("Delete", comment: "Add score: swipe action that deletes a course.") } icon: { Image(systemName: "trash") }
                            }
                            .accessibilityIdentifier("addScore.course.\(course.id).delete")
                        }
                }
            }
        } header: {
            HStack {
                Text("Courses", comment: "Add score: the header over the course list, shown in caps.")
                    .dsFont(.caption).textCase(.uppercase).foregroundStyle(Color.ds.textSecondary)
                Spacer()
                Button { model.startFindCourse(); router.push(.findCourse) } label: {
                    Label { Text("Add", comment: "Add score: opens Find course.") } icon: { Image(systemName: "plus") }
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.dsCompactTextLink)
                .accessibilityIdentifier("addScore.addCourse")
            }
            .textCase(nil)
        } footer: {
            if let error = model.deleteError {
                Text(verbatim: error).dsFont(.caption).foregroundStyle(Color.ds.underPar).accessibilityIdentifier("addScore.deleteError")
            }
        }
        .listRowBackground(Color.ds.surfaceCard)
        .listRowSeparatorTint(Color.ds.divider)
    }

    private func courseRow(_ course: OutsideCourseSnapshot) -> some View {
        let isSelected = course.id == model.courseID
        return Button { model.select(course.id) } label: {
            HStack(spacing: DSSpacing.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: course.name).dsFont(.body).foregroundStyle(Color.ds.textPrimary)
                    Text(verbatim: AddOutsideScoreViewModel.detail(course)).dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                }
                .padding(.vertical, DSSpacing.xs)
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.ds.link).accessibilityHidden(true)
                }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("addScore.course.\(course.id)")
    }

    /// A failed save's message with Try again (HS-AS-07).
    private func saveError(_ error: String) -> some View {
        Section {
            HStack {
                Text(verbatim: error).dsFont(.caption).foregroundStyle(Color.ds.underPar)
                Spacer()
                Button(action: model.save) { Text("Try again", comment: "Add score: saves the score again after a failure.") }
                    .buttonStyle(.dsTextLink)
                    .accessibilityIdentifier("addScore.retry")
            }
            .accessibilityIdentifier("addScore.error")
        }
        .listRowBackground(Color.ds.surfaceCard)
    }
}

/// Add course, entered by hand (19-handicap-screen §5, #253, #302), pushed from Find course's Add manually, as the
/// iPhone C Add course board draws it: COURSE NAME, TEES, then RATING and SLOPE side by side, and Save course pinned at
/// the bottom. Saving pops past Find course to Add score, which selects the new course.
struct AddOutsideCourseView: View {
    @State private var model: AddOutsideCourseViewModel
    @Environment(Router.self) private var router

    init(model: AddOutsideCourseViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.l) {
                FormFieldCard(fields: [
                    .init(id: "addCourse.name", label: Text("Course name", comment: "Add course: the label of the name field, shown in caps."),
                          placeholder: String(localized: "Course name", comment: "Add course: the label of the name field, shown in caps."),
                          text: $model.name, capitalization: .words, error: model.nameError.map { Text(verbatim: $0) }),
                ])
                VStack(alignment: .leading, spacing: DSSpacing.s) {
                    Text("Tees", comment: "Add course: the label of the tee menu, shown in caps.")
                        .dsFont(.labelSmall).textCase(.uppercase).foregroundStyle(Color.ds.textSecondary)
                    CardContainer(radius: DSRadius.card) {
                        Picker(selection: $model.entry.tee) {
                            ForEach(ManualTee.allCases) { Text(verbatim: AddOutsideScoreViewModel.tees($0.name)).tag($0) }
                        } label: { Text("Tees", comment: "Add course: the label of the tee menu, shown in caps.") }
                        .pickerStyle(.menu)
                        .tint(Color.ds.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, DSSpacing.xs)
                        .accessibilityIdentifier("addCourse.tees")
                    }
                }
                HStack(alignment: .top, spacing: DSSpacing.m) {
                    FormFieldCard(fields: [
                        .init(id: "addCourse.rating", label: Text("Rating", comment: "Add course: the label of the course rating field, shown in caps."),
                              placeholder: 71.2.formatted(.number.precision(.fractionLength(1))), text: $model.entry.ratingText,
                              keyboard: .decimalPad, capitalization: .never, error: model.entry.ratingError.map { Text(verbatim: $0) }),
                    ])
                    FormFieldCard(fields: [
                        .init(id: "addCourse.slope", label: Text("Slope", comment: "Add course: the label of the slope rating field, shown in caps."),
                              placeholder: "113", text: $model.entry.slopeText, keyboard: .numberPad, capitalization: .never,
                              error: model.entry.slopeError.map { Text(verbatim: $0) }),
                    ])
                }
            }
            .padding(.horizontal, DSSpacing.gutter)
            .padding(.vertical, DSSpacing.l)
        }
        // On the scroll view, not the whole screen: an outer identifier would replace Save course's.
        .accessibilityIdentifier("addCourse.screen")
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: model.name) { model.nameChanged() }
        .onChange(of: model.entry.tee) { model.nameChanged() }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: DSSpacing.s) {
                if let error = model.saveError {
                    HStack {
                        Text(verbatim: error).dsFont(.caption).foregroundStyle(Color.ds.underPar)
                        Button(action: model.save) { Text("Try again", comment: "Add course: saves the course again after a failure.") }
                            .buttonStyle(.dsTextLink)
                            .accessibilityIdentifier("addCourse.retry")
                    }
                    .accessibilityIdentifier("addCourse.error")
                }
                Button(action: model.save) { Text("Save course", comment: "Add course: saves the course.") }
                    .buttonStyle(.dsPrimary(height: .large, fullWidth: true))
                    .disabled(!model.canSave)
                    .accessibilityIdentifier("addCourse.save")
            }
            .padding(.horizontal, DSSpacing.gutter)
            .padding(.vertical, DSSpacing.s)
            .background(Color.ds.background)
        }
        .background(Color.ds.background.ignoresSafeArea())
        .dsNavigationBar(Text("Add course", comment: "Add course screen title."), titleAlignment: .leading) {
            CircleIconButton(Text("Back to find course", comment: "Add course: the back button's accessibility label."),
                             systemImage: "chevron.left") { router.pop() }
                .accessibilityIdentifier("addCourse.back")
        }
        // Past Find course, straight to Add score (HS-AC-03).
        .onChange(of: model.didSave) { _, saved in if saved { router.close(.findCourse) } }
    }
}

#if DEBUG
@MainActor
private func addScore(_ fixture: Fixture = .outsideScores, failingCourses: Bool = false,
                      setup: (AddOutsideScoreViewModel) -> Void = { _ in }) -> some View {
    let dependencies = AppDependencies.preview(fixture)
    let id = (try? dependencies.players.allPlayers().first?.id) ?? UUID()
    let model = failingCourses
        ? AddOutsideScoreViewModel(playerID: id, players: dependencies.players, outsideScores: CoursesAlwaysFail(dependencies.outsideScores),
                                   clock: dependencies.clock, homeCourseName: try? dependencies.course().name)
        : AddOutsideScoreViewModel(playerID: id, dependencies: dependencies)
    setup(model)
    return NavigationStack { AddOutsideScoreView(model: model) }
        .environment(dependencies.router).environment(\.dependencies, dependencies)
}

@MainActor
private func addCourse(setup: (AddOutsideCourseViewModel) -> Void = { _ in }) -> some View {
    let dependencies = AppDependencies.preview(.outsideScores)
    let model = AddOutsideCourseViewModel(dependencies: dependencies)
    setup(model)
    return NavigationStack { AddOutsideCourseView(model: model) }
        .environment(dependencies.router).environment(\.dependencies, dependencies)
}

/// Course reads always fail (the load-error preview).
@MainActor
private final class CoursesAlwaysFail: OutsideScoreRepository {
    private let base: OutsideScoreRepository
    init(_ base: OutsideScoreRepository) { self.base = base }
    struct Failure: Error {}
    func courses() throws -> [OutsideCourse] { throw Failure() }
    func addCourse(name: String, teeName: String, courseRating: Double, slope: Int) throws -> OutsideCourse {
        try base.addCourse(name: name, teeName: teeName, courseRating: courseRating, slope: slope)
    }
    func deleteCourse(_ course: OutsideCourse) throws { try base.deleteCourse(course) }
    func scores(for player: Player) throws -> [OutsideScore] { try base.scores(for: player) }
    func addScore(for player: Player, course: OutsideCourse, gross: Int, holeCount: HoleCount, playedOn: Date) throws -> OutsideScore {
        try base.addScore(for: player, course: course, gross: gross, holeCount: holeCount, playedOn: playedOn)
    }
    func delete(_ score: OutsideScore) throws { try base.delete(score) }
    func changes() -> AsyncStream<ModelChanges> { base.changes() }
}

#Preview("Add score: courses, none selected") { addScore() }
#Preview("Add score: selected, ready to save") { addScore { $0.loadCourses(); $0.select($0.courses[0].id); $0.scoreText = "84" } }
#Preview("Add score: no courses") { addScore(.onePlayer) }
#Preview("Add score: invalid score") { addScore { $0.scoreText = "300" } }
#Preview("Add score: load error") {
    addScore(failingCourses: true)
}
#Preview("Add score: 9 holes, Dark") {
    addScore { $0.loadCourses(); $0.select($0.courses[1].id); $0.scoreText = "42"; $0.holeCount = .nine }.preferredColorScheme(.dark)
}
#Preview("Add course: empty") { addCourse() }
#Preview("Add course: filled") { addCourse { $0.name = "Pine Hollow"; $0.entry.tee = .blue; $0.entry.ratingText = "70.4"; $0.entry.slopeText = "126" } }
#Preview("Add course: duplicate") { addCourse { $0.name = "Cedar Ridge"; $0.entry.ratingText = "71.2"; $0.entry.slopeText = "128"; $0.save() } }
#Preview("Add course: invalid, Dark") { addCourse { $0.entry.ratingText = "99"; $0.entry.slopeText = "20" }.preferredColorScheme(.dark) }
#endif
