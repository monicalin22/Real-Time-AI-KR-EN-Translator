#if DEBUG
import AVFoundation
import SwiftUI

/// The reel's conversation, voiced: the six lines of the Remotion reel's phone shot (LiveRecordingDemo),
/// spoken in the app's own ElevenLabs voices, as on the website's demo: the English lines in the English
/// female voice, the Korean lines in the Korean female voice. Translations show as text but aren't
/// voiced, also as on the website. The clips' real levels drive the voice glow and the orb (listening
/// while I talk, idle while the partner does), so every orb and conversation exploration can be judged
/// in motion. Started by "Play demo conversation" at the top of the live screen's debug panel, or
/// `-voicedDemo` at launch. Clips: Explorations/DemoAudio (demo-<n>-<en|ko>.mp3).
@MainActor
final class VoicedDemo: ObservableObject {
    struct Line {
        /// Spoken in Korean (by the Korean speaker); otherwise in English
        let korean: Bool
        let said: String
        let translated: String
        /// Bundled clip of `said`, without the .mp3
        let clip: String
    }

    static let lines: [Line] = [
        Line(korean: true, said: "오늘 저녁에 같이 밥 먹을래요?", translated: "Want to get dinner together tonight?", clip: "demo-1-ko"),
        Line(korean: false, said: "Sure! Where should we go?", translated: "좋아! 어디로 갈까?", clip: "demo-2-en"),
        Line(korean: true, said: "제가 아는 삼겹살집이 있어요.", translated: "I know a great samgyeopsal place.", clip: "demo-3-ko"),
        Line(korean: false, said: "Perfect. What time?", translated: "완벽해. 몇 시에 볼까?", clip: "demo-4-en"),
        Line(korean: true, said: "7시 어때요?", translated: "How about 7?", clip: "demo-5-ko"),
        Line(korean: false, said: "Want to get dessert after?", translated: "끝나고 디저트도 먹을래?", clip: "demo-6-en"),
    ]

    @Published private(set) var isPlaying = false
    /// What the orb should be doing: listening while I talk, idle otherwise
    @Published private(set) var orbState: OrbState = .idle
    /// The speaking clip's level, 0...1, smoothed
    @Published private(set) var level: CGFloat = 0
    /// For the voice glow and the partner's edge light
    @Published private(set) var voice: VoiceActivity = .silent

    private var script: Task<Void, Never>?
    private var meter: Task<Void, Never>?
    private var player: AVAudioPlayer?
    /// Who's talking right now (nil between lines)
    private var speaker: ConversationSide?

    /// Seconds before the first line, from the speaker's last word to the translation (the gate
    /// committing, then Claude), and after the translation lands, before the reply
    private static let leadIn: TimeInterval = 0.6
    private static let translationDelay: TimeInterval = 0.45
    private static let readingPause: TimeInterval = 1.1

    func play(into conversation: Binding<ConversationLog>, iSpeakKorean: Bool) {
        stop()
        withAnimation(.smooth(duration: 0.3)) {
            conversation.wrappedValue = ConversationLog()
        }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
        isPlaying = true
        startMeter()
        script = Task { [weak self] in
            await self?.run(into: conversation, iSpeakKorean: iSpeakKorean)
        }
    }

    func stop() {
        script?.cancel()
        script = nil
        finish()
    }

    private func finish() {
        meter?.cancel()
        meter = nil
        player?.stop()
        player = nil
        speaker = nil
        isPlaying = false
        orbState = .idle
        level = 0
        voice = .silent
    }

    private func run(into conversation: Binding<ConversationLog>, iSpeakKorean: Bool) async {
        try? await Task.sleep(for: .seconds(Self.leadIn))
        for (index, line) in Self.lines.enumerated() {
            guard !Task.isCancelled else { return }
            let side: ConversationSide = line.korean == iSpeakKorean ? .me : .partner
            let direction: TranslationDirection = line.korean ? .koreanToEnglish : .englishToKorean
            let segment = "voiced-demo-\(index + 1)"

            // The speaker talks: the clip plays while its words stream in as a live caption
            speaker = side
            orbState = side == .me ? .listening : .idle
            let duration = startClip(line.clip, fallbackWords: line.said.split(separator: " ").count)
            let words = line.said.split(separator: " ")
            let start = Date()
            let step = max((duration - 0.25) / Double(words.count), 0.08)
            for count in 1...words.count {
                await sleep(until: start.addingTimeInterval(0.1 + step * Double(count - 1)))
                guard !Task.isCancelled else { return }
                apply(.init(text: words.prefix(count).joined(separator: " "), isFinal: false, segmentId: nil,
                            direction: direction), side: side, to: conversation)
            }
            await sleep(until: start.addingTimeInterval(duration))
            guard !Task.isCancelled else { return }
            apply(.init(text: line.said, isFinal: true, segmentId: segment, direction: direction), side: side,
                  to: conversation)
            speaker = nil
            orbState = .idle

            // The gate commits and the translation lands in the bubble
            try? await Task.sleep(for: .seconds(Self.translationDelay))
            guard !Task.isCancelled else { return }
            withAnimation {
                conversation.wrappedValue.apply(
                    TranslationEvent(original: line.said, translated: line.translated, segmentId: segment,
                                     direction: direction, honorific: nil), side: side)
            }
            try? await Task.sleep(for: .seconds(Self.readingPause))
        }
        guard !Task.isCancelled else { return }
        finish()
    }

    private func apply(_ event: TranscriptEvent, side: ConversationSide, to conversation: Binding<ConversationLog>) {
        withAnimation {
            conversation.wrappedValue.apply(event, side: side)
        }
    }

    /// Plays a bundled clip and returns its length; without the clip, a speaking-pace estimate (silent)
    private func startClip(_ name: String, fallbackWords: Int) -> TimeInterval {
        player?.stop()
        player = nil
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3"),
              let clip = try? AVAudioPlayer(contentsOf: url) else {
            return 0.45 + Double(fallbackWords) * 0.32
        }
        clip.isMeteringEnabled = true
        clip.prepareToPlay()
        clip.play()
        player = clip
        return clip.duration
    }

    private func sleep(until date: Date) async {
        let wait = date.timeIntervalSinceNow
        if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
    }

    /// 30 times a second: the clip's level, eased (fast up, slower down), into the orb and the glow
    private func startMeter() {
        meter = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    private func tick() {
        var target: CGFloat = 0
        if speaker != nil {
            if let player, player.isPlaying {
                player.updateMeters()
                // Speech peaks around -12 dB and dips to about -45 between syllables
                let decibels = CGFloat(player.averagePower(forChannel: 0))
                target = min(max((decibels + 42) / 32, 0), 1)
            } else {
                target = 0.65 * VoiceActivity.speechSway(at: Date())  // no clip: sway like speech
            }
        }
        let next = level + (target - level) * (target > level ? 0.55 : 0.2)
        if abs(next - level) > 0.004 || (next == 0) != (level == 0) {
            level = next < 0.002 ? 0 : next
        }
        let nextVoice: VoiceActivity
        switch speaker {
        case .me: nextVoice = VoiceActivity(myLevel: level, partnerSpeaking: false)
        case .partner: nextVoice = VoiceActivity(myLevel: 0, partnerSpeaking: true)
        case nil: nextVoice = .silent
        }
        if nextVoice != voice { voice = nextVoice }
    }
}

/// The debug panel's first row: plays (or stops) the voiced demo
struct VoicedDemoButton: View {
    @ObservedObject var demo: VoicedDemo
    let play: () -> Void

    var body: some View {
        Button {
            if demo.isPlaying { demo.stop() } else { play() }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: demo.isPlaying ? "stop.fill" : "play.fill")
                    .font(.system(size: 12, weight: .bold))
                Text(demo.isPlaying ? "Stop demo" : "Play demo conversation")
                    .font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .opacity(0.7)
            }
            .foregroundColor(Color(hex: "1F1A17"))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(width: 244)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(AppColors.gradientPeach)
            )
        }
        .buttonStyle(.plain)
    }
}
#endif
