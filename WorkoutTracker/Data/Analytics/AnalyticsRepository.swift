import Foundation

struct AnalyticsRepository: Sendable {
    struct TodaySnapshot: Equatable, Sendable {
        var pinnedTemplate: TemplateReference?
        var quickStartTemplates: [TemplateReference]
        var templateReferenceCount: Int
        var sessionsLast30Days: Int
        var recentPersonalRecords: [PersonalRecord]
        var recentSessions: [CompletedSession]
    }

    struct ProgressSnapshot: Equatable, Sendable {
        var overview: ProgressOverview
        var personalRecords: [PersonalRecord]
        var exerciseSummaries: [ExerciseAnalyticsSummary]
        var selectedExerciseID: UUID?
        var firstSessionDate: Date?
    }

    struct DerivedStoreSnapshot: Equatable, Sendable {
        var today: TodaySnapshot
        var progress: ProgressSnapshot
    }

    struct SessionAnalyticsSnapshot: Codable, Equatable, Sendable {
        var overview: ProgressOverview
        var personalRecords: [PersonalRecord]
        var exerciseSummaries: [ExerciseAnalyticsSummary]
        var recentPersonalRecords: [PersonalRecord]
        var recentSessions: [CompletedSession]
        var firstSessionDate: Date?
        var workoutDayCounts: [Date: Int]
    }

    struct CompletedSessionResult: Sendable {
        var finishSummary: SessionFinishSummary
        var payloads: [SessionExercisePayload]
    }

    private struct ExerciseAnalyticsAccumulator {
        var exerciseID: UUID
        var fallbackDisplayName: String
        var totalVolume: Double
        var currentPR: PersonalRecord?
        var points: [ProgressPoint]

        init(exerciseID: UUID, fallbackDisplayName: String) {
            self.exerciseID = exerciseID
            self.fallbackDisplayName = fallbackDisplayName
            self.totalVolume = 0
            self.currentPR = nil
            self.points = []
        }
    }

    private struct BlockAnalysis {
        var completedSetCount: Int
        var volume: Double
        var payload: SessionExercisePayload?
        var newRecords: [PersonalRecord]
    }

    private struct SessionAnalysis {
        var completedSetCount = 0
        var totalVolume = 0.0
        var trackedVolume = 0.0
        var newRecords: [PersonalRecord] = []
        var fallbackDisplayNamesByExerciseID: [UUID: String] = [:]
        var totalVolumeByExerciseID: [UUID: Double] = [:]
        var payloadsByExerciseID: [UUID: SessionExercisePayload] = [:]
        var orderedExerciseIDs: [UUID] = []

        var payloads: [SessionExercisePayload] {
            orderedExerciseIDs.compactMap { payloadsByExerciseID[$0] }
        }
    }

    func makeOverview(sessions: [CompletedSession], now: Date = .now) -> ProgressOverview {
        guard !sessions.isEmpty else {
            return .empty
        }

        let calendar = Calendar.autoupdatingCurrent
        let startOfToday = calendar.startOfDay(for: now)
        let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: startOfToday)?.start ?? startOfToday
        let last30Days = AnalyticsDefaults.rollingWindowStart(from: startOfToday, calendar: calendar)
        let firstSessionDate = sessions.first?.completedAt ?? startOfToday

        var totalVolume = 0.0
        var sessionsThisWeek = 0
        var sessionsLast30Days = 0

        for session in sessions {
            if session.completedAt >= startOfWeek {
                sessionsThisWeek += 1
            }

            if session.completedAt >= last30Days {
                sessionsLast30Days += 1
            }

            for block in session.exercises {
                totalVolume += block.sets.reduce(0) { partialResult, row in
                    guard row.isCompleted else {
                        return partialResult
                    }

                    return partialResult + ((row.weight ?? 0) * Double(row.reps ?? 0))
                }
            }
        }

        let weeksSpan = AnalyticsDefaults.weeksSpan(from: firstSessionDate, to: startOfToday)
        return ProgressOverview(
            totalSessions: sessions.count,
            sessionsThisWeek: sessionsThisWeek,
            sessionsLast30Days: sessionsLast30Days,
            totalVolume: totalVolume,
            averageSessionsPerWeek: Double(sessions.count) / weeksSpan
        )
    }

    func updatingOverview(
        of snapshot: SessionAnalyticsSnapshot,
        sessions: [CompletedSession],
        now: Date = .now
    ) -> SessionAnalyticsSnapshot {
        var updatedSnapshot = snapshot
        if sessions.isEmpty, let firstSessionDate = snapshot.firstSessionDate {
            updatedSnapshot.overview = makeOverview(
                sessionCount: snapshot.overview.totalSessions,
                firstSessionDate: firstSessionDate,
                totalVolume: snapshot.overview.totalVolume,
                workoutDayCounts: snapshot.workoutDayCounts,
                now: now
            )
        } else {
            updatedSnapshot.overview = makeOverview(sessions: sessions, now: now)
        }
        return updatedSnapshot
    }

    func makeOverview(
        sessionCount: Int,
        firstSessionDate: Date,
        totalVolume: Double,
        workoutDayCounts: [Date: Int],
        now: Date = .now
    ) -> ProgressOverview {
        let calendar = Calendar.autoupdatingCurrent
        let startOfToday = calendar.startOfDay(for: now)
        let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: startOfToday)?.start ?? startOfToday
        let last30Days = AnalyticsDefaults.rollingWindowStart(from: startOfToday, calendar: calendar)
        let sessionsThisWeek = workoutDayCounts.reduce(0) { partialResult, entry in
            partialResult + (entry.key >= startOfWeek ? entry.value : 0)
        }
        let sessionsLast30Days = workoutDayCounts.reduce(0) { partialResult, entry in
            partialResult + (entry.key >= last30Days ? entry.value : 0)
        }

        return ProgressOverview(
            totalSessions: sessionCount,
            sessionsThisWeek: sessionsThisWeek,
            sessionsLast30Days: sessionsLast30Days,
            totalVolume: totalVolume,
            averageSessionsPerWeek: Double(sessionCount)
                / AnalyticsDefaults.weeksSpan(from: firstSessionDate, to: startOfToday)
        )
    }

    func finishSummary(
        for session: CompletedSession,
        previousBestByExerciseID: [UUID: Double],
        catalogByID: [UUID: ExerciseCatalogItem]
    ) -> SessionFinishSummary {
        completedSessionResult(
            for: session,
            previousBestByExerciseID: previousBestByExerciseID,
            catalogByID: catalogByID
        ).finishSummary
    }

    func completedSessionResult(
        for session: CompletedSession,
        previousBestByExerciseID: [UUID: Double],
        catalogByID: [UUID: ExerciseCatalogItem]
    ) -> CompletedSessionResult {
        var bestOneRepMaxByExerciseID = previousBestByExerciseID
        let analysis = analyzeSession(
            session,
            displayNameForBlock: { block in
                catalogByID[block.exerciseID]?.name ?? block.exerciseNameSnapshot
            },
            bestOneRepMaxByExerciseID: &bestOneRepMaxByExerciseID
        )

        return CompletedSessionResult(
            finishSummary: SessionFinishSummary(
                templateName: session.templateNameSnapshot,
                completedAt: session.completedAt,
                completedSetCount: analysis.completedSetCount,
                totalVolume: analysis.trackedVolume,
                personalRecords: analysis.newRecords
            ),
            payloads: analysis.payloads
        )
    }

    func makeSessionAnalyticsSnapshot(
        sessions: [CompletedSession],
        catalogByID: [UUID: ExerciseCatalogItem],
        now: Date = .now
    ) -> SessionAnalyticsSnapshot {
        guard !sessions.isEmpty else {
            return SessionAnalyticsSnapshot(
                overview: .empty,
                personalRecords: [],
                exerciseSummaries: [],
                recentPersonalRecords: [],
                recentSessions: [],
                firstSessionDate: nil,
                workoutDayCounts: [:]
            )
        }

        let chronologicalSessions = orderedSessionsIfNeeded(sessions)
        let calendar = Calendar.autoupdatingCurrent
        let startOfToday = calendar.startOfDay(for: now)
        let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: startOfToday)?.start ?? startOfToday
        let last30Days = AnalyticsDefaults.rollingWindowStart(from: startOfToday, calendar: calendar)
        let firstSessionDate = chronologicalSessions.first?.completedAt ?? startOfToday
        var totalVolume = 0.0
        var sessionsThisWeek = 0
        var sessionsLast30Days = 0
        var bestOneRepMaxByExerciseID: [UUID: Double] = [:]
        var personalRecords: [PersonalRecord] = []
        var exerciseAccumulatorsByID: [UUID: ExerciseAnalyticsAccumulator] = [:]
        var workoutDayCounts: [Date: Int] = [:]

        for session in chronologicalSessions {
            let completedDay = calendar.startOfDay(for: session.completedAt)
            workoutDayCounts[completedDay, default: 0] += 1

            if session.completedAt >= startOfWeek {
                sessionsThisWeek += 1
            }

            if session.completedAt >= last30Days {
                sessionsLast30Days += 1
            }

            let analysis = analyzeSession(
                session,
                displayNameForBlock: { block in
                    catalogByID[block.exerciseID]?.name ?? block.exerciseNameSnapshot
                },
                bestOneRepMaxByExerciseID: &bestOneRepMaxByExerciseID
            )
            personalRecords.append(contentsOf: analysis.newRecords)

            for (exerciseID, fallbackDisplayName) in analysis.fallbackDisplayNamesByExerciseID {
                let addedVolume = analysis.totalVolumeByExerciseID[exerciseID] ?? 0
                if exerciseAccumulatorsByID[exerciseID] == nil {
                    exerciseAccumulatorsByID[exerciseID] = ExerciseAnalyticsAccumulator(
                        exerciseID: exerciseID,
                        fallbackDisplayName: fallbackDisplayName
                    )
                }
                exerciseAccumulatorsByID[exerciseID]?.fallbackDisplayName = fallbackDisplayName
                exerciseAccumulatorsByID[exerciseID]?.totalVolume += addedVolume
            }

            for record in analysis.newRecords {
                exerciseAccumulatorsByID[record.exerciseID]?.currentPR = record
            }

            for payload in analysis.payloads {
                exerciseAccumulatorsByID[payload.exerciseID]?.points.append(
                    ProgressPoint(
                        sessionID: payload.sessionID,
                        date: payload.date,
                        topWeight: payload.topWeight,
                        estimatedOneRepMax: payload.estimatedOneRepMax,
                        volume: payload.volume
                    )
                )
            }

            totalVolume += analysis.totalVolume
        }

        let exerciseSummaries = exerciseAccumulatorsByID.values
            .map { accumulator in
                ExerciseAnalyticsSummary(
                    exerciseID: accumulator.exerciseID,
                    displayName: catalogByID[accumulator.exerciseID]?.name ?? accumulator.fallbackDisplayName,
                    pointCount: accumulator.points.count,
                    totalVolume: accumulator.totalVolume,
                    currentPR: accumulator.currentPR,
                    points: accumulator.points
                )
            }
            .sorted(by: { $0.displayName < $1.displayName })

        return SessionAnalyticsSnapshot(
            overview: ProgressOverview(
                totalSessions: chronologicalSessions.count,
                sessionsThisWeek: sessionsThisWeek,
                sessionsLast30Days: sessionsLast30Days,
                totalVolume: totalVolume,
                averageSessionsPerWeek: Double(chronologicalSessions.count)
                    / AnalyticsDefaults.weeksSpan(from: firstSessionDate, to: startOfToday)
            ),
            personalRecords: personalRecords,
            exerciseSummaries: exerciseSummaries,
            recentPersonalRecords: Array(personalRecords.suffix(AnalyticsDefaults.recentActivityLimit).reversed()),
            recentSessions: Array(chronologicalSessions.suffix(AnalyticsDefaults.recentActivityLimit).reversed()),
            firstSessionDate: firstSessionDate,
            workoutDayCounts: workoutDayCounts
        )
    }

    func makeDerivedStoreSnapshot(
        planSummaries: [PlanSummary],
        references: [TemplateReference],
        sessions: [CompletedSession],
        sessionAnalytics: SessionAnalyticsSnapshot,
        selectedExerciseID: UUID?,
        now: Date = .now
    ) -> DerivedStoreSnapshot {
        return DerivedStoreSnapshot(
            today: makeTodaySnapshot(
                planSummaries: planSummaries,
                references: references,
                sessions: sessions,
                sessionAnalytics: sessionAnalytics,
                now: now
            ),
            progress: makeProgressSnapshot(
                sessionAnalytics: sessionAnalytics,
                selectedExerciseID: selectedExerciseID
            )
        )
    }

    func makeTodaySnapshot(
        planSummaries: [PlanSummary],
        references: [TemplateReference],
        sessions: [CompletedSession],
        sessionAnalytics: SessionAnalyticsSnapshot,
        now: Date = .now
    ) -> TodaySnapshot {
        let selection = TemplateReferenceSelection.todaySelection(
            planSummaries: planSummaries,
            references: references,
            sessions: sessions,
            now: now
        )

        return TodaySnapshot(
            pinnedTemplate: selection.pinnedTemplate,
            quickStartTemplates: selection.quickStartTemplates,
            templateReferenceCount: references.count,
            sessionsLast30Days: sessionAnalytics.overview.sessionsLast30Days,
            recentPersonalRecords: sessionAnalytics.recentPersonalRecords,
            recentSessions: sessionAnalytics.recentSessions
        )
    }

    func makeProgressSnapshot(
        sessionAnalytics: SessionAnalyticsSnapshot,
        selectedExerciseID: UUID?
    ) -> ProgressSnapshot {
        ProgressSnapshot(
            overview: sessionAnalytics.overview,
            personalRecords: Array(sessionAnalytics.personalRecords.reversed()),
            exerciseSummaries: sessionAnalytics.exerciseSummaries,
            selectedExerciseID: ExerciseAnalyticsSelection.selectedExerciseID(
                selectedExerciseID,
                summaries: sessionAnalytics.exerciseSummaries
            ),
            firstSessionDate: sessionAnalytics.firstSessionDate
        )
    }

    func volume(for session: CompletedSession) -> Double {
        var bestOneRepMaxByExerciseID: [UUID: Double] = [:]
        return analyzeSession(
            session,
            displayNameForBlock: { $0.exerciseNameSnapshot },
            bestOneRepMaxByExerciseID: &bestOneRepMaxByExerciseID
        ).trackedVolume
    }

    func estimateOneRepMax(weight: Double, reps: Int) -> Double {
        guard reps > 0 else {
            return weight
        }

        return weight * (1 + Double(reps) / AnalyticsDefaults.oneRepMaxDivisor)
    }

    func sessionExercisePayloads(from session: CompletedSession) -> [SessionExercisePayload] {
        var bestOneRepMaxByExerciseID: [UUID: Double] = [:]
        return analyzeSession(
            session,
            displayNameForBlock: { $0.exerciseNameSnapshot },
            bestOneRepMaxByExerciseID: &bestOneRepMaxByExerciseID
        ).payloads
    }

    private func analyzeSession(
        _ session: CompletedSession,
        displayNameForBlock: (CompletedSessionExercise) -> String,
        bestOneRepMaxByExerciseID: inout [UUID: Double]
    ) -> SessionAnalysis {
        var sessionAnalysis = SessionAnalysis()

        for block in session.exercises {
            let displayName = displayNameForBlock(block)
            let blockAnalysis = analyze(
                block,
                in: session,
                displayName: displayName,
                bestOneRepMaxByExerciseID: &bestOneRepMaxByExerciseID
            )

            sessionAnalysis.completedSetCount += blockAnalysis.completedSetCount
            sessionAnalysis.totalVolume += blockAnalysis.volume
            if !blockAnalysis.newRecords.isEmpty {
                sessionAnalysis.newRecords.append(contentsOf: blockAnalysis.newRecords)
            }
            sessionAnalysis.fallbackDisplayNamesByExerciseID[block.exerciseID] = block.exerciseNameSnapshot
            sessionAnalysis.totalVolumeByExerciseID[block.exerciseID, default: 0] += blockAnalysis.volume

            guard let payload = blockAnalysis.payload else {
                continue
            }

            sessionAnalysis.trackedVolume += blockAnalysis.volume
            if let existingPayload = sessionAnalysis.payloadsByExerciseID[payload.exerciseID] {
                sessionAnalysis.payloadsByExerciseID[payload.exerciseID] = mergedSessionPayload(existingPayload, with: payload)
            } else {
                sessionAnalysis.payloadsByExerciseID[payload.exerciseID] = payload
                sessionAnalysis.orderedExerciseIDs.append(payload.exerciseID)
            }
        }

        sessionAnalysis.newRecords = deduplicatedSessionRecords(sessionAnalysis.newRecords)
        return sessionAnalysis
    }

    private func analyze(
        _ block: CompletedSessionExercise,
        in session: CompletedSession,
        displayName: String,
        bestOneRepMaxByExerciseID: inout [UUID: Double]
    ) -> BlockAnalysis {
        var completedSetCount = 0
        var blockVolume = 0.0
        var topWeight = 0.0
        var topReps = 0
        var hasProgressRow = false
        var bestOneRepMax = bestOneRepMaxByExerciseID[block.exerciseID] ?? .zero
        var bestRecordWeight = 0.0
        var bestRecordReps = 0
        var hasNewRecord = false

        for row in block.sets {
            guard row.isCompleted else {
                continue
            }
            completedSetCount += 1

            guard let weight = row.weight,
                let reps = row.reps,
                reps > 0,
                weight > 0
            else {
                continue
            }

            let rowVolume = weight * Double(reps)
            blockVolume += rowVolume

            guard row.setKind == .working else {
                continue
            }

            let estimatedOneRepMax = estimateOneRepMax(weight: weight, reps: reps)
            if estimatedOneRepMax > bestOneRepMax {
                bestOneRepMax = estimatedOneRepMax
                bestRecordWeight = weight
                bestRecordReps = reps
                hasNewRecord = true
            }

            if !hasProgressRow
                || weight > topWeight
                || (weight == topWeight && reps > topReps)
            {
                topWeight = weight
                topReps = reps
                hasProgressRow = true
            }
        }

        let newRecords: [PersonalRecord]
        if hasNewRecord {
            bestOneRepMaxByExerciseID[block.exerciseID] = bestOneRepMax
            newRecords = [
                PersonalRecord(
                    sessionID: session.id,
                    exerciseID: block.exerciseID,
                    displayName: displayName,
                    weight: bestRecordWeight,
                    reps: bestRecordReps,
                    estimatedOneRepMax: bestOneRepMax,
                    achievedAt: session.completedAt
                )
            ]
        } else {
            newRecords = []
        }

        let payload =
            hasProgressRow
            ? SessionExercisePayload(
                sessionID: session.id,
                exerciseID: block.exerciseID,
                displayName: displayName,
                date: session.completedAt,
                topWeight: topWeight,
                estimatedOneRepMax: estimateOneRepMax(weight: topWeight, reps: topReps),
                volume: blockVolume
            ) : nil

        return BlockAnalysis(
            completedSetCount: completedSetCount,
            volume: blockVolume,
            payload: payload,
            newRecords: newRecords
        )
    }

    private func mergedSessionPayload(
        _ currentPayload: SessionExercisePayload,
        with nextPayload: SessionExercisePayload
    ) -> SessionExercisePayload {
        let preferredPayload: SessionExercisePayload
        if nextPayload.topWeight > currentPayload.topWeight {
            preferredPayload = nextPayload
        } else if nextPayload.topWeight == currentPayload.topWeight,
            nextPayload.estimatedOneRepMax > currentPayload.estimatedOneRepMax
        {
            preferredPayload = nextPayload
        } else {
            preferredPayload = currentPayload
        }

        var mergedPayload = preferredPayload
        mergedPayload.volume = currentPayload.volume + nextPayload.volume
        return mergedPayload
    }

    private func deduplicatedSessionRecords(_ records: [PersonalRecord]) -> [PersonalRecord] {
        guard records.count > 1 else {
            return records
        }

        var bestRecordIndexByExerciseID: [UUID: Int] = [:]
        var bestRecords: [PersonalRecord] = []

        for record in records {
            if let existingIndex = bestRecordIndexByExerciseID[record.exerciseID] {
                if record.estimatedOneRepMax >= bestRecords[existingIndex].estimatedOneRepMax {
                    bestRecords[existingIndex] = record
                }
            } else {
                bestRecordIndexByExerciseID[record.exerciseID] = bestRecords.count
                bestRecords.append(record)
            }
        }

        return bestRecords
    }

    private func orderedSessionsIfNeeded(_ sessions: [CompletedSession]) -> [CompletedSession] {
        guard sessions.count > 1 else {
            return sessions
        }

        var previousCompletedAt = sessions[0].completedAt
        for session in sessions.dropFirst() {
            if session.completedAt < previousCompletedAt {
                return sessions.sorted(by: { $0.completedAt < $1.completedAt })
            }
            previousCompletedAt = session.completedAt
        }

        return sessions
    }

}

struct SessionExercisePayload: Sendable {
    var sessionID: UUID
    var exerciseID: UUID
    var displayName: String
    var date: Date
    var topWeight: Double
    var estimatedOneRepMax: Double
    var volume: Double
}
