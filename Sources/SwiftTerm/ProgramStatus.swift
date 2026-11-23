//
//  ProgramStatus.swift
//  SwiftTerm
//
//  OSC 7501, the Program Status Protocol, revision 0.4:
//  https://www.superlogical.com/rex/docs/build/program-status
//
//  Ported from upstream SwiftTerm (commits 6568296, 2dad6a1 and c87e81a by
//  Miguel de Icaza), which this fork cannot merge. The record store, report
//  validation and limits follow upstream; the parts that differ are the
//  terminator, which comes from the fork's parser, the probe, which is not
//  answered inside tmux pane content, and a minimal OSC 133 handler.
//

import Foundation

/// the state reported by a program through OSC 7501
public enum TerminalProgramStatusState: String, Equatable, Sendable {
    case idle, working, done, blocked, error
}

/// the action that a blocked program requires from the user
public enum TerminalProgramStatusKind: String, Equatable, Sendable {
    case permission, question, auth
}

/// A value snapshot of one OSC 7501 record.
///
/// Text is plain UTF-8 without control characters. Hosts must treat it as
/// untrusted text and remove text direction overrides and invisible
/// formatting characters before showing it outside the terminal grid.
public struct TerminalProgramStatus: Equatable, Sendable {
    /// the record path, where an empty string is the root record
    public let id: String
    public let state: TerminalProgramStatusState
    public let kind: TerminalProgramStatusKind?
    /// 0 to 100, nil when the report gave none, which means indeterminate
    public let progress: Int?
    /// the program name in this record's last report
    public let app: String?
    /// the program name from this record or its nearest ancestor with one
    public internal(set) var effectiveApp: String?
    public let title: String?
    public let message: String?

    public init(id: String, state: TerminalProgramStatusState, kind: TerminalProgramStatusKind? = nil,
                progress: Int? = nil, app: String? = nil, effectiveApp: String? = nil,
                title: String? = nil, message: String? = nil) {
        self.id = id
        self.state = state
        self.kind = kind
        self.progress = progress
        self.app = app
        self.effectiveApp = effectiveApp ?? app
        self.title = title
        self.message = message
    }
}

public struct TerminalProgramStatusStore {
    static let maximumRecords = 256
    private var records: [String: TerminalProgramStatus] = [:]
    // oldest update first, and reads do not change this order
    private var updateOrder: [String] = []

    public init() {}

    public var isEmpty: Bool { records.isEmpty }

    public var snapshots: [TerminalProgramStatus] {
        updateOrder.compactMap { snapshot(id: $0) }
    }

    public func snapshot(id: String) -> TerminalProgramStatus? {
        guard var record = records[id] else { return nil }
        var ancestor = id
        while true {
            if let app = records[ancestor]?.app {
                record.effectiveApp = app
                break
            }
            guard !ancestor.isEmpty else { break }
            if let slash = ancestor.lastIndex(of: "/") {
                ancestor = String(ancestor[..<slash])
            } else {
                ancestor = ""
            }
        }
        return record
    }

    public mutating func replace(_ record: TerminalProgramStatus) {
        updateOrder.removeAll { $0 == record.id }
        if records[record.id] == nil, records.count == Self.maximumRecords {
            records.removeValue(forKey: updateOrder.removeFirst())
        }
        records[record.id] = record
        updateOrder.append(record.id)
    }

    @discardableResult
    public mutating func clear(id: String) -> Bool {
        remove { id.isEmpty || $0.id == id || $0.id.hasPrefix(id + "/") }
    }

    @discardableResult
    public mutating func removeActiveRecords() -> Bool {
        remove { $0.state == .working || $0.state == .blocked }
    }

    /// Applies the body of one OSC 7501 report, the part after `7501;`.
    /// Returns true when the records changed; a query or an invalid report
    /// changes nothing.
    @discardableResult
    public mutating func apply(report data: ArraySlice<UInt8>) -> Bool {
        guard data.count <= ProgramStatusReport.maximumBodyBytes,
              !ProgramStatusReport.isQuery(data),
              let report = ProgramStatusReport.parse(data) else { return false }
        if report.clear {
            return clear(id: report.id)
        } else if let record = report.record {
            replace(record)
            return true
        }
        return false
    }

    private mutating func remove(where predicate: (TerminalProgramStatus) -> Bool) -> Bool {
        let ids = updateOrder.filter { records[$0].map(predicate) ?? false }
        guard !ids.isEmpty else { return false }
        for id in ids { records.removeValue(forKey: id) }
        updateOrder.removeAll { records[$0] == nil }
        return true
    }
}

extension Terminal {
    /// Current records, in order from the oldest update to the newest.
    /// Hold `terminalLock` when you read or change terminal state.
    public var programStatusRecords: [TerminalProgramStatus] {
        programStatusStore.snapshots
    }

    /// returns one current record, where an empty id selects the root record
    public func programStatus(id: String = "") -> TerminalProgramStatus? {
        programStatusStore.snapshot(id: id)
    }

    /// removes a record and its descendants, where an empty id removes all records
    public func clearProgramStatus(id: String = "") {
        if programStatusStore.clear(id: id) { programStatusDidChange() }
    }

    /// Call this after the attached process exits and its output is parsed.
    /// Working and blocked records are removed; the others remain.
    public func programStatusProcessExited() {
        if programStatusStore.removeActiveRecords() { programStatusDidChange() }
    }

    private func programStatusDidChange() {
        tdel?.programStatusChanged(source: self, records: programStatusRecords)
    }

    func oscProgramStatus(_ data: ArraySlice<UInt8>) {
        guard data.count <= ProgramStatusReport.maximumBodyBytes else { return }
        if ProgramStatusReport.isQuery(data) {
            // in tmux control mode tmux answers for the pane: tmux since November
            // 2026 replies to the probe itself, and older tmux answers the DA1
            // that follows it.
            // a reply of ours would reach the program second, through send-keys,
            // and land in its input as typed text
            guard !parsingTmuxPaneContent else { return }
            // keep BEL or ST so the program can recognize the reply
            let ending = parser.oscTerminatedWithBel ? "\u{7}" : "\u{1b}\\"
            sendResponse("\u{1b}]7501;?" + ending)
            return
        }
        if programStatusStore.apply(report: data) {
            programStatusDidChange()
        }
    }

    // OSC 133 shell integration marks. Only a new prompt (A) matters here: it ends
    // working and blocked records, as the spec asks. Right (k=r), continuation (k=c)
    // and secondary (k=s) prompts are part of the current prompt, and marks on the
    // alternate screen are ignored
    func oscSemanticPrompt(_ data: ArraySlice<UInt8>) {
        guard let first = data.first, first == UInt8(ascii: "A"),
              data.count == 1 || data[data.index(after: data.startIndex)] == UInt8(ascii: ";"),
              buffer === buffers.normal else { return }
        let options = data.dropFirst().split(separator: UInt8(ascii: ";"))
        for option in options where option.starts(with: Array("k=".utf8)) {
            let kind = option.dropFirst(2)
            if kind.elementsEqual([UInt8(ascii: "r")]) || kind.elementsEqual([UInt8(ascii: "c")])
                || kind.elementsEqual([UInt8(ascii: "s")]) {
                return
            }
        }
        programStatusProcessExited()
    }
}

// MARK: - background tmux panes

extension Terminal {
    private static let backgroundPaneMarkers: [[UInt8]] =
        ["]7501;", "]133;A", "codingagenthook"].map { Array($0.utf8) }
    // an unterminated sequence longer than this is not status and is dropped
    private static let backgroundPaneTailLimit = 4096

    // A control client receives %output for every pane, while only the current pane is
    // parsed into the terminal. The others are looked through here for OSC 7501 reports,
    // new prompt marks and agent hooks, which are handed to the tmux delegate. `encoded`
    // is the octal-escaped data of one %output line, where the OSC text stays readable,
    // so output without any of it costs a search and no decoding
    func scanBackgroundPaneOutput(paneId: String, encoded: ArraySlice<UInt8>, decode: (ArraySlice<UInt8>) -> [UInt8]) {
        let tail = tmuxBackgroundPaneTails[paneId]
        guard tail != nil || Self.backgroundPaneMarkers.contains(where: { encoded.firstRange(of: $0) != nil }) else {
            return
        }
        var decoded = (tail ?? []) + decode(encoded)
        decoded.replace("\u{1b}Ptmux;\u{1b}\u{1b}", "\u{1b}")

        var index = decoded.startIndex
        var unterminated: Int?
        while let escape = decoded[index...].firstIndex(of: 0x1b) {
            let open = escape + 1
            guard open < decoded.endIndex else { unterminated = escape; break }
            guard decoded[open] == UInt8(ascii: "]") else { index = open; continue }
            let bodyStart = open + 1
            // BEL or ESC \ end it; an ESC starting anything else ends it too, as in the parser
            guard let end = decoded[bodyStart...].firstIndex(where: { $0 == 0x07 || $0 == 0x1b }) else {
                unterminated = escape
                break
            }
            dispatchBackgroundPaneOsc(paneId: paneId, decoded[bodyStart..<end])
            index = decoded[end] == 0x1b && end + 1 < decoded.endIndex && decoded[end + 1] == 0x5c ? end + 2 : end + 1
            if index >= decoded.endIndex { break }
        }
        if let unterminated, decoded.endIndex - unterminated <= Self.backgroundPaneTailLimit {
            tmuxBackgroundPaneTails[paneId] = Array(decoded[unterminated...])
        } else {
            tmuxBackgroundPaneTails[paneId] = nil
        }
    }

    private func dispatchBackgroundPaneOsc(paneId: String, _ osc: ArraySlice<UInt8>) {
        let semicolon = osc.firstIndex(of: UInt8(ascii: ";")) ?? osc.endIndex
        let code = EscapeSequenceParser.parseInt(osc[osc.startIndex..<semicolon])
        let content = semicolon < osc.endIndex ? osc[(semicolon + 1)...] : []
        switch code {
        case 6, 133, 7501:
            tmuxDelegate?.tmuxBackgroundPaneOsc(source: self, paneId: paneId, code: code, content: content)
        default:
            break
        }
    }
}

struct ProgramStatusReport {
    // 4096 bytes for the whole sequence, less OSC, "7501;" and ST
    static let maximumBodyBytes = 4087

    let id: String
    let clear: Bool
    let record: TerminalProgramStatus?

    static func isQuery(_ data: ArraySlice<UInt8>) -> Bool {
        data.elementsEqual([UInt8(ascii: "?")])
    }

    static func parse(_ data: ArraySlice<UInt8>) -> ProgramStatusReport? {
        var fields: [String: String] = [:]
        for pair in data.split(separator: UInt8(ascii: ":"), omittingEmptySubsequences: false) {
            guard let equal = pair.firstIndex(of: UInt8(ascii: "=")) else { continue }
            let key = trim(pair[..<equal])
            let value = trim(pair[pair.index(after: equal)...])
            guard key.count <= 16 else { return nil }
            guard !key.isEmpty, key.allSatisfy({ (97...122).contains($0) }) else { continue }
            let name = String(decoding: key, as: UTF8.self)
            switch name {
            case "msg": guard value.count <= 2732 else { return nil }
            case "title": guard value.count <= 256 else { return nil }
            case "app": guard value.count <= 32 else { return nil }
            case "id": guard value.count <= 128 else { return nil }
            default: break
            }
            // a malformed id must never select the root record
            if name == "id", !validId(value) { return nil }
            guard value.allSatisfy(isValueByte) else { continue }
            // validate every pair before replacement, including repeated keys
            switch name {
            case "msg", "title":
                let decodedLimit = name == "msg" ? 2048 : 192
                guard let text = decodeText(value, limit: decodedLimit) else { return nil }
                fields[name] = text
            case "app", "id", "state", "kind", "progress":
                fields[name] = String(decoding: value, as: UTF8.self)
            default:
                continue
            }
        }
        let id = fields["id"] ?? ""
        if fields["state"] == "clear" { return Self(id: id, clear: true, record: nil) }
        guard let value = fields["state"],
              let state = TerminalProgramStatusState(rawValue: value) else { return nil }
        let kind = state == .blocked ? fields["kind"].flatMap(TerminalProgramStatusKind.init(rawValue:)) : nil
        var progress: Int?
        if state == .working || state == .blocked,
           let text = fields["progress"], !text.isEmpty,
           text.utf8.allSatisfy({ (48...57).contains($0) }),
           let number = Int(text), (0...100).contains(number) {
            progress = number
        }
        let app = fields["app"].flatMap { validSegment($0.utf8) ? $0 : nil }
        let record = TerminalProgramStatus(id: id, state: state, kind: kind,
                                           progress: progress, app: app, effectiveApp: app,
                                           title: fields["title"], message: fields["msg"])
        return Self(id: id, clear: false, record: record)
    }

    private static func trim(_ bytes: ArraySlice<UInt8>) -> ArraySlice<UInt8> {
        var result = bytes
        while let first = result.first, isWhitespace(first) { result = result.dropFirst() }
        while let last = result.last, isWhitespace(last) { result = result.dropLast() }
        return result
    }

    private static func isWhitespace(_ byte: UInt8) -> Bool {
        byte == 32 || (9...13).contains(byte)
    }

    private static func isValueByte(_ byte: UInt8) -> Bool {
        (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte)
            || [95, 46, 44, 43, 47, 61, 45].contains(byte)
    }

    private static func validSegment<C: Collection>(_ bytes: C) -> Bool where C.Element == UInt8 {
        (1...32).contains(bytes.count) && bytes.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0)
                || $0 == 95 || $0 == 46 || $0 == 43 || $0 == 45
        }
    }

    private static func validId(_ bytes: ArraySlice<UInt8>) -> Bool {
        guard !bytes.isEmpty, bytes.count <= 128 else { return false }
        let segments = bytes.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false)
        return segments.count <= 8 && segments.allSatisfy { validSegment($0) }
    }

    // standard base64 with optional padding, which must decode to UTF-8
    // without control characters
    private static func decodeText(_ bytes: ArraySlice<UInt8>, limit: Int) -> String? {
        let content = bytes.prefix { $0 != 61 }
        let padding = bytes.count - content.count
        let remainder = content.count % 4
        guard remainder != 1, padding <= 2,
              bytes.dropFirst(content.count).allSatisfy({ $0 == 61 }),
              padding == 0 || (bytes.count % 4 == 0 && padding == 4 - remainder) else { return nil }
        var decoded: [UInt8] = []
        var bits: UInt32 = 0
        var count = 0
        for byte in content {
            let value: UInt32
            switch byte {
            case 65...90: value = UInt32(byte - 65)
            case 97...122: value = UInt32(byte - 97 + 26)
            case 48...57: value = UInt32(byte - 48 + 52)
            case 43: value = 62
            case 47: value = 63
            default: return nil
            }
            bits = (bits << 6) | value
            count += 6
            if count >= 8 {
                count -= 8
                decoded.append(UInt8((bits >> UInt32(count)) & 255))
                guard decoded.count <= limit else { return nil }
                bits &= (1 << UInt32(count)) - 1
            }
        }
        guard bits == 0, let text = String(bytes: decoded, encoding: .utf8),
              !text.unicodeScalars.contains(where: {
                  $0.value <= 31 || (127...159).contains($0.value)
              }) else { return nil }
        return text
    }
}
