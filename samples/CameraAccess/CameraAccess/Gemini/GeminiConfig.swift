import Foundation

enum GeminiConfig {
  static let websocketBaseURL = "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent"
  static var model: String { "models/gemini-3.8-live" }
  /// thinkingConfig is a native-audio feature; the half-cascade model rejects it.
  static var supportsThinkingConfig: Bool { model.contains("native-audio") }

  static let inputAudioSampleRate: Double = 16000
  static let outputAudioSampleRate: Double = 24000
  static let audioChannels: UInt32 = 1
  static let audioBitsPerSample: UInt32 = 16

  static let videoFrameInterval: TimeInterval = 1.0
  // Ambient frames stay cheap; they exist to tell the model roughly what is in
  // front of the user, once a second.
  static let videoJPEGQuality: CGFloat = 0.6
  /// Quality for a deliberate still. Thin glyphs are exactly what JPEG discards
  /// first, so anything meant to be *read* is encoded near-lossless -- one frame
  /// at 0.95 costs less than a second of ambient streaming.
  static let stillJPEGQuality: CGFloat = 0.95

  static var systemInstruction: String { SettingsManager.shared.geminiSystemPrompt }

  static let defaultSystemInstruction = """
    Answer briefly in the user’s language. Describe only what you can see or hear. Ask for a clearer view when uncertain. You have no external tools.
    """

  // User-configurable values (Settings screen overrides, falling back to Secrets.swift)
  static var apiKey: String { SettingsManager.shared.geminiAPIKey }
  static var openClawHost: String { SettingsManager.shared.openClawHost }
  static var openClawPort: Int { SettingsManager.shared.openClawPort }
  static var openClawHookToken: String { SettingsManager.shared.openClawHookToken }
  static var openClawGatewayToken: String { SettingsManager.shared.openClawGatewayToken }

  static func websocketURL() -> URL? {
    guard apiKey != "YOUR_GEMINI_API_KEY" && !apiKey.isEmpty else { return nil }
    return URL(string: websocketBaseURL)
  }

  static var isConfigured: Bool {
    return apiKey != "YOUR_GEMINI_API_KEY" && !apiKey.isEmpty
  }

  static var isOpenClawConfigured: Bool {
    return openClawGatewayToken != "YOUR_OPENCLAW_GATEWAY_TOKEN"
      && !openClawGatewayToken.isEmpty
      && openClawHost != "http://YOUR_MAC_HOSTNAME.local"
  }

  // MARK: - Action agent backend (self-hosted OpenClaw or cloud gateway)

  static var agentBackend: AgentBackend { SettingsManager.shared.agentBackend }

  /// Base URL of the active agent backend, scheme included.
  static var agentBaseURL: String {
    switch agentBackend {
    case .selfHosted: return "\(openClawHost):\(openClawPort)"
    case .cloud: return SettingsManager.shared.cloudGatewayURL
    }
  }

  static var agentToken: String {
    switch agentBackend {
    case .selfHosted: return openClawGatewayToken
    case .cloud: return SettingsManager.shared.cloudGatewayToken
    }
  }

  static var isAgentConfigured: Bool { false }
}
