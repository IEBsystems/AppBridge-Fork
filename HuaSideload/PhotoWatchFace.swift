import UIKit

// The watch's built-in Gallery watch face with your own photo. Learned from Huawei Health (Android):
// DiyWatchFaceDeviceService (0x27/0x08 read, 0x27/0x09 save), HwCommonFileMgr (the watch asks for the file with
// 0x28/0x01) and WatchFaceBitmapUtil (the image format). No debug profile and no signed .hwt needed.
enum PhotoWatchFace {
    static let readCommand: UInt8 = 0x08
    static let saveCommand: UInt8 = 0x09
    static let fileType: UInt8 = 3

    struct Settings: Equatable {
        var position = 1      // where the time sits
        var style = 0
        var valueType = 0     // what shows under the time (steps, battery…)
        var photoNames: [String] = []
        var photo = PhotoLayout()
        // 03: 2 = the watch wants its own .bin image, else PNG; 0B: which .bin format (missing on a GT 3 SE)
        var imageType = 2
        var imageOption = -1
    }

    static func readRequest() -> HuaweiTLV {
        [0x01, 0x02, 0x03, 0x04, 0x08, 0x09].reduce(HuaweiTLV()) { $0.with($1) }
    }

    // 01 max photos, 03 image type, 84 { 85 { 06 index, 07 name, 0C position, 0D portrait } }, 08 position, 09 style, 0A value
    static func parse(_ tlv: HuaweiTLV) -> Settings {
        var settings = Settings()
        settings.position = tlv.int(0x08) ?? 1
        settings.style = tlv.int(0x09) ?? 0
        settings.valueType = tlv.int(0x0A) ?? 0
        settings.imageType = tlv.int(0x03) ?? 2
        settings.imageOption = tlv.int(0x0B) ?? -1
        // handleNewBackground: 06 index, 07 name, 0C layout, 0D portrait, 0E time style, 0F time colour, 10 background colour, 29 time size
        if let list = tlv.value(0x84).flatMap({ try? HuaweiTLV.parse($0) }) {
            let photos = list.items.filter { $0.tag == 0x85 }.compactMap { try? HuaweiTLV.parse($0.value) }
            settings.photoNames = photos.compactMap { $0.value(0x07).map { String(decoding: $0, as: UTF8.self) } }
            if let first = photos.first {
                settings.photo.layout = first.int(0x0C) ?? 1
                settings.photo.portrait = first.int(0x0D) ?? 0
                settings.photo.timeStyle = first.int(0x0E) ?? 0
                settings.photo.timeSize = first.int(0x29) ?? 0
                settings.photo.timeColor = first.value(0x0F).map { String(decoding: $0, as: UTF8.self) } ?? ""
                settings.photo.backgroundColor = first.value(0x10).map { String(decoding: $0, as: UTF8.self) } ?? ""
            }
        }
        return settings
    }

    // makeNewPhotoInfoCommand; unset fields are 0 as in Huawei Health
    // Per-photo layout, tried on a GT 3 SE: layout 1 time on top, 2 time at the bottom, 3 time on top and the value at
    // the bottom. Face-wide: value 1 steps, 2 stand, 3 exercise, 4 heart rate, 5 stress, 6 calories, 7 battery, 8 nothing;
    // style 6 photo only (no time). Portrait mode other than 0 shows the factory photo.
    struct PhotoLayout: Equatable {
        var layout = 1
        var portrait = 0
        var timeStyle = 0
        var timeSize = 0
        var timeColor = ""
        var backgroundColor = ""
    }

    static func saveRequest(photoName: String, settings: Settings, photo: PhotoLayout = PhotoLayout()) -> HuaweiTLV {
        func byte(_ v: Int) -> [UInt8] { [UInt8(truncatingIfNeeded: v)] }
        let background = HuaweiTLV()
            .with(0x04, [0x00]).with(0x05, Array(photoName.utf8))
            .with(0x0A, byte(photo.layout)).with(0x0B, byte(photo.portrait))
            .with(0x0C, byte(photo.timeStyle)).with(0x0D, Array(photo.timeColor.utf8)).with(0x0E, Array(photo.backgroundColor.utf8))
            .with(0x29, byte(photo.timeSize))
            .with(0x15, [0x00]).with(0x16, [0x00]).with(0x17, [0x00]).with(0x1C, [0x00])
        return HuaweiTLV()
            .with(0x01, [0x01])
            .with(0x82, HuaweiTLV().with(0x83, background.serialize()).serialize())
            .with(0x06, [UInt8(truncatingIfNeeded: settings.position)])
            .with(0x07, [UInt8(truncatingIfNeeded: settings.style)])
            .with(0x09, [UInt8(truncatingIfNeeded: settings.valueType)])
            .with(0x0F, [0x00]).with(0x10, [0x00]).with(0x1C, [0x00])
    }

    // Reply to the watch's file request (0x28/0x01)
    static func fileRequestReply(name: String, type: UInt8, request: HuaweiTLV) -> HuaweiTLV {
        var reply = HuaweiTLV().with(0x01, Array(name.utf8)).with(0x02, [type])
        if let resource = request.value(0x05) { reply = reply.with(0x05, resource) }
        return reply.with(0x7F, .bigEndian(UInt32(HuaweiPacket.resultSuccess)))
    }

    static func newPhotoName(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMddHHmmssSSS"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: date) + ".png"
    }

    static let photoOnlyStyle = 6

    // Center-crops the photo to the watch screen
    static func fit(_ image: UIImage, width: Int, height: Int) -> UIImage {
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let scale = max(size.width / image.size.width, size.height / image.size.height)
            let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2,
                                  width: drawn.width, height: drawn.height))
        }
    }

    // WatchFaceBitmapUtil.createBinFile picks the format by the watch's option (0x0B). Huawei Health uses 32-bit when
    // the option is missing, but a GT 3 SE (no option) only shows the 24-bit one, so that is the default here.
    static func encode(_ image: UIImage, option: Int) -> [UInt8] {
        switch option {
        case 0: return encode32(image)
        case 2: return encode565(image)
        default: return encode(image)
        }
    }

    static func png(_ image: UIImage) -> [UInt8] {
        image.pngData().map { [UInt8]($0) } ?? []
    }

    private static func pixels(_ image: UIImage) -> (w: Int, h: Int, pixels: [UInt32])? {
        guard let cg = image.cgImage else { return nil }
        let w = cg.width, h = cg.height
        var pixels = [UInt32](repeating: 0, count: w * h)
        guard let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return (w, h, pixels.map { $0 | 0xFF00_0000 })
    }

    // Option 0 (and Huawei's default): 45 23 88 88, ARGB as 4 bytes (B, G, R, A); runs of 4+ as 0x23456789, pixel, count
    static func encode32(_ image: UIImage) -> [UInt8] {
        guard let (w, h, px) = pixels(image) else { return [] }
        var out: [UInt8] = [0x45, 0x23, 0x88, 0x88, UInt8(w & 0xFF), UInt8(w >> 8), UInt8(h & 0xFF), UInt8(h >> 8)]
        func put(_ v: UInt32) { out += [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8(v >> 24)] }
        var run = 1
        for i in 0..<px.count {
            if i == px.count - 1 || px[i] != px[i + 1] {
                if run >= 4 { put(0x23456789); put(px[i]); put(UInt32(run)) } else { for _ in 0..<run { put(px[i]) } }
                run = 1
            } else { run += 1 }
        }
        return out
    }

    // Option 2: 45 23 65 F5, RGB565 (2 bytes, little-endian), written in pairs; runs of 8+ as 0x23456789, pixel, pixel,
    // count / 2 (WatchFaceBitmapUtil.a(DataOutputStream, int[]) and b(DataOutputStream, int[], int, int))
    static func encode565(_ image: UIImage) -> [UInt8] {
        guard let (w, h, px) = pixels(image) else { return [] }
        var out: [UInt8] = [0x45, 0x23, 0x65, 0xF5, UInt8(w & 0xFF), UInt8(w >> 8), UInt8(h & 0xFF), UInt8(h >> 8)]
        func put(_ v: UInt32) {
            let c = (((v >> 19) & 31) << 11) + (((v >> 10) & 63) << 5) + ((v >> 3) & 31)
            out += [UInt8(c & 0xFF), UInt8((c >> 8) & 0xFF)]
        }
        func put32(_ v: UInt32) { out += [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8(v >> 24)] }
        func write(_ count: Int, _ index: Int) {
            if count == 1 {
                put(px[index])
                put(index < px.count - 1 ? px[index + 1] : 0)
            } else if count < 8 {
                for _ in 0..<count { put(px[index]) }
            } else {
                put32(0x23456789); put(px[index]); put(px[index]); put32(UInt32(count / 2))
            }
        }
        var i = 0, run = 1
        while i < px.count {
            if i == px.count - 1 || px[i] != px[i + 1] {
                if run == 1 {
                    write(1, i); i += 1
                } else if run % 2 != 0 {
                    write(run - 1, i); i -= 1
                } else {
                    write(run, i)
                }
                run = 1
            } else {
                run += 1
            }
            i += 1
        }
        return out
    }

    // WatchFaceBitmapUtil.createBinFile, option 1: 45 23 88 08, width and height (LE16), then 24-bit pixels (B, G, R);
    // runs of 4 or more (and the marker colour itself) become 89 67 45, pixel, count (3 bytes each)
    static func encode(_ image: UIImage) -> [UInt8] {
        guard let cg = image.cgImage else { return [] }
        let w = cg.width, h = cg.height
        var pixels = [UInt32](repeating: 0, count: w * h)
        guard let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return [] }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var out: [UInt8] = [0x45, 0x23, 0x88, 0x08, UInt8(w & 0xFF), UInt8(w >> 8), UInt8(h & 0xFF), UInt8(h >> 8)]
        out.reserveCapacity(w * h * 3 + 8)
        func put(_ v: UInt32) { out += [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF)] }
        var run = 1
        for i in 0..<pixels.count {
            if i == pixels.count - 1 || pixels[i] & 0xFFFFFF != pixels[i + 1] & 0xFFFFFF {
                if run >= 4 || pixels[i] & 0xFFFFFF == 0x456789 {
                    put(0x456789); put(pixels[i]); put(UInt32(run))
                } else {
                    for _ in 0..<run { put(pixels[i]) }
                }
                run = 1
            } else {
                run += 1
            }
        }
        return out
    }
}
