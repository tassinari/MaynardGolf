//
//  WeatherSnapshot.swift
//  MaynardGolf
//

import Foundation

/// The weather captured at tee off (DM-VT-01). `Round` stores its fields one by one, never the struct (DM-SC-10).
///
/// Explicit `CodingKeys` keep the stored format independent of the Swift property names, and
/// unknown future keys are ignored when decoding. Temperatures are °F (there's no unit setting).
struct WeatherSnapshot: Codable, Equatable, Hashable, Sendable {
    var condition: WeatherKind
    var temperatureF: Int
    var capturedAt: Date

    enum CodingKeys: String, CodingKey {
        case condition
        case temperatureF
        case capturedAt
    }
}
