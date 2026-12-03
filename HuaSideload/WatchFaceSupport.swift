import Foundation

// Watch faces after the upload: Gadgetbridge packets/Watchface.java (service 0x27), AsynchronousResponse.handleWatchface
// and HuaweiInstallHandler. The file itself goes over FileUpload (0x28, type 1). When the watch has stored it, it sends
// WatchfaceConfirm (0x27/0x05) and waits for the phone's confirmation; Gadgetbridge answers it and, for report type 2,
// makes the face active. HuaSideload used to stop after the upload, so a watch that waits for this never adds the face.
enum WatchFaceService {
    static let serviceId: UInt8 = 0x27
    static let paramsCommand: UInt8 = 0x01      // WatchfaceParams
    static let listCommand: UInt8 = 0x02        // DeviceWatchInfo
    static let operationCommand: UInt8 = 0x03   // WatchfaceOperation
    static let confirmCommand: UInt8 = 0x05     // WatchfaceConfirm

    struct DeviceParams: Equatable {
        var maxVersion = ""
        var width = 0
        var height = 0
        var fileType = 0
        var sort = 0
        var otherVersions = ""

        // Same order as Gadgetbridge and the description.xml screen codes: height*width
        var resolution: String { "\(height)*\(width)" }
    }

    static func paramsRequest() -> HuaweiTLV {
        [0x01, 0x02, 0x03, 0x04, 0x05, 0x0E, 0x0F].reduce(HuaweiTLV()) { $0.with($1) }
    }

    static func parseParams(_ tlv: HuaweiTLV) -> DeviceParams? {
        guard let width = tlv.int(0x02), let height = tlv.int(0x03), width > 0, height > 0 else { return nil }
        return DeviceParams(maxVersion: text(tlv, 0x01), width: width, height: height,
                            fileType: tlv.int(0x04) ?? 0, sort: tlv.int(0x05) ?? 0, otherVersions: text(tlv, 0x06))
    }

    struct Installed: Equatable {
        var name: String
        var version: String
        var type: Int
        var expandType: Int = 0     // 0x07: 0 = ordinary, 1 video, 2 photo, 3 kaleidoscope, 4 wear, 5 sticker

        var isCurrent: Bool { type & 1 == 1 }
        var isFactory: Bool { (type >> 1) & 1 == 1 }
        var fileName: String { name + "_" + version }

        // Type bits (WristMirror FacePolicy): 0x02 preset, 0x04 can delete, 0x10 video, 0x20 photo, 0x40 trial, 0x80 kaleidoscope
        // A face the replace method can overwrite: an ordinary, deletable store face. Factory, photo, video, trial and
        // kaleidoscope faces, and anything with an unknown type bit or a non-ordinary expand type, are not targets.
        var isReplaceable: Bool {
            type & ~0xFF == 0 && type & 0x04 != 0 && type & (0x02 | 0x10 | 0x20 | 0x40 | 0x80) == 0 && expandType == 0
        }
    }

    // DeviceWatchInfo: 0x06 = 3 (Gadgetbridge: "overseas non-test")
    static func listRequest() -> HuaweiTLV {
        HuaweiTLV().with(0x01).with(0x06, [0x03])
    }

    static func parseList(_ tlv: HuaweiTLV) -> [Installed] {
        guard let outer = tlv.value(0x81), let container = try? HuaweiTLV.parse(outer) else { return [] }
        return container.items.filter { $0.tag == 0x82 }.compactMap { item in
            guard let face = try? HuaweiTLV.parse(item.value) else { return nil }
            return Installed(name: text(face, 0x03), version: text(face, 0x04), type: face.int(0x05) ?? 0,
                             expandType: face.int(0x07) ?? 0)
        }
    }

    // The upload name is "<name>_<version>" (FileUpload.info); the watch reports and lists the two parts separately
    static func split(_ fileName: String) -> (name: String, version: String) {
        let parts = fileName.split(separator: "_", maxSplits: 1).map(String.init)
        return (parts.first ?? fileName, parts.count > 1 ? parts[1] : "")
    }

    struct ConfirmReport: Equatable {
        var name: String
        var version: String
        var reportType: Int

        var fileName: String { name + "_" + version }
    }

    static func parseConfirm(_ tlv: HuaweiTLV) -> ConfirmReport? {
        guard tlv.value(0x01) != nil else { return nil }
        return ConfirmReport(name: text(tlv, 0x01), version: text(tlv, 0x02), reportType: tlv.int(0x03) ?? 0)
    }

    // WatchfaceConfirm.Request: name, version, 0x7F = 100000 (success)
    static func confirmReply(fileName: String) -> HuaweiTLV {
        let (name, version) = split(fileName)
        return HuaweiTLV().with(0x01, Array(name.utf8)).with(0x02, Array(version.utf8))
            .with(0x7F, .bigEndian(UInt32(HuaweiPacket.resultSuccess)))
    }

    static let activate: UInt8 = 1
    // 0x27/0x03 answers report success as 0 (WristMirror ReplacementState; Huawei Health defaults a missing 0x7F to
    // 0), not the usual 100000
    static func operationSucceeded(_ code: Int?) -> Bool { code == nil || code == 0 || code == HuaweiPacket.resultSuccess }
    static let delete: UInt8 = 2
    static let nameCommand: UInt8 = 0x06       // WatchfaceNameInfo

    // Replace method (WristMirror): bump the last decimal field of an existing face's version by one, keeping the ID.
    // Only this one field carries; nothing is appended. "1.0.0" → "1.0.1", "1.0.9" → "1.0.10".
    static func nextVersion(_ version: String) -> String? {
        guard version.range(of: "^[0-9]+(?:\\.[0-9]+){0,3}$", options: .regularExpression) != nil else { return nil }
        let dot = version.lastIndex(of: ".")
        let prefix = dot.map { String(version[...$0]) } ?? ""
        var digits = Array(dot.map { String(version[version.index(after: $0)...]) } ?? version)
        for i in stride(from: digits.count - 1, through: 0, by: -1) {
            if digits[i] < "9" { digits[i] = Character(String(digits[i].wholeNumberValue! + 1)); return prefix + String(digits) }
            digits[i] = "0"
        }
        let bumped = prefix + "1" + String(digits)
        return bumped.count <= 10 ? bumped : nil
    }

    // WatchfaceOperation.Request to replace an existing face: its ID (name), the new (bumped) version, operation 1.
    // The watch answers on 0x27/0x03 with a result (0x7F, missing = success) and "need" (0x04): 1 = send the file.
    static func replaceRequest(name: String, version: String) -> HuaweiTLV {
        HuaweiTLV().with(0x01, Array(name.utf8)).with(0x02, Array(version.utf8)).with(0x03, [activate])
    }

    // WatchfaceOperation.Request: name, version, operation (1 = make active, 2 = delete)
    static func operation(fileName: String, _ operation: UInt8) -> HuaweiTLV {
        let (name, version) = split(fileName)
        return HuaweiTLV().with(0x01, Array(name.utf8)).with(0x02, Array(version.utf8)).with(0x03, [operation])
    }

    // WatchfaceNameInfo.Request: 01 = 1, 82 = [83 = [04 = face id]…]
    static func nameRequest(_ faces: [Installed]) -> HuaweiTLV {
        let list = faces.reduce(HuaweiTLV()) { $0.with(0x83, HuaweiTLV().with(0x04, Array($1.name.utf8)).serialize()) }
        return HuaweiTLV().with(0x01, [0x01]).with(0x82, list.serialize())
    }

    // WatchfaceNameInfo.Response: 82 = [83 = [04 = face id, 05 = title]…]
    static func parseNames(_ tlv: HuaweiTLV) -> [String: String] {
        guard let outer = tlv.value(0x82), let container = try? HuaweiTLV.parse(outer) else { return [:] }
        var names: [String: String] = [:]
        for item in container.items where item.tag == 0x83 {
            guard let face = try? HuaweiTLV.parse(item.value) else { continue }
            let id = text(face, 0x04), title = text(face, 0x05)
            if !id.isEmpty && !title.isEmpty { names[id] = title }
        }
        return names
    }

    private static func text(_ tlv: HuaweiTLV, _ tag: UInt8) -> String {
        guard let v = tlv.value(tag) else { return "" }
        return String(decoding: v, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
    }
}

// Screen codes in description.xml (<screen>), "height*width" (Gadgetbridge HuaweiWatchfaceManager.Resolution)
enum WatchFaceScreen {
    static let resolutions: [String: String] = [
        "HWHD01": "390*390", "HWHD02": "454*454", "HWHD03": "240*120", "HWHD04": "160*80",
        "HWHD05": "460*188", "HWHD06": "456*280", "HWHD07": "368*194", "HWHD08": "320*320",
        "HWHD09": "466*466", "HWHD10": "360*320", "HWHD11": "480*336", "HWHD12": "240*240",
        "HWHD13": "480*408", "HWHD14": "482*286",
        "HNHD01": "466*466", "HNHD02": "368*194", "HNHD03": "450*390", "HNHD04": "454*454",
        "HNHD05": "402*256", "QXHD01": "402*256", "QXHD02": "502*410",
    ]
}

// Whether a package fits the connected watch. Only the screen is checked, as Gadgetbridge does; there is no public
// rule tying a face's <version> to a firmware, so that is never claimed either way.
enum WatchFaceCompatibility: Equatable {
    case compatible(String)
    case incompatible(String)
    case unknown(String)

    static func evaluate(screenCode: String, device: WatchFaceService.DeviceParams?) -> WatchFaceCompatibility {
        guard let faceScreen = WatchFaceScreen.resolutions[screenCode] else {
            return .unknown(L("screen code \"\(screenCode)\" is not in the known list", "\"\(screenCode)\" ekran kodu bilinen listede yok"))
        }
        guard let device else {
            return .unknown(L("made for \(faceScreen); the watch did not report its screen", "\(faceScreen) için yapılmış; saat ekranını bildirmedi"))
        }
        if device.resolution == faceScreen {
            return .compatible(L("made for \(faceScreen), the watch's screen", "\(faceScreen) için yapılmış, saatin ekranı bu"))
        }
        return .incompatible(L("made for \(faceScreen), the watch is \(device.resolution)", "\(faceScreen) için yapılmış, saat \(device.resolution)"))
    }

    var label: String {
        switch self {
        case .compatible(let why): return L("Compatible: ", "Uyumlu: ") + why
        case .incompatible(let why): return L("Not for this watch: ", "Bu saate uygun değil: ") + why
        case .unknown(let why): return L("Compatibility unknown: ", "Uyumluluk bilinmiyor: ") + why
        }
    }

    var blocksInstall: Bool {
        if case .incompatible = self { return true }
        return false
    }
}

// Where an installation stands. "Installed" only once the watch lists the face; a finished transfer is not enough.
enum WatchFaceInstallStage: Equatable {
    case idle
    case validating
    case transferring(Double)
    case transferred            // FileUpload finished, waiting for the watch
    case confirmedByWatch       // the watch sent WatchfaceConfirm and got our confirmation
    case installed              // the watch lists the face
    case active                 // the watch lists it as the current face
    case failed(String)

    var label: String {
        switch self {
        case .idle: return ""
        case .validating: return L("Checking the package…", "Paket kontrol ediliyor…")
        case .transferring: return L("Transferring…", "Aktarılıyor…")   // the progress bar shows the percentage
        case .transferred: return L("Transferred; waiting for the watch to confirm…", "Aktarıldı; saatin onayı bekleniyor…")
        case .confirmedByWatch: return L("The watch confirmed the face; checking its list…", "Saat kadranı onayladı; listesi kontrol ediliyor…")
        case .installed: return L("Installed: the watch lists the face. Touch and hold the watch face to pick it.",
                                  "Kuruldu: saat kadranı listeliyor. Seçmek için kadrana basılı tut.")
        case .active: return L("Installed and active on the watch", "Kuruldu ve saatte etkin")
        case .failed(let why): return L("Failed: ", "Başarısız: ") + why
        }
    }
}

// Deciding whether an uploaded face reached the watch's list. The watch may report the face under a name other than
// the upload name, so besides the exact name this also accepts the name the watch confirmed, and a single face that
// was not on the watch before the upload (compared with the list fetched just before it).
enum WatchFaceInstallCheck {
    enum Match: Equatable {
        case uploadName         // listed under the name we uploaded
        case confirmedName      // listed under the name the watch confirmed
        case newEntry           // the one face that was not in the list before the upload
    }

    enum Outcome: Equatable {
        case listed(WatchFaceService.Installed, Match)
        case confirmedOnly(WatchFaceService.ConfirmReport)
        // The watch confirmed a face that was already there before the upload: ours was not kept (HarmonyOS 6.1
        // without Huawei's signature, GT 6 Pro in #12)
        case confirmedOther(WatchFaceService.ConfirmReport)
        case notFound
    }

    // replacedVersion: the replace method keeps the face's name, so only that name with the new version counts
    static func evaluate(uploadName: String, before: [WatchFaceService.Installed]?, after: [WatchFaceService.Installed],
                         confirm: WatchFaceService.ConfirmReport?, replacedVersion: String? = nil) -> Outcome {
        if let replacedVersion {
            if let face = after.first(where: { $0.name == uploadName && $0.version == replacedVersion }) { return .listed(face, .uploadName) }
            return confirm.map { .confirmedOnly($0) } ?? .notFound
        }
        if let face = after.first(where: { $0.name == uploadName }) { return .listed(face, .uploadName) }
        let known = Set((before ?? []).map(\.name))
        if let confirm, !known.contains(confirm.name), let face = after.first(where: { $0.name == confirm.name }) {
            return .listed(face, .confirmedName)
        }
        if before != nil {
            let added = after.filter { !known.contains($0.name) }
            if added.count == 1 { return .listed(added[0], .newEntry) }
        }
        if let confirm, known.contains(confirm.name) { return .confirmedOther(confirm) }
        if let confirm { return .confirmedOnly(confirm) }
        return .notFound
    }

    // Names only (upload names are random numbers; built-in faces have plain names), for the log
    static func describe(_ faces: [WatchFaceService.Installed]?) -> String {
        guard let faces else { return L("not available", "alınamadı") }
        guard !faces.isEmpty else { return L("empty", "boş") }
        return "\(faces.count): " + faces.map { $0.name + ($0.isCurrent ? "*" : "") }.joined(separator: ", ")
    }
}

// The post-upload trace: one line per packet, service/command and TLV tags with their lengths. Values are shown only
// for result and status codes (0x7F, and tag 0x02 of the watch's 0x28/0x07 upload result), never anything else, so a
// line can hold no key, IV, token, PIN or identifier.
enum UploadTrace {
    static func line(_ direction: String, service: UInt8, command: UInt8, tlv: HuaweiTLV?, bodySize: Int) -> String {
        let text = String(format: "Trace %@: 0x%02X/0x%02X", direction, service, command)
        guard let tlv else { return text + " [\(bodySize) B, not TLV]" }
        let tags = tlv.items.map { item -> String in
            var s = String(format: "%02X:%d", item.tag, item.value.count)
            if showsValue(service: service, command: command, tag: item.tag), !item.value.isEmpty, item.value.count <= 4 {
                s += "=" + String(item.value.reduce(0) { $0 << 8 | Int($1) })
            }
            return s
        }
        return text + " [" + (tags.isEmpty ? "-" : tags.joined(separator: " ")) + "]"
    }

    static func showsValue(service: UInt8, command: UInt8, tag: UInt8) -> Bool {
        tag == 0x7F || (service == 0x28 && command == 0x07 && tag == 0x02)   // FileUpload result (HuaweiFeatures)
    }
}

// What is sent as the watch face file, and under which name. Watches differ (Gadgetbridge PR #3910): LiteOS watches
// take watchface.bin from inside com.huawei.watchface; full HarmonyOS watches take com.huawei.watchface itself, a zip,
// unchanged. Gadgetbridge always names the file "<random>_1.0.0"; the face's own <version> is the other choice.
// Nothing tells the phone which one a watch wants, so it is a setting to try.
enum WatchFaceUploadMethod: String, CaseIterable, Identifiable {
    case auto                   // by watch: the whole package on WATCH series, watchface.bin elsewhere (WatchFaceAdvice)
    case bin                    // watchface.bin, "<random>_1.0.0" (Gadgetbridge, LiteOS watches)
    case binFaceVersion         // watchface.bin, "<random>_<face version>"
    case package                // com.huawei.watchface unchanged, "<random>_1.0.0" (full HarmonyOS watches)
    case packageFaceVersion     // com.huawei.watchface unchanged, "<random>_<face version>"

    static let storageKey = "HuaSideloadFaceUploadMethod"
    static var current: WatchFaceUploadMethod {
        UserDefaults.standard.string(forKey: storageKey).flatMap(WatchFaceUploadMethod.init(rawValue:)) ?? .auto
    }

    // Auto picks a fixed method for the connected watch
    func resolved(deviceName: String?) -> WatchFaceUploadMethod {
        guard self == .auto else { return self }
        return deviceName.map(WatchFaceAdvice.isWatchSeries) == true ? .package : .bin
    }

    var id: String { rawValue }
    var sendsPackage: Bool { self == .package || self == .packageFaceVersion }
    var usesFaceVersion: Bool { self == .binFaceVersion || self == .packageFaceVersion }

    var label: String {
        switch self {
        case .auto: return L("Automatic (recommended)", "Otomatik (önerilen)")
        case .bin: return L("A: watchface.bin, version 1.0.0", "A: watchface.bin, sürüm 1.0.0")
        case .binFaceVersion: return L("B: watchface.bin, the face's version", "B: watchface.bin, kadranın sürümü")
        case .package: return L("C: whole com.huawei.watchface, version 1.0.0", "C: tüm com.huawei.watchface, sürüm 1.0.0")
        case .packageFaceVersion: return L("D: whole com.huawei.watchface, the face's version", "D: tüm com.huawei.watchface, kadranın sürümü")
        }
    }

    var shortLabel: String { self == .auto ? L("Automatic", "Otomatik") : String(label.prefix(1)) }

    // The bytes to upload. Without a zipped watchface.bin both are the same file.
    func payload(bin: [UInt8], package: [UInt8]) -> [UInt8] {
        sendsPackage ? package : bin
    }

    // "2<8 digits>_<version>": WristMirror keeps local faces in 200000000–299999999, clear of the IDs Huawei Health
    // uses for (member) store faces. The version must be digits and dots (it is split off at the first "_"), else 1.0.0
    func uploadName(number: Int, faceVersion: String) -> String {
        let digitsAndDots = !faceVersion.isEmpty && faceVersion.allSatisfy { $0.isASCII && ($0.isNumber || $0 == ".") }
            && faceVersion.first != "." && faceVersion.last != "."
        let version = usesFaceVersion && digitsAndDots ? faceVersion : "1.0.0"
        return String(format: "2%08d_", number % 100_000_000) + version
    }

    // A number for uploadName that no face on the watch already uses
    static func freeNumber(avoiding faces: [WatchFaceService.Installed]?) -> Int {
        let taken = Set((faces ?? []).map(\.name))
        var number = Int.random(in: 0..<100_000_000)
        while taken.contains(String(format: "2%08d", number)) { number = Int.random(in: 0..<100_000_000) }
        return number
    }
}

// Which way a face goes on, from WristMirror's notes (README, PayloadKinds): GT, FIT and similar watches stop
// accepting new faces from firmware 6.0.0.32 on, so only writing over a store face works there; WATCH series watches
// (WATCH 4/5, Ultimate) in full mode take the whole com.huawei.watchface package and can't be written over.
enum WatchFaceAdvice {
    static let replaceFromFirmware = [6, 0, 0, 32]

    // "HUAWEI WATCH 5-1A2", "HUAWEI WATCH Ultimate", but not WATCH GT / FIT / D / Kids
    static func isWatchSeries(_ deviceName: String) -> Bool {
        deviceName.range(of: "\\bWATCH\\s+(\\d|ULTIMATE)", options: [.regularExpression, .caseInsensitive]) != nil
    }

    // "6.1.0.117(C00E110R1P2)" → [6, 1, 0, 117]
    static func firmwareNumbers(_ firmware: String) -> [Int] {
        let head = firmware.prefix { $0.isNumber || $0 == "." }
        return head.split(separator: ".").compactMap { Int($0) }
    }

    static func prefersReplace(deviceName: String?, firmware: String?) -> Bool {
        guard let firmware, let deviceName, !isWatchSeries(deviceName) else { return false }
        let numbers = firmwareNumbers(firmware)
        guard !numbers.isEmpty else { return false }
        return numbers.lexicographicallyPrecedes(replaceFromFirmware) == false
    }
}
