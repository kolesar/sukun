import Foundation

public enum ExerciseLibrary {
    public static let eyeReset = Exercise(
        id: "eye-20-20-20",
        name: "20-20-20 Eye Reset",
        bodyRegion: .eyes,
        breakKind: .eyeReset2020,
        durationSeconds: 20,
        instructions: "Look at an object at least 20 feet (6 meters) away—ideally out a window—and perform 5 slow, complete blinks to refresh your tear film.",
        safetyCue: "Relax your brow and jaw while letting your focal muscles soften.",
        evidenceTag: "Talens-Estarelles et al., 2022/2023",
        emoji: "👀",
        requiresStanding: false,
        phases: [
            ExercisePhase(
                id: "eye-gaze",
                headline: "LOOK 20+ FEET AWAY",
                cue: "Soften gaze out a window or across the room",
                durationSeconds: 8,
                speechCue: "Soften your gaze on something at least twenty feet away."
            ),
            ExercisePhase(
                id: "eye-blink",
                headline: "5 COMPLETE SLOW BLINKS",
                cue: "Close eyelids fully and gently to restore tear film",
                durationSeconds: 6,
                speechCue: "Take five slow, complete blinks."
            ),
            ExercisePhase(
                id: "eye-soften",
                headline: "SOFTEN BROW & JAW",
                cue: "Release focal tension and drop your shoulders",
                durationSeconds: 6
            )
        ]
    )

    public static let walkingBreak = Exercise(
        id: "circulation-walk",
        name: "3-Minute Circulation Walk",
        bodyRegion: .cardio,
        breakKind: .walkingBreak,
        durationSeconds: 180,
        instructions: "Step away from your desk and walk at an easy pace—grab water, climb a flight of stairs, or pace around the room.",
        safetyCue: "Even light walking re-activates large leg muscles and clears post-meal glucose.",
        evidenceTag: "Diaz et al., MSSE 2023 / Duran et al., 2023",
        emoji: "🚶",
        requiresStanding: true,
        phases: [
            ExercisePhase(
                id: "walk-start",
                headline: "STAND & STEP AWAY",
                cue: "Leave the screen behind for 3 minutes",
                durationSeconds: 20,
                speechCue: "Stand up and step away from your desk for a three-minute walk."
            ),
            ExercisePhase(
                id: "walk-pace",
                headline: "EASY WALKING PACE",
                cue: "Grab water, stroll a hallway, or take stairs",
                durationSeconds: 125
            ),
            ExercisePhase(
                id: "walk-return",
                headline: "WIND DOWN & RETURN",
                cue: "Take one long, unhurried exhale before sitting",
                durationSeconds: 35,
                speechCue: "Start heading back with one calm, slow exhale."
            )
        ]
    )

    public static let exercises: [Exercise] = [
        Exercise(
            id: "chin-tucks",
            name: "Cervical Chin Tucks",
            bodyRegion: .neck,
            breakKind: .microStretch,
            durationSeconds: 30,
            instructions: "Sit tall looking straight ahead. Gently glide your chin straight back as if making a double chin, hold 3 seconds, and release. Repeat 6 times.",
            safetyCue: "Keep your chin level—do not tilt your head up or force end-range motion.",
            evidenceTag: "Radwan et al., 2022; Cervical Posture PT",
            emoji: "🧘",
            requiresStanding: false,
            phases: [
                ExercisePhase(id: "chin-1-in", headline: "GLIDE CHIN BACK · 1/6", cue: "Keep eyes level, lengthen back of neck", durationSeconds: 3, speechCue: "Sit tall. Gently glide your chin straight back and hold."),
                ExercisePhase(id: "chin-1-out", headline: "RELEASE TO NEUTRAL", cue: "Soften jaw and facial muscles", durationSeconds: 2),
                ExercisePhase(id: "chin-2-in", headline: "GLIDE CHIN BACK · 2/6", cue: "Gentle horizontal slide—no head tilt", durationSeconds: 3),
                ExercisePhase(id: "chin-2-out", headline: "RELEASE TO NEUTRAL", cue: "Drop shoulders away from ears", durationSeconds: 2),
                ExercisePhase(id: "chin-3-in", headline: "GLIDE CHIN BACK · 3/6", cue: "Hold lightly for 3 seconds", durationSeconds: 3),
                ExercisePhase(id: "chin-3-out", headline: "RELEASE TO NEUTRAL", cue: "Smooth nasal breath", durationSeconds: 2),
                ExercisePhase(id: "chin-4-in", headline: "GLIDE CHIN BACK · 4/6", cue: "Halfway—keep chin parallel to floor", durationSeconds: 3, speechCue: "Halfway there. Keep your chin level."),
                ExercisePhase(id: "chin-4-out", headline: "RELEASE TO NEUTRAL", cue: "Relax shoulders", durationSeconds: 2),
                ExercisePhase(id: "chin-5-in", headline: "GLIDE CHIN BACK · 5/6", cue: "Tall spine, easy upper chest", durationSeconds: 3),
                ExercisePhase(id: "chin-5-out", headline: "RELEASE TO NEUTRAL", cue: "Unclench teeth", durationSeconds: 2),
                ExercisePhase(id: "chin-6-in", headline: "GLIDE CHIN BACK · 6/6", cue: "Final gentle retraction", durationSeconds: 3),
                ExercisePhase(id: "chin-6-out", headline: "SETTLE TALL", cue: "Feel head balanced over shoulders", durationSeconds: 2)
            ]
        ),
        Exercise(
            id: "lateral-neck-tilt",
            name: "Subtle Lateral Neck Release",
            bodyRegion: .neck,
            breakKind: .microStretch,
            durationSeconds: 30,
            instructions: "Drop your shoulders down. Slowly tilt your right ear toward your right shoulder for 13s, return through center, then tilt left for 13s.",
            safetyCue: "Mild stretch only—never pull aggressively with your hand or roll into deep extension.",
            evidenceTag: "Waongenngarm et al., 2018",
            emoji: "🌿",
            requiresStanding: false,
            phases: [
                ExercisePhase(id: "neck-setup", headline: "DROP SHOULDERS", cue: "Arms heavy at your sides", durationSeconds: 2, speechCue: "Drop your shoulders. Gently tilt your right ear toward your right shoulder."),
                ExercisePhase(id: "neck-right", headline: "TILT RIGHT EAR DOWN", cue: "Keep left shoulder relaxed and low", durationSeconds: 13, side: .right),
                ExercisePhase(id: "neck-switch", headline: "SWITCH SIDES", cue: "Lift smoothly back through center", durationSeconds: 2, side: .transition, speechCue: "Gently return through center and tilt to the left."),
                ExercisePhase(id: "neck-left", headline: "TILT LEFT EAR DOWN", cue: "Mild stretch along right side of neck", durationSeconds: 13, side: .left)
            ]
        ),
        Exercise(
            id: "scapular-retractions",
            name: "Scapular Retractions",
            bodyRegion: .shoulders,
            breakKind: .microStretch,
            durationSeconds: 30,
            instructions: "Bend elbows to 90° at your sides. Gently squeeze your shoulder blades back and down together for 5 seconds, then relax. Repeat 4 times.",
            safetyCue: "Keep your ribs down and avoid shrugging your shoulders toward your ears.",
            evidenceTag: "EU-OSHA 2021; Active Microbreak Trials",
            emoji: "🩻",
            requiresStanding: false,
            phases: [
                ExercisePhase(id: "scap-setup", headline: "ELBOWS AT 90°", cue: "Rest upper arms softly beside ribs", durationSeconds: 2, speechCue: "Bend elbows to ninety degrees and gently draw your shoulder blades back."),
                ExercisePhase(id: "scap-1-hold", headline: "SQUEEZE BLADES · 1/4", cue: "Back and down—keep neck long", durationSeconds: 5),
                ExercisePhase(id: "scap-1-rel", headline: "RELAX & DROP", cue: "Let shoulders melt downward", durationSeconds: 2),
                ExercisePhase(id: "scap-2-hold", headline: "SQUEEZE BLADES · 2/4", cue: "Broaden collarbones gently", durationSeconds: 5),
                ExercisePhase(id: "scap-2-rel", headline: "RELAX & DROP", cue: "Slow exhale", durationSeconds: 2),
                ExercisePhase(id: "scap-3-hold", headline: "SQUEEZE BLADES · 3/4", cue: "Halfway—keep lower ribs down", durationSeconds: 5, speechCue: "Halfway. Keep your ribs down and neck relaxed."),
                ExercisePhase(id: "scap-3-rel", headline: "RELAX & DROP", cue: "Soften hands and wrists", durationSeconds: 2),
                ExercisePhase(id: "scap-4-hold", headline: "SQUEEZE BLADES · 4/4", cue: "Final steady hold", durationSeconds: 5),
                ExercisePhase(id: "scap-4-rel", headline: "SETTLE POSTURE", cue: "Keep chest open as you release", durationSeconds: 2)
            ]
        ),
        Exercise(
            id: "thoracic-chest-opener",
            name: "Doorway / Seated Chest Opener",
            bodyRegion: .chest,
            breakKind: .microStretch,
            durationSeconds: 30,
            instructions: "Interlace fingers behind your back (or rest hands on hips), draw shoulder blades together, and expand your sternum as you inhale slowly.",
            safetyCue: "Keep your lower ribs stacked over your pelvis without arching your low back.",
            evidenceTag: "Postural Counter-Stretch Protocol",
            emoji: "🫁",
            requiresStanding: false,
            phases: [
                ExercisePhase(id: "chest-setup", headline: "HANDS BEHIND OR ON HIPS", cue: "Draw shoulders gently back", durationSeconds: 4, speechCue: "Place hands behind you or on your hips and gently open your chest."),
                ExercisePhase(id: "chest-open", headline: "EXPAND YOUR STERNUM", cue: "Breathe wide across your upper chest", durationSeconds: 13),
                ExercisePhase(id: "chest-breath", headline: "STACK RIBS & EXHALE", cue: "Keep low back neutral, shoulders low", durationSeconds: 13, speechCue: "Stay tall and take one long, slow exhale.")
            ]
        ),
        Exercise(
            id: "wrist-median-glide",
            name: "Gentle Wrist & Nerve Glide",
            bodyRegion: .wrists,
            breakKind: .microStretch,
            durationSeconds: 25,
            instructions: "Make loose fists, slowly open fingers wide, then gently extend each wrist palm-out with a neutral elbow for 10 seconds per side.",
            safetyCue: "Stop immediately if you feel tingling, numbness, or sharp nerve zings.",
            evidenceTag: "AAOS Ergonomic Tendon & Median Glide",
            emoji: "🖐️",
            requiresStanding: false,
            phases: [
                ExercisePhase(id: "wrist-open", headline: "LOOSE FISTS → OPEN WIDE", cue: "Spread fingers softly to warm tendons", durationSeconds: 5, speechCue: "Make loose fists, open wide, then gently extend your right wrist."),
                ExercisePhase(id: "wrist-right", headline: "RIGHT WRIST GLIDE", cue: "Gentle palm-out stretch—elbow neutral", durationSeconds: 10, side: .right),
                ExercisePhase(id: "wrist-left", headline: "LEFT WRIST GLIDE", cue: "Switch smoothly—pain-free range only", durationSeconds: 10, side: .left, speechCue: "Now switch gently to your left wrist.")
            ]
        ),
        Exercise(
            id: "seated-thoracic-twist",
            name: "Seated Thoracic Rotation",
            bodyRegion: .spine,
            breakKind: .microStretch,
            durationSeconds: 30,
            instructions: "Sit tall with feet flat. Place your right hand on the outside of your left knee and gently rotate through your mid-back. Hold 13s each side.",
            safetyCue: "Lengthen upward before rotating; avoid cranking on your lower spine.",
            evidenceTag: "Spine Disc Nutrient Diffusion",
            emoji: "🔄",
            requiresStanding: false,
            phases: [
                ExercisePhase(id: "twist-tall", headline: "LENGTHEN SPINE", cue: "Feet flat, grow tall before twisting", durationSeconds: 2, speechCue: "Sit tall, place your right hand on your left knee, and rotate gently."),
                ExercisePhase(id: "twist-left", headline: "ROTATE LEFT", cue: "Turn smoothly through your mid-back", durationSeconds: 13, side: .left),
                ExercisePhase(id: "twist-switch", headline: "SWITCH SIDES", cue: "Unwind to center and grow tall again", durationSeconds: 2, side: .transition, speechCue: "Return to center and gently rotate to the right."),
                ExercisePhase(id: "twist-right", headline: "ROTATE RIGHT", cue: "Left hand on outer right knee", durationSeconds: 13, side: .right)
            ]
        ),
        Exercise(
            id: "standing-lumbar-extension",
            name: "Standing Back Extension",
            bodyRegion: .spine,
            breakKind: .microStretch,
            durationSeconds: 30,
            instructions: "Stand with feet shoulder-width apart and hands supporting your lower back. Gently lean back slightly until you feel a mild front-hip/spine release.",
            safetyCue: "Support your pelvis with both palms and stay within a comfortable range.",
            evidenceTag: "Stanford EHS Desk Mobility",
            emoji: "🧍",
            requiresStanding: true,
            phases: [
                ExercisePhase(id: "lumbar-setup", headline: "STAND · PALMS ON LOW BACK", cue: "Feet shoulder-width, support pelvis", durationSeconds: 4, speechCue: "Stand with palms supporting your lower back, then gently lean back."),
                ExercisePhase(id: "lumbar-arc-1", headline: "GENTLE BACK EXTENSION", cue: "Mild release across hips and spine", durationSeconds: 11),
                ExercisePhase(id: "lumbar-rest", headline: "RETURN TO NEUTRAL", cue: "Stand tall and take a slow breath", durationSeconds: 4, side: .transition, speechCue: "Return to neutral, then take one more gentle extension."),
                ExercisePhase(id: "lumbar-arc-2", headline: "SECOND GENTLE ARC", cue: "Keep knees soft and motion smooth", durationSeconds: 11)
            ]
        ),
        Exercise(
            id: "hip-flexor-lunge",
            name: "Standing Hip Flexor Lunge",
            bodyRegion: .hips,
            breakKind: .microStretch,
            durationSeconds: 40,
            instructions: "Stand in a staggered split stance. Tuck your tailbone slightly under and shift your weight gently forward until you feel a stretch at the front hip. 17s per side.",
            safetyCue: "Keep your torso upright and hold a desk edge for balance if needed.",
            evidenceTag: "Prolonged Sitting Hip Tightness Relief",
            emoji: "🏃",
            requiresStanding: true,
            phases: [
                ExercisePhase(id: "lunge-setup-r", headline: "RIGHT FOOT BACK · SPLIT STANCE", cue: "Rest a hand on your desk if needed", durationSeconds: 3, side: .right, speechCue: "Step your right foot back into a split stance and tuck your tailbone slightly."),
                ExercisePhase(id: "lunge-right", headline: "SHIFT FORWARD · RIGHT HIP", cue: "Torso upright, gentle front-hip stretch", durationSeconds: 17, side: .right),
                ExercisePhase(id: "lunge-switch", headline: "SWITCH LEGS", cue: "Step through smoothly—left foot back", durationSeconds: 3, side: .transition, speechCue: "Halfway. Switch legs with your left foot back."),
                ExercisePhase(id: "lunge-left", headline: "SHIFT FORWARD · LEFT HIP", cue: "Keep ribs stacked and breath calm", durationSeconds: 17, side: .left)
            ]
        ),
        Exercise(
            id: "seated-figure-four",
            name: "Seated Figure-4 Glute Release",
            bodyRegion: .hips,
            breakKind: .microStretch,
            durationSeconds: 40,
            instructions: "Cross your right ankle over your left knee while seated tall. Hinge slightly forward from your hips for 17s, then switch sides.",
            safetyCue: "Keep your crossed ankle flexed and stop if you feel any knee pressure.",
            evidenceTag: "Piriformis & Deep Hip Rotator Relief",
            emoji: "🦵",
            requiresStanding: false,
            phases: [
                ExercisePhase(id: "fig4-setup-r", headline: "RIGHT ANKLE OVER KNEE", cue: "Flex right foot lightly to protect knee", durationSeconds: 3, side: .right, speechCue: "Cross your right ankle over your left knee and hinge slightly forward."),
                ExercisePhase(id: "fig4-right", headline: "HINGE FORWARD · RIGHT GLUTE", cue: "Keep spine long—no forcing", durationSeconds: 17, side: .right),
                ExercisePhase(id: "fig4-switch", headline: "SWITCH LEGS", cue: "Uncross slowly, cross left ankle over", durationSeconds: 3, side: .transition, speechCue: "Uncross smoothly and switch to your left side."),
                ExercisePhase(id: "fig4-left", headline: "HINGE FORWARD · LEFT GLUTE", cue: "Soften shoulders on each exhale", durationSeconds: 17, side: .left)
            ]
        ),
        Exercise(
            id: "calf-raise-ankle-pump",
            name: "Calf Raises & Ankle Pumps",
            bodyRegion: .calves,
            breakKind: .microStretch,
            durationSeconds: 30,
            instructions: "Stand near your desk. Rise onto the balls of your feet, pause 2 seconds, and lower slowly for 4 controlled reps to activate your venous muscle pump.",
            safetyCue: "Keep ankles aligned straight ahead and rest a fingertips' touch on your desk.",
            evidenceTag: "Venous Return & Lower-Limb Circulation",
            emoji: "🦶",
            requiresStanding: true,
            phases: [
                ExercisePhase(id: "calf-setup", headline: "STAND BY DESK", cue: "Fingertips light on desk for balance", durationSeconds: 2, speechCue: "Stand tall and rise slowly onto the balls of your feet."),
                ExercisePhase(id: "calf-1-up", headline: "RISE & PAUSE · 1/4", cue: "Lift heels smoothly, hold 2s", durationSeconds: 3),
                ExercisePhase(id: "calf-1-down", headline: "LOWER SLOWLY", cue: "Control heels back to the floor", durationSeconds: 4),
                ExercisePhase(id: "calf-2-up", headline: "RISE & PAUSE · 2/4", cue: "Keep ankles aligned straight", durationSeconds: 3),
                ExercisePhase(id: "calf-2-down", headline: "LOWER SLOWLY", cue: "Feel calf muscles pump blood upward", durationSeconds: 4),
                ExercisePhase(id: "calf-3-up", headline: "RISE & PAUSE · 3/4", cue: "Halfway—steady rhythm", durationSeconds: 3, speechCue: "Halfway. Keep your ankles aligned straight ahead."),
                ExercisePhase(id: "calf-3-down", headline: "LOWER SLOWLY", cue: "Soft knees, calm breath", durationSeconds: 4),
                ExercisePhase(id: "calf-4-up", headline: "RISE & PAUSE · 4/4", cue: "Final strong pause at the top", durationSeconds: 3),
                ExercisePhase(id: "calf-4-down", headline: "SETTLE HEELS", cue: "Shake out legs gently", durationSeconds: 4)
            ]
        ),
        Exercise(
            id: "standing-quad-stretch",
            name: "Standing Quad Stretch",
            bodyRegion: .legs,
            breakKind: .microStretch,
            durationSeconds: 40,
            instructions: "Stand beside your desk for balance. Hold one ankle behind you, keep your knees aligned, and gently draw heel toward glute. 17s per leg.",
            safetyCue: "Avoid arching your lower back; keep your standing knee soft.",
            evidenceTag: "Anterior Chain Counter-Posture",
            emoji: "⚡",
            requiresStanding: true,
            phases: [
                ExercisePhase(id: "quad-setup-r", headline: "HOLD RIGHT ANKLE", cue: "One hand on desk, knees side by side", durationSeconds: 3, side: .right, speechCue: "Hold your right ankle behind you with knees aligned."),
                ExercisePhase(id: "quad-right", headline: "STRETCH RIGHT QUAD", cue: "Soft standing knee, tailbone neutral", durationSeconds: 17, side: .right),
                ExercisePhase(id: "quad-switch", headline: "SWITCH LEGS", cue: "Lower gently and hold left ankle", durationSeconds: 3, side: .transition, speechCue: "Release gently and switch to your left ankle."),
                ExercisePhase(id: "quad-left", headline: "STRETCH LEFT QUAD", cue: "Draw left heel softly toward glute", durationSeconds: 17, side: .left)
            ]
        ),
        walkingBreak
    ]

    public static var allIDs: [String] {
        exercises.map(\.id)
    }

    public static func exercise(withID id: String) -> Exercise? {
        if id == eyeReset.id { return eyeReset }
        return exercises.first { $0.id == id }
    }

    public static func selectExercise(
        for kind: BreakKind,
        recentIDs: [String],
        recentRegions: [BodyRegion],
        continuousSittingMinutes: Int,
        preferSeated: Bool = false,
        preferredRegions: [BodyRegion] = [],
        avoidedIDs: Set<String> = [],
        maxDurationSeconds: Int? = nil
    ) -> Exercise {
        if kind == .eyeReset2020 {
            return eyeReset
        }
        if (kind == .walkingBreak || continuousSittingMinutes >= 90),
           !preferSeated,
           (maxDurationSeconds == nil || (maxDurationSeconds ?? 999) >= walkingBreak.durationSeconds) {
            return walkingBreak
        }

        let candidates = exercises.filter { exercise in
            guard exercise.breakKind == .microStretch else { return false }
            if preferSeated && exercise.requiresStanding { return false }
            if let maxDurationSeconds, exercise.durationSeconds > maxDurationSeconds { return false }
            return true
        }
        let pool = candidates.isEmpty
            ? exercises.filter { $0.breakKind == .microStretch && (!preferSeated || !$0.requiresStanding) }
            : candidates
        let safePool = pool.isEmpty ? exercises.filter { $0.breakKind == .microStretch } : pool

        let recentRegionTail = recentRegions.suffix(3)
        let recentIDTail = recentIDs.suffix(4)

        // Tier 1: Honor preferredRegions priority order, non-avoided, unvisited region & ID
        for region in preferredRegions {
            if let preferredPick = safePool.first(where: {
                $0.bodyRegion == region
                    && !avoidedIDs.contains($0.id)
                    && !recentRegionTail.contains($0.bodyRegion)
                    && !recentIDTail.contains($0.id)
            }) {
                return preferredPick
            }
        }

        // Tier 2: Any non-avoided exercise with unvisited region & ID
        if let pick = safePool.first(where: {
            !avoidedIDs.contains($0.id)
                && !recentRegionTail.contains($0.bodyRegion)
                && !recentIDTail.contains($0.id)
        }) {
            return pick
        }

        // Tier 3: Honor preferredRegions priority order, still respecting avoidedIDs
        for region in preferredRegions {
            if let preferredFallback = safePool.first(where: {
                $0.bodyRegion == region
                    && !avoidedIDs.contains($0.id)
                    && !recentIDTail.contains($0.id)
            }) {
                return preferredFallback
            }
        }

        // Tier 4: Any non-avoided, unvisited ID
        if let pick = safePool.first(where: { !recentIDs.suffix(3).contains($0.id) && !avoidedIDs.contains($0.id) }) {
            return pick
        }
        if let pick = safePool.first(where: { !avoidedIDs.contains($0.id) }) {
            return pick
        }

        // Tier 5 (last resort if every exercise in pool is avoided): unvisited ID
        if let pick = safePool.first(where: { !recentIDs.suffix(3).contains($0.id) }) {
            return pick
        }
        return safePool.first ?? exercises[0]
    }

    public static func selectAlternativeExercise(
        after currentID: String,
        excludingIDs: Set<String>,
        preferSeated: Bool = false
    ) -> Exercise {
        let filtered = exercises.filter { !preferSeated || !$0.requiresStanding }
        let basePool = filtered.isEmpty ? exercises : filtered

        // When cycling away from a micro-stretch, prefer other micro-stretches before offering the 3-min walk.
        let orderedPool: [Exercise]
        if currentID != walkingBreak.id {
            orderedPool = basePool.filter { $0.breakKind == .microStretch } + basePool.filter { $0.breakKind != .microStretch }
        } else {
            orderedPool = basePool
        }

        if let unseen = orderedPool.first(where: { $0.id != currentID && !excludingIDs.contains($0.id) }) {
            return unseen
        }
        if let currentIndex = orderedPool.firstIndex(where: { $0.id == currentID }), orderedPool.count > 1 {
            return orderedPool[(currentIndex + 1) % orderedPool.count]
        }
        if let anyOther = orderedPool.first(where: { $0.id != currentID }) {
            return anyOther
        }
        return orderedPool.first ?? exercises[0]
    }
}

public enum HealthFactLibrary {
    public static let facts: [HealthFact] = [
        HealthFact(
            id: "glucose-walk",
            category: "Metabolism",
            text: "Light walking breaks of 3–5 minutes interrupt sitting-induced glucose and blood-pressure spikes far better than staying seated all afternoon.",
            source: "Diaz et al., MSSE 2023 & Duran et al., 2023"
        ),
        HealthFact(
            id: "eye-2020",
            category: "Vision",
            text: "Screen focus cuts your natural blink rate roughly in half. Looking 20 feet away for 20 seconds with slow, complete blinks restores tear-film stability.",
            source: "Talens-Estarelles et al., 2022–2023"
        ),
        HealthFact(
            id: "vigor-flow",
            category: "Focus & Vigor",
            text: "Microbreaks under 10 minutes boost vigor (d = 0.36) and reduce fatigue without harming overall productivity—especially between tasks.",
            source: "Albulescu et al., PLOS One 2022"
        ),
        HealthFact(
            id: "active-vs-passive",
            category: "Posture Science",
            text: "Active postural changes—standing, gentle scapular squeezes, and walking—outperform passive sitting pauses for easing neck and back discomfort.",
            source: "Waongenngarm et al., 2018; Radwan et al., 2022"
        ),
        HealthFact(
            id: "neck-load",
            category: "Cervical Load",
            text: "Even a 30–45° forward head tilt multiplies cervical spine load several-fold. A 30-second chin-tuck reset restores neutral head alignment.",
            source: "Hansraj, Surgical Technology International"
        ),
        HealthFact(
            id: "shoulders-scapula",
            category: "Shoulder Stability",
            text: "Brief scapular retractions counter rounded desk posture by offloading overworked upper trapezius fibers and restoring shoulder-blade balance.",
            source: "EU-OSHA 2021; Active Microbreak Trials"
        ),
        HealthFact(
            id: "chest-breathing",
            category: "Thoracic Mobility",
            text: "Opening the anterior chest wall counteracts slouched keyboard posture and gives your diaphragm room for calmer, deeper breaths.",
            source: "Postural Counter-Stretch & Autonomic Literature"
        ),
        HealthFact(
            id: "hips-flexors",
            category: "Hip Mobility",
            text: "Unbroken sitting holds hip flexors in a shortened position and lowers glute activation. Brief hip opening reduces lower-back tug when standing.",
            source: "Prolonged Sitting Biomechanics Literature"
        ),
        HealthFact(
            id: "legs-quads",
            category: "Lower Body",
            text: "Standing and lengthening the large quadriceps muscles resets pelvic alignment and boosts lower-body circulation after desk blocks.",
            source: "Anterior Chain Counter-Posture Guidelines"
        ),
        HealthFact(
            id: "calves-venous",
            category: "Venous Return",
            text: "Your calf muscles act as a secondary vascular pump—slow heel raises actively push pooled blood back upward after prolonged sitting.",
            source: "Lower-Limb Hemodynamics & Sedentary Physiology"
        ),
        HealthFact(
            id: "sitting-cap",
            category: "Ergonomic Cap",
            text: "Observational studies associate sitting bouts under 30 minutes with significantly better cardiometabolic markers than unbroken 60+ minute blocks.",
            source: "Diaz et al., Annals of Internal Medicine 2017"
        ),
        HealthFact(
            id: "breath-cortisol",
            category: "Autonomic Reset",
            text: "Cyclic sighing and slow exhale-weighted breathing (4-4-6 cadence) measurably reduce physiological arousal and improve mood in minutes.",
            source: "Balban et al., Cell Reports Medicine 2023"
        ),
        HealthFact(
            id: "disc-nutrition",
            category: "Spine Health",
            text: "Intervertebral discs rely on gentle cyclical loading and unloading rather than static posture to exchange fluid and nutrients.",
            source: "Spine Biomechanics Literature"
        ),
        HealthFact(
            id: "carpal-tunnel",
            category: "Wrists",
            text: "Gentle, pain-free finger and wrist tendon glides relieve pressure in the narrow carpal tunnel without aggravating sensitive nerves.",
            source: "AAOS Ergonomic Guidelines"
        )
    ]

    public static func fact(for region: BodyRegion) -> HealthFact {
        let targetID: String
        switch region {
        case .eyes: targetID = "eye-2020"
        case .cardio: targetID = "glucose-walk"
        case .neck: targetID = "neck-load"
        case .shoulders: targetID = "shoulders-scapula"
        case .chest: targetID = "chest-breathing"
        case .wrists: targetID = "carpal-tunnel"
        case .spine: targetID = "disc-nutrition"
        case .hips: targetID = "hips-flexors"
        case .legs: targetID = "legs-quads"
        case .calves: targetID = "calves-venous"
        }
        return facts.first { $0.id == targetID } ?? facts[0]
    }
}
