import Foundation

struct ZoomUserProfile: Codable {
    let id: String
    let email: String
    let firstName: String
    let lastName: String
    let displayName: String?
    let picURL: String?

    enum CodingKeys: String, CodingKey {
        case id, email
        case firstName = "first_name"
        case lastName = "last_name"
        case displayName = "display_name"
        case picURL = "pic_url"
    }

    var fullName: String {
        if let name = displayName, !name.isEmpty { return name }
        let name = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? email : name
    }
}
