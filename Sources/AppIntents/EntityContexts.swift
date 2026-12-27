// The situations an entity is relevant in, as `RelevantEntities` takes them. They're plain values: Android has no
// Smart Stack that reads them (see docs/frameworks/app-extensions.md).

/// A situation in which entities are relevant.
public struct AppEntityContext: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case audio(AudioContext)
    }

    let kind: Kind

    /// Entities relevant to audio playing in a situation.
    public static func audio(_ audioContext: AudioContext) -> AppEntityContext {
        AppEntityContext(kind: .audio(audioContext))
    }
}

/// A situation in which audio plays.
public struct AudioContext: Hashable, Sendable {
    let name: String

    /// What's playing now.
    public static var nowPlaying: AudioContext { AudioContext(name: "nowPlaying") }
}
