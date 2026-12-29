import BatonKit
import SwiftUI

enum Level: Equatable {
    case good, medium, low

    init(left: Int, warning: Int) {
        self = left <= warning ? .low : left <= 40 ? .medium : .good
    }

    var color: Color {
        switch self {
        case .good: .green
        case .medium: .orange
        case .low: .red
        }
    }
}
