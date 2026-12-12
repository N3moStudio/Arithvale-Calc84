#if os(iOS)
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum PrivatePhotoCopy {
    /// Decode only pixels, apply orientation, and encode a new JPEG without copying
    /// EXIF, GPS, filenames or source metadata. Originals and Live Photo pairs stay intact.
    static func make(from source: URL, to destination: URL) throws {
        guard let image = CGImageSourceCreateWithURL(source as CFURL, nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try PhotoJPEG.write(image, to: destination, properties: [:])
    }
}

enum DatedPhotoCopy {
    /// Use the saved instant even when a user adjusted it in Photos. Derive
    /// wall time from a valid camera offset, otherwise express the instant in UTC.
    static func make(from source: URL, to destination: URL, captured: Date?) throws {
        guard let image = CGImageSourceCreateWithURL(source as CFURL, nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any] ?? [:]
        guard let date = captured ?? MediaBridge.imageDetails(properties).captured,
              (-62_135_596_800.0..<253_402_300_800.0).contains(date.timeIntervalSince1970) else {
            throw MediaBridge.failure("A selected photo has no known capture date. Save the originals or select only photos with dates.")
        }
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let raw = exif?["OffsetTimeOriginal" as CFString] as? String
        let offset = validOffset(raw) ?? "+00:00"
        let sign = offset.hasPrefix("-") ? -1 : 1
        let hours = Int(offset.dropFirst().prefix(2)) ?? 0
        let minutes = Int(offset.suffix(2)) ?? 0
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: sign * (hours * 3600 + minutes * 60))
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        let milliseconds = (date.timeIntervalSince1970 * 1000).rounded()
        let seconds = floor(milliseconds / 1000)
        let stamp = formatter.string(from: Date(timeIntervalSince1970: seconds))
        let fraction = String(format: "%03d", Int(milliseconds - seconds * 1000))
        let fields: [CFString: Any] = [
            kCGImagePropertyExifDateTimeOriginal: stamp,
            kCGImagePropertyExifSubsecTimeOriginal: fraction,
            "OffsetTimeOriginal" as CFString: offset,
            kCGImagePropertyExifDateTimeDigitized: stamp,
            kCGImagePropertyExifSubsecTimeDigitized: fraction,
            "OffsetTimeDigitized" as CFString: offset,
            "OffsetTime" as CFString: offset
        ]
        try PhotoJPEG.write(image, to: destination, properties: [
            kCGImagePropertyExifDictionary: fields,
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFDateTime: stamp]
        ])
        // Check the encoded JPEG itself, before handing it to another app.
        guard let output = CGImageSourceCreateWithURL(destination as CFURL, nil),
              let saved = CGImageSourceCopyPropertiesAtIndex(output, 0, nil) as? [CFString: Any],
              let tags = saved[kCGImagePropertyExifDictionary] as? [CFString: Any],
              tags[kCGImagePropertyExifDateTimeOriginal] as? String == stamp,
              tags["OffsetTimeOriginal" as CFString] as? String == offset,
              let actual = MediaBridge.imageDetails(saved).captured,
              abs(actual.timeIntervalSince(date)) < 0.001,
              saved[kCGImagePropertyGPSDictionary] == nil else {
            try? FileManager.default.removeItem(at: destination)
            throw MediaBridge.failure("The photo’s capture date could not be verified. No dated copies were shared.")
        }
        try? FileManager.default.setAttributes([.creationDate: date, .modificationDate: date], ofItemAtPath: destination.path)
    }

    private static func validOffset(_ raw: String?) -> String? {
        guard let raw, raw.utf8.count == 6,
              raw.range(of: #"^[+-](?:(?:0[0-9]|1[0-3]):[0-5][0-9]|14:00)$"#, options: .regularExpression) != nil
        else { return nil }
        return raw
    }
}

private enum PhotoJPEG {
    static func write(_ image: CGImageSource, to destination: URL, properties: [CFString: Any]) throws {
        try Task.checkCancellation()
        guard !FileManager.default.fileExists(atPath: destination.path) else { throw CocoaError(.fileWriteFileExists) }
        guard let pixels = CGImageSourceCreateThumbnailAtIndex(image, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 4096] as CFDictionary),
              let output = CGImageDestinationCreateWithURL(destination as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var options = properties
        options[kCGImageDestinationLossyCompressionQuality] = 0.92
        CGImageDestinationAddImage(output, pixels, options as CFDictionary)
        guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: destination.path)
    }
}
#endif
