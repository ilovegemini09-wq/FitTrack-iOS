import Foundation

public enum FitTrackDeepLink: Equatable, Sendable {
    case activeWorkout
    case quickStart
    case startUpNextProgramDay(programId: String?, dayId: String?)
    case home

    public static let scheme = "fittrack"

    public static func url(for link: FitTrackDeepLink) -> URL {
        var components = URLComponents()
        components.scheme = scheme

        switch link {
        case .home:
            components.host = "home"
        case .activeWorkout:
            components.host = "workout"
            components.path = "/active"
        case .quickStart:
            components.host = "workout"
            components.path = "/quick"
        case .startUpNextProgramDay(let programId, let dayId):
            components.host = "workout"
            components.path = "/program-next"
            var queryItems: [URLQueryItem] = []
            if let programId, !programId.isEmpty {
                queryItems.append(URLQueryItem(name: "programId", value: programId))
            }
            if let dayId, !dayId.isEmpty {
                queryItems.append(URLQueryItem(name: "dayId", value: dayId))
            }
            if !queryItems.isEmpty {
                components.queryItems = queryItems
            }
        }

        return components.url ?? URL(string: "\(scheme)://home")!
    }

    public static func parse(_ url: URL) -> FitTrackDeepLink? {
        guard url.scheme?.lowercased() == scheme else {
            return nil
        }

        let host = url.host?.lowercased() ?? ""
        let trimmedPath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()

        switch host {
        case "home":
            return .home
        case "workout":
            switch trimmedPath {
            case "active", "":
                return .activeWorkout
            case "quick":
                return .quickStart
            case "program-next":
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let programId = items.first(where: { $0.name == "programId" })?.value
                let dayId = items.first(where: { $0.name == "dayId" })?.value
                return .startUpNextProgramDay(
                    programId: programId?.isEmpty == false ? programId : nil,
                    dayId: dayId?.isEmpty == false ? dayId : nil
                )
            default:
                return .activeWorkout
            }
        default:
            return nil
        }
    }
}
