//
//  FileView
//
//  Created by Eisuke Kusachi on 2026/09/01.
//

import Foundation

extension URL {

    var baseName: String {
        deletingPathExtension().lastPathComponent
    }

    public static func sanitizedName(_ raw: String) -> String {
        var string = raw
        for char in ["/", "\\", ":", "?", "%", "*", "|", "\"", "<", ">"] {
            string = string.replacingOccurrences(of: char, with: "")
        }
        return string
    }

    /// File name: `name` and `fileSuffix` combined.
    public static func fileName(name: String, fileSuffix: String = "") -> String {
        let suffix = sanitizedSuffix(fileSuffix)
        if suffix.isEmpty {
            return name
        }
        return name + "." + suffix
    }

    /// Drops `.` and whitespace throughout `fileSuffix`, then removes other path-invalid characters.
    static func sanitizedSuffix(_ raw: String) -> String {
        let trimmed = raw.filter { !$0.isWhitespace && $0 != "." }
        return sanitizedName(trimmed)
    }

    public static func normalizedName(
        fallbackName: String,
        newName: String
    ) -> String {
        let sanitizedName = URL.sanitizedName(
            URL.trimmedName(fallbackName: fallbackName, newName: newName)
        )
        return URL.trimmedName(
            fallbackName: fallbackName,
            newName: sanitizedName
        )
    }

    /// Trims `newName`. When the result is empty, returns `fallbackName` as-is
    /// (even if `fallbackName` is empty).
    public static func trimmedName(
        fallbackName: String,
        newName: String
    ) -> String {
        let trimmedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? fallbackName : trimmedName
    }

    public static func fileURL(
        in directory: URL,
        name: String,
        fileSuffix: String = ""
    ) -> URL {
        directory.appendingPathComponent(
            URL.fileName(name: name, fileSuffix: fileSuffix)
        )
    }
}
