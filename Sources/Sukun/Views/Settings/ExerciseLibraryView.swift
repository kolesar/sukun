import SukunCore
import SwiftUI

struct ExerciseLibraryView: View {
    @Bindable var coordinator: AppCoordinator

    @State private var selectedRegion: BodyRegion? = nil
    @State private var selectedExerciseID: String = ExerciseLibrary.exercises[0].id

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
                // Exercise catalog list
                ScrollView(.vertical) {
                    VStack(spacing: 6) {
                        ForEach(filteredExercises) { exercise in
                            exerciseRow(exercise)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(width: 245)

                Divider()

                // Detail + Live Animated Preview + Science Citation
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
                filterChip(title: "All (\(allExercises.count))", isSelected: selectedRegion == nil) {
                    selectedRegion = nil
                }
                ForEach(BodyRegion.allCases, id: \.self) { region in
                    let count = allExercises.filter { $0.bodyRegion == region }.count
                    if count > 0 {
                        filterChip(
                            title: region.displayName,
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
                        .font(.system(size: 10.5))
                }
                Text(title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular, design: .rounded))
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
                    Text(exercise.name)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Text(exercise.bodyRegion.displayName)
                        Text("·")
                        Text("\(exercise.durationSeconds)s")
                        if exercise.requiresStanding {
                            Text("· Stand")
                        }
                    }
                    .font(.system(size: 10.5, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color.orange.opacity(0.14) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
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
                        Label(exercise.bodyRegion.displayName, systemImage: exercise.bodyRegion.sfSymbol)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.orange)
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text("\(exercise.durationSeconds)s")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text(exercise.requiresStanding ? "Standing" : "Seated or Standing")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(.secondary)
                    }

                    Text(exercise.name)
                        .font(.system(size: 19, weight: .semibold, design: .rounded))

                    Text(exercise.instructions)
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    HStack(spacing: 8) {
                        Button {
                            coordinator.triggerExerciseNow(exercise)
                        } label: {
                            Label("Practice Now", systemImage: "play.fill")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)

                        Label(exercise.evidenceTag, systemImage: "checkmark.seal")
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            // Safety cue
            HStack(spacing: 8) {
                Image(systemName: "shield.checkered")
                    .foregroundStyle(.orange)
                Text(exercise.safetyCue)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(.orange.opacity(0.08)))

            // Timed Steps
            GroupBox("Guided Steps") {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(Array(exercise.phases.enumerated()), id: \.element.id) { index, phase in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(index + 1)")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.orange)
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(.orange.opacity(0.14)))

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(phase.headline)
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    if let badge = phase.side.badgeLabel {
                                        Text(badge)
                                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                            .foregroundStyle(.orange)
                                    }
                                    Spacer()
                                    Text("\(phase.durationSeconds)s")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                Text(phase.cue)
                                    .font(.system(size: 11.5, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            // Evidence-Based Ergonomic Science (lives here instead of cluttering the active break overlay)
            GroupBox("Why This Works · \(fact.category)") {
                VStack(alignment: .leading, spacing: 6) {
                    Text(fact.text)
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Source: \(fact.source)")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
        }
    }
}
