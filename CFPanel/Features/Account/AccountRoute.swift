import Foundation

/// Where the Platform tab can navigate. Projects and scripts are referred to by name, so a pushed screen
/// always shows the current state of its catalog.
enum AccountRoute: Hashable {
    enum PagesPage: Hashable {
        case detail
        case deployments
        case domains
        case operations
    }

    enum WorkerPage: Hashable {
        case detail
        case exposure
        case releases
        case configuration
    }

    case pages
    case workers
    case dataServices
    case pagesProject(id: PagesProject.ID, PagesPage)
    case worker(scriptName: String, WorkerPage)
}
