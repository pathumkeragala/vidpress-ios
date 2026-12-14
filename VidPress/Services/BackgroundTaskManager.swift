import BackgroundTasks
import UIKit

/// Keeps a conversion alive when the user leaves the app.
///
/// On iOS 26+ a `BGContinuedProcessingTask` shows system progress UI and can run for the
/// whole job; on earlier versions `beginBackgroundTask` buys the ~30 s iOS grants so a brief
/// app switch doesn't kill the encode.
@MainActor
final class BackgroundTaskManager {
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    private var continuedTask: AnyObject?
    private var onExpiration: (() -> Void)?
    private var title = ""

    static var taskIdentifierPrefix: String {
        (Bundle.main.bundleIdentifier ?? "app.vidpress") + ".transcode"
    }

    func begin(title: String, onExpiration: @escaping () -> Void) {
        self.onExpiration = onExpiration
        self.title = title
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "VidPress conversion") { [weak self] in
            // Only cancel on expiry when no continued-processing task is covering us.
            guard let self else { return }
            if self.continuedTask == nil { self.onExpiration?() }
            self.endLegacyTask()
        }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            submitContinuedProcessing(title: title)
        }
        #endif
    }

    func update(fraction: Double, subtitle: String) {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let task = continuedTask as? BGContinuedProcessingTask {
            task.progress.totalUnitCount = 100
            task.progress.completedUnitCount = Int64((fraction * 100).rounded())
            task.updateTitle(title, subtitle: subtitle)
        }
        #endif
    }

    func end(success: Bool) {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let task = continuedTask as? BGContinuedProcessingTask {
            task.setTaskCompleted(success: success)
        }
        #endif
        continuedTask = nil
        onExpiration = nil
        endLegacyTask()
    }

    private func endLegacyTask() {
        guard backgroundTaskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTaskID)
        backgroundTaskID = .invalid
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private func submitContinuedProcessing(title: String) {
        let identifier = "\(Self.taskIdentifierPrefix).\(UUID().uuidString)"
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { [weak self] task in
            guard let task = task as? BGContinuedProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            MainActor.assumeIsolated {
                guard let self else {
                    task.setTaskCompleted(success: false)
                    return
                }
                self.continuedTask = task
                task.expirationHandler = { [weak self] in
                    Task { @MainActor in
                        self?.onExpiration?()
                        self?.continuedTask = nil
                    }
                }
            }
        }
        guard registered else { return }
        let request = BGContinuedProcessingTaskRequest(identifier: identifier, title: title, subtitle: "Starting…")
        request.strategy = .fail
        try? BGTaskScheduler.shared.submit(request)
    }
    #endif
}
