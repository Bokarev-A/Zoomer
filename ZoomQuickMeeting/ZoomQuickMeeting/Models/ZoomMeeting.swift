import Foundation

struct ZoomMeeting: Codable {
    let id: Int64
    let joinURL: String
    let password: String?
    let startURL: String?
    let topic: String

    enum CodingKeys: String, CodingKey {
        case id
        case joinURL = "join_url"
        case password
        case startURL = "start_url"
        case topic
    }
}

struct CreateMeetingRequest: Codable {
    let topic: String
    let type: Int
    let settings: MeetingSettings

    init(topic: String, settings: MeetingSettings) {
        self.topic = topic
        self.type = 1
        self.settings = settings
    }

    struct MeetingSettings: Codable {
        let joinBeforeHost: Bool
        let waitingRoom: Bool
        let approvalType: Int

        enum CodingKeys: String, CodingKey {
            case joinBeforeHost = "join_before_host"
            case waitingRoom = "waiting_room"
            case approvalType = "approval_type"
        }
    }
}
