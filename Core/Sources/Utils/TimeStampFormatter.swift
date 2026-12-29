//
//  Created by Eisuke Kusachi
//

import Foundation

public enum TimeStampFormatter {

    /// Timestamp for new project and document file names (e.g. `20260928-214500`).
    public static var currentFileName: String {
        let dateFormatter = DateFormatter()
        dateFormatter.calendar = Calendar(identifier: .gregorian)
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.timeZone = .current
        dateFormatter.dateFormat = "yyyyMMdd-HHmmss"
        return dateFormatter.string(from: Date())
    }

    public static var currentDate: String {
        TimeStampFormatter.current(template: "MMM dd HH mm ss")
    }

    public static func current(template: String) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = DateFormatter.dateFormat(fromTemplate: template, options: 0, locale: .current)
        return dateFormatter.string(from: Date())
    }
}