import SukunCore
import SwiftUI

struct ExerciseLibraryView: View {
    @Bindable var coordinator: AppCoordinator

    @State private var selectedRegion: BodyRegion? = nil
    @State private var selectedExerciseID: String = ExerciseLibrary.exercises[0].id

    private var loc: LocalizationController { coordinator.localization }

    private var allExercises: [Exercise] {
        ExerciseLibrary.exercises + [ExerciseLibrary.eyeReset]
    }

    private var filteredExercises: [Exercise] {
        guard let selectedRegion else { return allExercises }
        return allExercises.filter { $0.bodyRegion == selectedRegion }
    }

    private var selectedExercise: Exercise {
        filteredExercises.first(where: { $0.id == selectedExerciseID })
            ?? allExercises.first(where: { $0.id == selectedExerciseID })
            ?? allExercises[0]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            regionFilterBar

            HStack(alignment: .top, spacing: 14) {
                ScrollView(.vertical) {
                    VStack(spacing: 6) {
                        ForEach(filteredExercises) { exercise in
                            exerciseRow(exercise)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(width: 260)

                Divider()

                ScrollView(.vertical) {
                    exerciseDetailCard(selectedExercise)
                        .padding(.bottom, 12)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var regionFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                filterChip(
                    title: "\(loc.t("exercises.allRegions", fallback: "All regions")) (\(allExercises.count))",
                    isSelected: selectedRegion == nil
                ) {
                    selectedRegion = nil
                }
                ForEach(BodyRegion.allCases, id: \.self) { region in
                    let count = allExercises.filter { $0.bodyRegion == region }.count
                    if count > 0 {
                        filterChip(
                            title: ContentText.bodyRegion(region),
                            symbol: region.sfSymbol,
                            isSelected: selectedRegion == region
                        ) {
                            selectedRegion = region
                            if let first = allExercises.first(where: { $0.bodyRegion == region }) {
                                selectedExerciseID = first.id
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func filterChip(
        title: String,
        symbol: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 12))
                }
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular, design: .rounded))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(isSelected ? Color.orange.opacity(0.22) : Color.secondary.opacity(0.10))
            )
            .foregroundStyle(isSelected ? .orange : .primary)
        }
        .buttonStyle(.plain)
    }

    private func exerciseRow(_ exercise: Exercise) -> some View {
        let isSelected = exercise.id == selectedExercise.id
        return Button {
            selectedExerciseID = exercise.id
        } label: {
            HStack(spacing: 10) {
                Text(exercise.emoji)
                    .font(.system(size: 18))
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(ContentText.exerciseName(exercise))
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Text(ContentText.bodyRegion(exercise.bodyRegion))
                        Text("·")
                        Text("\(exercise.durationSeconds)s")
                        if exercise.requiresStanding {
                            Text("· \(loc.t("common.standing", fallback: "standing"))")
                        }
                    }
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: SukunRadius.control)
                    .fill(isSelected ? Color.orange.opacity(0.14) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SukunRadius.control)
                    .stroke(isSelected ? Color.orange.opacity(0.35) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func exerciseDetailCard(_ exercise: Exercise) -> some View {
        let fact = HealthFactLibrary.fact(for: exercise.bodyRegion)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
                    ExerciseAnimationView(
                        exerciseID: exercise.id,
                        bodyRegion: exercise.bodyRegion,
                        activeSide: exercise.phases.first?.side ?? .neutral,
                        isPaused: false
                    )
                    .frame(width: 136, height: 136)
                }
                .frame(width: 152, height: 152)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Label(ContentText.bodyRegion(exercise.bodyRegion), systemImage: exercise.bodyRegion.sfSymbol)
                            .font(SukunType.captionMedium)
                            .foregroundStyle(.orange)
                        Text("·")
                            .foregroundStyle(.secondary)
                        Text("\(exercise.durationSeconds)s")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text("·")
                            .foregroundStyle(.secondary)
                        Text(exercise.requiresStanding
                             ? loc.t("common.standing", fallback: "standing")
                             : loc.t("common.seated", fallback: "seated"))
                            .font(SukunType.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text(ContentText.exerciseName(exercise))
                        .font(SukunType.pageTitle)

                    Text(ContentText.exerciseInstructions(exercise))
                        .font(SukunType.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    HStack(spacing: 8) {
                        Button {
                            coordinator.triggerExerciseNow(exercise)
                        } label: {
                            Label(loc.t("common.doItNow", fallback: "Do it now"), systemImage: "play.fill")
                                .font(SukunType.captionMedium)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)

                        Label(exercise.evidenceTag, systemImage: "checkmark.seal")
                            .font(SukunType.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            // Safety cue
            HStack(spacing: 8) {
                Image(systemName: "shield.checkered")
                    .foregroundStyle(.orange)
                Text(ContentText.exerciseSafety(exercise))
                    .font(SukunType.callout)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: SukunRadius.control).fill(.orange.opacity(0.08)))

            // Timed Steps
            SukunCard {
                SukunEyebrow(text: "GUIDED STEPS")
                ForEach(Array(exercise.phases.enumerated()), id: \.element.id) { index, phase in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(index + 1)")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(.orange)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(.orange.opacity(0.14)))

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(ContentText.phaseHeadline(exerciseID: exercise.id, phase: phase))
                                    .font(SukunType.cardTitle)
                                if let badge = ContentText.exerciseSide(phase.side) {
                                    Text(badge)
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.orange)
                                }
                                Spacer()
                                Text("\(phase.durationSeconds)s")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            Text(ContentText.phaseCue(exerciseID: exercise.id, phase: phase))
                                .font(SukunType.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            // Evidence-Based Ergonomic Science
            SukunCard {
                SukunEyebrow(text: "WHY THIS WORKS · \(fact.category.uppercased())")
                Text(ContentText.healthFactText(fact))
                    .font(SukunType.body)
                    .foregroundStyle(.primary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                Text(fact.source)
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
