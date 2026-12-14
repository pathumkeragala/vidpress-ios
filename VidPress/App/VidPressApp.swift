import SwiftUI

@main
struct VidPressApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(.accentColor)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.path) {
            HomeView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .settings:
                        if let settings = model.settingsModel {
                            SettingsScreen(viewModel: settings)
                        }
                    case .progress:
                        if let job = model.job {
                            ProgressScreen(job: job)
                        }
                    case .result:
                        if let job = model.job, let item = job.historyItem {
                            ResultScreen(item: item, sourceThumbnail: job.source.thumbnail,
                                         onSaved: { job.markSavedToPhotos() }, isFreshResult: true)
                        }
                    case .history(let id):
                        if let item = model.history.items.first(where: { $0.id == id }) {
                            ResultScreen(item: item, sourceThumbnail: nil, onSaved: {
                                var updated = item
                                updated.savedToPhotos = true
                                model.history.update(updated)
                            }, isFreshResult: false)
                        }
                    }
                }
        }
    }
}
