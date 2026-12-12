import Foundation
import HealthKit
import WatchConnectivity

/// Bridges Apple Watch (watchOS) heart-rate / SpO2 / fall-detection events
/// and HealthKit HKWorkoutSession background execution to the Flutter layer.
final class KalkanWatchSessionManager: NSObject, WCSessionDelegate {
    static let shared = KalkanWatchSessionManager()
    private let healthStore = HKHealthStore()

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func requestHealthKitAuthorization(completion: @escaping (Bool) -> Void) {
        guard HKHealthStore.isHealthDataAvailable(),
              let hr = HKObjectType.quantityType(forIdentifier: .heartRate),
              let spo2 = HKObjectType.quantityType(forIdentifier: .oxygenSaturation) else {
            completion(false)
            return
        }
        healthStore.requestAuthorization(toShare: nil, read: [hr, spo2]) { ok, _ in
            completion(ok)
        }
    }

    func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {}

    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        // Forwarded to Flutter EventChannel: e.g. {"type": "spo2Low", "value": 87}
        NotificationCenter.default.post(
            name: Notification.Name("KalkanWatchTelemetry"),
            object: nil,
            userInfo: message
        )
    }
}
