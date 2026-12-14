import AlarmKit

/// Carried by every spike alarm so the Live Activity can show which experiment it belongs to.
struct SpikeMetadata: AlarmMetadata {
    var experiment: String
}
