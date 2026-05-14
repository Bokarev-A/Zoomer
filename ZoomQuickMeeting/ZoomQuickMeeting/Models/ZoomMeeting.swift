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

struct CreateMeetingRequest: Encodable {
    let topic: String
    let type: Int = 1
    let settings: MeetingSettings

    struct MeetingSettings: Encodable {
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
