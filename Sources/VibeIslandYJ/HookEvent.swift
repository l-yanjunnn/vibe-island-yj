import Foundation

/// Represents a hook event from Claude Code
struct HookEvent: Codable {
    let sessionId: String
    let hookEventName: String
    let cwd: String?
    let transcriptPath: String?

    // Event-specific fields
    let toolName: String?
    let toolInput: AnyCodable?
    let toolUseId: String?
    let prompt: String?
    let message: String?
    let title: String?
    let source: String?
    let notificationType: String?
    let agentId: String?
    let agentType: String?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case hookEventName = "hook_event_name"
        case cwd
        case transcriptPath = "transcript_path"
        case toolName = "tool_name"
        case toolInput = "tool_input"
        case toolUseId = "tool_use_id"
        case prompt
        case message
        case title
        case source
        case notificationType = "notification_type"
        case agentId = "agent_id"
        case agentType = "agent_type"
        case error
    }
}

/// Type-erased Codable wrapper for arbitrary JSON values
struct AnyCodable: Codable {
    let value: Any

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            value = str
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let dict = try? container.decode([String: AnyCodable].self) {
            value = dict.mapValues { $0.value }
        } else if let arr = try? container.decode([AnyCodable].self) {
            value = arr.map { $0.value }
        } else {
            value = NSNull()
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if let str = value as? String { try container.encode(str) }
        else if let int = value as? Int { try container.encode(int) }
        else if let double = value as? Double { try container.encode(double) }
        else if let bool = value as? Bool { try container.encode(bool) }
        else { try container.encodeNil() }
    }

    /// Try to extract a string from nested dict
    var stringValue: String? { value as? String }
    var dictValue: [String: Any]? { value as? [String: Any] }
}
