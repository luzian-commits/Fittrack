import Foundation
import HealthKit

@MainActor
final class HealthKitManager: ObservableObject {
    private let healthStore = HKHealthStore()

    @Published var steps: Double = 0
    @Published var distance: Double = 0
    @Published var activeCalories: Double = 0
    @Published var isAuthorized = false
    @Published var errorMessage: String?

    func requestAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            errorMessage = "Apple Health ist nicht verfügbar."
            return
        }

        let identifiers: [HKQuantityTypeIdentifier] = [
            .stepCount,
            .distanceWalkingRunning,
            .activeEnergyBurned
        ]

        let readTypes = Set(identifiers.compactMap {
            HKObjectType.quantityType(forIdentifier: $0)
        })

        do {
            try await healthStore.requestAuthorization(
                toShare: [],
                read: readTypes
            )
            isAuthorized = true
            await refreshToday()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refreshToday() async {
        async let stepValue = fetchToday(.stepCount, unit: .count())
        async let distanceValue = fetchToday(
            .distanceWalkingRunning,
            unit: .meter()
        )
        async let calorieValue = fetchToday(
            .activeEnergyBurned,
            unit: .kilocalorie()
        )

        steps = await stepValue
        distance = await distanceValue
        activeCalories = await calorieValue
    }

    private func fetchToday(
        _ identifier: HKQuantityTypeIdentifier,
        unit: HKUnit
    ) async -> Double {
        guard let type = HKQuantityType.quantityType(
            forIdentifier: identifier
        ) else {
            return 0
        }

        let start = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(
            withStart: start,
            end: Date(),
            options: .strictStartDate
        )

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, _ in
                let value = statistics?
                    .sumQuantity()?
                    .doubleValue(for: unit) ?? 0

                continuation.resume(returning: value)
            }

            healthStore.execute(query)
        }
    }
}
