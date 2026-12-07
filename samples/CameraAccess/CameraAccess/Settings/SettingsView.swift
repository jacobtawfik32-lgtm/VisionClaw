import Foundation
import SwiftUI
import AVFoundation

/// Reachability of the hosted gateway, resolved by an actual authenticated
/// request. "Configured" and "working" are different things -- a wrong token
/// looks identical to a correct one until something calls the server.
enum GatewayStatus: Equatable {
  case checking
  case ready
  case notConfigured
  case unauthorized
  case unreachable(String)
}

private struct GatewayStatusLabel: View {
  let status: GatewayStatus

  var body: some View {
    switch status {
    case .checking:
      ProgressView()
    case .ready:
      Label("Connected", systemImage: "checkmark.circle.fill")
        .foregroundStyle(.green)
        .labelStyle(.titleAndIcon)
    case .notConfigured:
      Text("Not set up")
        .foregroundStyle(.secondary)
    case .unauthorized:
      Label("Token rejected", systemImage: "exclamationmark.triangle.fill")
        .foregroundStyle(.orange)
        .labelStyle(.titleAndIcon)
    case .unreachable(let why):
      Label(why, systemImage: "exclamationmark.triangle.fill")
        .foregroundStyle(.orange)
        .labelStyle(.titleAndIcon)
    }
  }
}

struct SettingsView: View {
  @Environment(\.dismiss) private var dismiss
  private let settings = SettingsManager.shared

  @State private var geminiAPIKey: String = ""
  @State private var selectedBackend: AgentBackend = .selfHosted
  @State private var cloudGatewayURL: String = ""
  @State private var cloudGatewayToken: String = ""
  @State private var openClawHost: String = ""
  @State private var openClawPort: String = ""
  @State private var openClawHookToken: String = ""
  @State private var openClawGatewayToken: String = ""
  @State private var geminiSystemPrompt: String = ""
  @State private var speakerOutputEnabled: Bool = false
  @State private var videoStreamingEnabled: Bool = true
  @State private var proactiveNotificationsEnabled: Bool = true
  @State private var showResetConfirmation = false
  @State private var gatewayStatus: GatewayStatus = .checking
  // Applies immediately rather than on Save: the root view observes the same
  // key and swaps the capture pipeline live.
  @AppStorage(CaptureSource.defaultsKey) private var captureSourceRaw = CaptureSource.iPhoneCamera.rawValue
  @AppStorage(VoiceEngine.defaultsKey) private var voiceEngineRaw = VoiceEngine.natural.rawValue

  var body: some View {
    NavigationView {
      Form {
        Section("Ronie Go") {
          NavigationLink("Ask Ronie", destination: RonieChatView())
        }
        Section(header: Text("Gemini Live"), footer: Text("Camera and microphone data go directly to Google during a live session. Gemini API use requires age 18+. The key stays in memory until you quit. Leave blank for camera preview.")) {
          SecureField("Gemini API key", text: $geminiAPIKey)
            .textInputAutocapitalization(.never)
            .disableAutocorrection(true)
        }
        Section(header: Text("Camera"), footer: Text(captureSourceRaw == CaptureSource.glasses.rawValue
          ? "Streams from your Meta glasses. Connecting them happens on the main screen."
          : "Uses this phone's camera. The app opens straight into it, with voice ready.")) {
          Picker("Source", selection: $captureSourceRaw) {
            ForEach(CaptureSource.allCases, id: \.rawValue) { source in
              Text(source.label).tag(source.rawValue)
            }
          }
          .pickerStyle(.segmented)
        }

        Section(header: Text("Audio"), footer: Text("Route audio output to the iPhone speaker instead of glasses. Useful for demos where others need to hear.")) {
          Toggle("Speaker Output", isOn: $speakerOutputEnabled)
        }

        Section(header: Text("Video"), footer: Text("Disable video streaming to save battery. Audio remains active for voice-only interaction.")) {
          Toggle("Video Streaming", isOn: $videoStreamingEnabled)
        }

        Section(header: Text("System Prompt"), footer: Text("Customize the AI assistant's behavior and personality. Changes take effect on the next Gemini session.")) {
          TextEditor(text: $geminiSystemPrompt)
            .font(.system(.body, design: .monospaced))
            .frame(minHeight: 200)
        }


        Section {
          Button("Reset to Defaults") {
            showResetConfirmation = true
          }
          .foregroundColor(.red)
        }
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .navigationBarLeading) {
          Button("Cancel") {
            dismiss()
          }
        }
        ToolbarItem(placement: .navigationBarTrailing) {
          Button("Save") {
            save()
            dismiss()
          }
          .fontWeight(.semibold)
        }
      }
      .alert("Reset Settings", isPresented: $showResetConfirmation) {
        Button("Reset", role: .destructive) {
          settings.resetAll()
          loadCurrentValues()
        }
        Button("Cancel", role: .cancel) {}
      } message: {
        Text("This will reset all settings to the values built into the app.")
      }
      .onAppear {
        loadCurrentValues()
      }
    }
  }

  /// Ask the gateway for something that needs a valid token. /apps is the
  /// cheapest such route, and distinguishing 401 from a transport failure is
  /// the whole point -- they need opposite fixes.
  private func refreshGatewayStatus() async {
    guard selectedBackend == .cloud else { return }
    gatewayStatus = .checking
    guard GeminiConfig.isAgentConfigured,
          let url = URL(string: "\(GeminiConfig.agentBaseURL)/apps") else {
      gatewayStatus = .notConfigured
      return
    }

    var request = URLRequest(url: url)
    request.timeoutInterval = 15
    request.setValue("Bearer \(GeminiConfig.agentToken)", forHTTPHeaderField: "Authorization")

    do {
      let (_, response) = try await URLSession.shared.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      switch code {
      case 200: gatewayStatus = .ready
      case 401, 403: gatewayStatus = .unauthorized
      default: gatewayStatus = .unreachable("Server error \(code)")
      }
    } catch {
      gatewayStatus = .unreachable("Unreachable")
    }
  }

  private func loadCurrentValues() {
    geminiAPIKey = settings.geminiAPIKey
    geminiSystemPrompt = settings.geminiSystemPrompt
    selectedBackend = settings.agentBackend
    cloudGatewayURL = settings.cloudGatewayURL
    cloudGatewayToken = settings.cloudGatewayToken
    openClawHost = settings.openClawHost
    openClawPort = String(settings.openClawPort)
    openClawHookToken = settings.openClawHookToken
    openClawGatewayToken = settings.openClawGatewayToken
    speakerOutputEnabled = settings.speakerOutputEnabled
    videoStreamingEnabled = settings.videoStreamingEnabled
    proactiveNotificationsEnabled = settings.proactiveNotificationsEnabled
  }

  private func save() {
    settings.geminiAPIKey = geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
    settings.geminiSystemPrompt = geminiSystemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
    settings.agentBackend = selectedBackend
    settings.cloudGatewayURL = cloudGatewayURL.trimmingCharacters(in: .whitespacesAndNewlines)
    settings.cloudGatewayToken = cloudGatewayToken.trimmingCharacters(in: .whitespacesAndNewlines)
    settings.openClawHost = openClawHost.trimmingCharacters(in: .whitespacesAndNewlines)
    if let port = Int(openClawPort.trimmingCharacters(in: .whitespacesAndNewlines)) {
      settings.openClawPort = port
    }
    settings.openClawHookToken = openClawHookToken.trimmingCharacters(in: .whitespacesAndNewlines)
    settings.openClawGatewayToken = openClawGatewayToken.trimmingCharacters(in: .whitespacesAndNewlines)
    settings.speakerOutputEnabled = speakerOutputEnabled
    settings.videoStreamingEnabled = videoStreamingEnabled
    settings.proactiveNotificationsEnabled = proactiveNotificationsEnabled
  }
}

private struct RonieChatView: View {
  @State private var pairingCode = ""
  @State private var prompt = ""
  @State private var answer = ""
  @State private var failure: String?
  @State private var request: Task<Void, Never>?
  @State private var speech = AVSpeechSynthesizer()

  var body: some View {
    Form {
      Section("Pair with your Ronie server") {
        SecureField("Paste Ronie pairing code", text: $pairingCode)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
      }
      Section("Ask Ronie") {
        TextField("Your question", text: $prompt, axis: .vertical)
        Button("Send") { send() }
          .disabled(request != nil || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || pairingCode.isEmpty)
        if request != nil {
          ProgressView()
          Button("Cancel") { request?.cancel() }
        }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if !answer.isEmpty {
        Section("Answer") {
          Text(answer).textSelection(.enabled)
          Button("Read aloud") {
            speech.stopSpeaking(at: .immediate)
            speech.speak(AVSpeechUtterance(string: answer))
          }
        }
      }
    }
    .navigationTitle("Ronie Go")
    .onDisappear {
      request?.cancel()
      speech.stopSpeaking(at: .immediate)
    }
  }

  private func send() {
    let question = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    let code = pairingCode
    answer = ""
    failure = nil
    request = Task { @MainActor in
      defer { request = nil }
      do {
        answer = try await RonieBrain.ask(question, pairingCode: code)
      } catch {
        if !Task.isCancelled {
          failure = (error as? RonieBrain.Failure)?.errorDescription ?? "Could not reach the Ronie server."
        }
      }
    }
  }
}

private enum RonieBrain {
  struct Pairing: Decodable {
    let app: String
    let token: String
    let url: String
  }

  enum Failure: LocalizedError {
    case pairing, rejected, response, timeout

    var errorDescription: String? {
      switch self {
      case .pairing: return "Paste a Ronie pairing code with a secure WebSocket address (wss://)."
      case .rejected: return "The Ronie server rejected the connection. Check the pairing code."
      case .response: return "The Ronie server could not answer this question."
      case .timeout: return "The Ronie server took too long to answer."
      }
    }
  }

  static func ask(_ prompt: String, pairingCode: String) async throws -> String {
    guard let pairing = try? JSONDecoder().decode(Pairing.self, from: Data(pairingCode.utf8)),
          pairing.app == "ronie", !pairing.token.isEmpty,
          var endpoint = URLComponents(string: pairing.url),
          endpoint.scheme?.lowercased() == "wss", endpoint.host != nil,
          endpoint.user == nil, endpoint.password == nil,
          endpoint.query == nil, endpoint.fragment == nil else {
      throw Failure.pairing
    }
    endpoint.path = endpoint.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    endpoint.path = endpoint.path.isEmpty ? "/ws/phone" : "/\(endpoint.path)/ws/phone"
    guard let url = endpoint.url else { throw Failure.pairing }

    let socket = URLSession.shared.webSocketTask(with: url)
    socket.resume()
    defer { socket.cancel(with: .normalClosure, reason: nil) }

    return try await withTaskCancellationHandler {
      try await withThrowingTaskGroup(of: String.self) { group in
        group.addTask {
          let hello = UUID().uuidString
          try await send(socket, "hello", id: hello, payload: [
            "role": "phone", "device": "iPhone", "token": pairing.token
          ])
          let welcome = try await receive(socket, id: hello)
          guard welcome["type"] as? String == "welcome" else { throw Failure.rejected }

          let question = UUID().uuidString
          try await send(socket, "llm.request", id: question, payload: [
            "task": "general", "prompt": prompt
          ])
          let response = try await receive(socket, id: question)
          guard response["type"] as? String == "llm.response",
                let payload = response["payload"] as? [String: Any],
                let text = payload["text"] as? String, !text.isEmpty else {
            throw Failure.response
          }
          return text
        }
        group.addTask {
          try await Task.sleep(for: .seconds(45))
          throw Failure.timeout
        }
        defer {
          socket.cancel(with: .normalClosure, reason: nil)
          group.cancelAll()
        }
        guard let result = try await group.next() else { throw Failure.response }
        return result
      }
    } onCancel: {
      socket.cancel(with: .goingAway, reason: nil)
    }
  }

  private static func send(
    _ socket: URLSessionWebSocketTask, _ type: String, id: String, payload: [String: String]
  ) async throws {
    let envelope: [String: Any] = [
      "v": 1, "type": type, "id": id, "ts": Date().timeIntervalSince1970, "payload": payload
    ]
    let data = try JSONSerialization.data(withJSONObject: envelope)
    try await socket.send(.string(String(decoding: data, as: UTF8.self)))
  }

  private static func receive(_ socket: URLSessionWebSocketTask, id: String) async throws -> [String: Any] {
    while true {
      let message: URLSessionWebSocketTask.Message
      do {
        message = try await socket.receive()
      } catch {
        if socket.closeCode.rawValue == 4401 { throw Failure.rejected }
        throw error
      }
      guard case .string(let text) = message,
            let envelope = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
            envelope["id"] as? String == id else { continue }
      return envelope
    }
  }
}
