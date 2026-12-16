import ActivityKit
import Foundation

public struct WorkoutActivityAttributes: ActivityAttributes, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public var workoutTitle: String
        public var currentExerciseName: String
        public var nextSetSummary: String
        public var completedSets: Int
        public var totalSets: Int
        public var hasUncompletedSet: Bool
        public var restStartDate: Date?
        public var restEndDate: Date?
        public var restTotalSec: Int?
        public var languageCode: String
        public var nextExerciseName: String?

        public var displayNextExerciseName: String {
            if let next = nextExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines), !next.isEmpty {
                return next
            }
            return currentExerciseName
        }

        public init(
            workoutTitle: String,
            currentExerciseName: String,
            nextSetSummary: String,
            completedSets: Int,
            totalSets: Int,
            hasUncompletedSet: Bool,
            restStartDate: Date? = nil,
            restEndDate: Date? = nil,
            restTotalSec: Int? = nil,
            languageCode: String = "en",
            nextExerciseName: String? = nil
        ) {
            self.workoutTitle = workoutTitle
            self.currentExerciseName = currentExerciseName
            self.nextSetSummary = nextSetSummary
            self.completedSets = max(0, completedSets)
            self.totalSets = max(0, totalSets)
            self.hasUncompletedSet = hasUncompletedSet
            self.restStartDate = restStartDate
            self.restEndDate = restEndDate
            self.restTotalSec = restTotalSec
            self.languageCode = languageCode
            self.nextExerciseName = nextExerciseName
        }

        public func isResting(at date: Date = Date()) -> Bool {
            guard let restEndDate else { return false }
            return restEndDate > date
        }
    }

    public var workoutId: String
    public var startedAt: Date

    public init(workoutId: String, startedAt: Date) {
        self.workoutId = workoutId
        self.startedAt = startedAt
    }
}
