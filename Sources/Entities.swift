//
//  Entities.swift
//  SwifSoup
//
//  Created by Nabil Chatbi on 29/09/16.
//

public import Foundation
internal import SwiftSoupAdapter
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/**
 HTML entities, and escape routines.
 
 Source: [W3C HTML named character references](http://www.w3.org/TR/html5/named-character-references.html#named-character-references)
 */
public final class Entities: Sendable {
    private static let commonNamedEntities: [ArraySlice<UInt8>: [UnicodeScalar]] = [
        "lt".utf8ArraySlice: [UnicodeScalar(TokeniserStateVars.lessThanByte)],
        "gt".utf8ArraySlice: [UnicodeScalar(TokeniserStateVars.greaterThanByte)],
        "amp".utf8ArraySlice: [UnicodeScalar(TokeniserStateVars.ampersandByte)],
        "quot".utf8ArraySlice: [UnicodeScalar(TokeniserStateVars.quoteByte)],
        "apos".utf8ArraySlice: [UnicodeScalar(TokeniserStateVars.apostropheByte)],
    ]
    private static let empty = -1
    private static let emptyName = ""
    private static let codepointRadix: Int = 36
    
    private static let ampEntityUTF8 = "&amp;".utf8Array
    private static let nbspEntityUTF8 = "&nbsp;".utf8Array
    private static let xa0EntityUTF8 = "&#xa0;".utf8Array
    private static let ltEntityUTF8 = "&lt;".utf8Array
    private static let gtEntityUTF8 = "&gt;".utf8Array
    private static let quotEntityUTF8 = "&quot;".utf8Array
    private static let escapeTableHtml: [UInt8] = {
        var table = [UInt8](repeating: 0, count: 256)
        table[Int(TokeniserStateVars.ampersandByte)] = 1
        table[Int(TokeniserStateVars.lessThanByte)] = 2
        table[Int(TokeniserStateVars.greaterThanByte)] = 3
        return table
    }()

    @inline(__always)
    private static func compareName(_ lhs: ArraySlice<UInt8>, _ rhs: ByteSlice) -> Int {
        let lhsCount = lhs.count
        let rhsCount = rhs.count
        if lhsCount == 0 || rhsCount == 0 {
            if lhsCount == rhsCount { return 0 }
            return lhsCount < rhsCount ? -1 : 1
        }
        let limit = lhsCount < rhsCount ? lhsCount : rhsCount
        var li = lhs.startIndex
        var ri = 0
        var remaining = limit
        while remaining > 0 {
            let lb = lhs[li]
            let rb = rhs[ri]
            if lb != rb {
                return lb < rb ? -1 : 1
            }
            li = lhs.index(after: li)
            ri &+= 1
            remaining &-= 1
        }
        if lhsCount == rhsCount { return 0 }
        return lhsCount < rhsCount ? -1 : 1
    }

    @inline(__always)
    private static func multipointsForName(_ name: ByteSlice) -> [UnicodeScalar]? {
        return EscapeMode.staticData.multipoints[name.toArraySlice()]
    }
    private static let escapeTableAttrHtml: [UInt8] = {
        var table = [UInt8](repeating: 0, count: 256)
        table[Int(TokeniserStateVars.ampersandByte)] = 1
        table[Int(TokeniserStateVars.quoteByte)] = 4
        return table
    }()
    private static let escapeTableAttrXhtml: [UInt8] = {
        var table = [UInt8](repeating: 0, count: 256)
        table[Int(TokeniserStateVars.ampersandByte)] = 1
        table[Int(TokeniserStateVars.quoteByte)] = 4
        table[Int(TokeniserStateVars.lessThanByte)] = 2
        return table
    }()
    
    private static let spaceString: [UInt8] = [TokeniserStateVars.spaceByte]
    @usableFromInline
    static let asciiUpperLimitByte: UInt8 = TokeniserStateVars.asciiUpperLimitByte
    @usableFromInline
    static let utf8Lead3Min: UInt8 = StringUtil.utf8Lead3Min
    @usableFromInline
    static let utf8Lead4Min: UInt8 = StringUtil.utf8Lead4Min
    @usableFromInline
    static let hexNibbleMask: Int = 0xF

    fileprivate struct PackedNamedEntityEntry {
        let isBase: Bool
        let scalar: UnicodeScalar?
        let multipoints: [UnicodeScalar]?
        let cachedCodepoints: [UnicodeScalar]

        @inline(__always)
        func codepoints() -> [UnicodeScalar] {
            return cachedCodepoints
        }
    }

    internal static let maxLegacyNameLength = EscapeMode.base.entitiesByName.map { $0.name.count }.max() ?? 0

    private static let packedNamedEntityLookup: [UInt64: PackedNamedEntityEntry] = {
        var baseKeys = Set<UInt64>()
        baseKeys.reserveCapacity(EscapeMode.base.entitiesByName.count)
        for entry in EscapeMode.base.entitiesByName {
            if let key = packAsciiEntityKey(entry.name) {
                baseKeys.insert(key)
            }
        }

        var lookup: [UInt64: PackedNamedEntityEntry] = [:]
        lookup.reserveCapacity(EscapeMode.extended.entitiesByName.count)
        for entry in EscapeMode.extended.entitiesByName {
            guard let key = packAsciiEntityKey(entry.name) else { continue }
            let multipoints = EscapeMode.staticData.multipoints[entry.name]
            let cachedCodepoints: [UnicodeScalar]
            if let multipoints {
                cachedCodepoints = multipoints
            } else {
                cachedCodepoints = [entry.scalar]
            }
            lookup[key] = PackedNamedEntityEntry(
                isBase: baseKeys.contains(key),
                scalar: multipoints == nil ? entry.scalar : nil,
                multipoints: multipoints,
                cachedCodepoints: cachedCodepoints
            )
        }
        return lookup
    }()

    @inline(__always)
    private static func packAsciiEntityKey(_ name: ArraySlice<UInt8>) -> UInt64? {
        let count = name.count
        if count == 0 || count > 8 { return nil }
        var key: UInt64 = UInt64(count) << 56
        var shift: UInt64 = 0
        for byte in name {
            if byte >= asciiUpperLimitByte { return nil }
            key |= UInt64(byte) << shift
            shift &+= 8
        }
        return key
    }

    @inline(__always)
    private static func packAsciiEntityKey(_ name: ByteSlice) -> UInt64? {
        let count = name.count
        if count == 0 || count > 8 { return nil }
        var key: UInt64 = UInt64(count) << 56
        var shift: UInt64 = 0
        for byte in name {
            if byte >= asciiUpperLimitByte { return nil }
            key |= UInt64(byte) << shift
            shift &+= 8
        }
        return key
    }

    @inline(__always)
    fileprivate static func lookupNamedEntityFast(_ name: ArraySlice<UInt8>, allowExtended: Bool) -> PackedNamedEntityEntry? {
        guard let key = packAsciiEntityKey(name) else { return nil }
        guard let entry = packedNamedEntityLookup[key] else { return nil }
        if allowExtended || entry.isBase {
            return entry
        }
        return nil
    }

    @inline(__always)
    fileprivate static func lookupNamedEntityFast(_ name: ByteSlice, allowExtended: Bool) -> PackedNamedEntityEntry? {
        guard let key = packAsciiEntityKey(name) else { return nil }
        guard let entry = packedNamedEntityLookup[key] else { return nil }
        if allowExtended || entry.isBase {
            return entry
        }
        return nil
    }

    @inline(__always)
    fileprivate static func codepointsForBaseName(_ name: ArraySlice<UInt8>) -> [UnicodeScalar]? {
        if let scalar = EscapeMode.base.codepointForName(name) {
            if let multipoints = EscapeMode.staticData.multipoints[name] {
                return multipoints
            }
            return [scalar]
        }
        return nil
    }

    @inline(__always)
    fileprivate static func codepointsForBaseName(_ name: ByteSlice) -> [UnicodeScalar]? {
        if let scalar = EscapeMode.base.codepointForName(name) {
            if let multipoints = multipointsForName(name) {
                return multipoints
            }
            return [scalar]
        }
        return nil
    }

    public final class EscapeMode: Equatable, Sendable {
        /// Helper struct to gather static read-only data.
        fileprivate struct StaticData: Sendable {
            let xhtml: EscapeMode
            let base: EscapeMode
            let extended: EscapeMode
            let multipoints: Dictionary<ArraySlice<UInt8>, [UnicodeScalar]>
        }
        
        fileprivate static let staticData: StaticData = {
            var multipoints: Dictionary<ArraySlice<UInt8>, [UnicodeScalar]> = [:]
            let xhtml: EscapeMode = EscapeMode(string: Entities.xhtml, size: 4, id: 0, multipoints: &multipoints)
            let base: EscapeMode = EscapeMode(string: Entities.base, size: 106, id: 1, multipoints: &multipoints)
            let extended: EscapeMode = EscapeMode(string: Entities.full, size: 2125, id: 2, multipoints: &multipoints)
            
            return StaticData(xhtml: xhtml, base: base, extended: extended, multipoints: multipoints)
        }()
        
        
        /** Restricted entities suitable for XHTML output: lt, gt, amp, and quot only. */
        public static var xhtml: EscapeMode { staticData.xhtml }
        /** Default HTML output entities. */
        public static var base: EscapeMode { staticData.base }
        /** Complete HTML entities. */
        public static var extended: EscapeMode { staticData.extended }
        
        fileprivate let value: Int
        
        struct NamedCodepoint {
            let scalar: UnicodeScalar
            let name: ArraySlice<UInt8>
        }
        
        /// Array of named references, sorted by name for binary search. built by BuildEntities.
        /// The few entities that map to a multi-codepoint sequence go into multipoints.
        fileprivate let entitiesByName: [NamedCodepoint]
        
        /// Array of single-codepoint entities in codepoint order, used to pick a name when escaping.
        /// Multi-codepoint names (like `nvle`, which is ≤ followed by U+20D2) are left out.
        fileprivate let entitiesByCodepoint: [NamedCodepoint]
        
        public static func == (left: EscapeMode, right: EscapeMode) -> Bool {
            return left.value == right.value
        }
        
        static func != (left: EscapeMode, right: EscapeMode) -> Bool {
            return left.value != right.value
        }
        
        private static let codeDelims = ParsingStrings([",", ";"])
        
        init(string: [UInt8], size: Int, id: Int, multipoints: inout Dictionary<ArraySlice<UInt8>, [UnicodeScalar]>) {
            value = id
            let reader: CharacterReader = CharacterReader(string)
            
            var entitiesByNameMap: [NamedCodepoint] = []
            entitiesByNameMap.reserveCapacity(size)
            var singleCodepointEntities: [NamedCodepoint] = []
            singleCodepointEntities.reserveCapacity(size)
            
            let equals = UTF8Arrays.equalSign
            let semicolon = UTF8Arrays.semicolon
            let newline = UTF8Arrays.newline
            
            while !reader.isEmpty() {
                let name: ArraySlice<UInt8> = reader.consumeToSlice(equals).toArraySlice()
                reader.advance()
                let cp1: Int = reader.consumeToAnySlice(EscapeMode.codeDelims).toArraySlice().toIntAscii(radix: codepointRadix) ?? 0
                let codeDelim: UnicodeScalar = reader.current()
                reader.advance()
                let cp2: Int
                if codeDelim == "," {
                    cp2 = reader.consumeToSlice(semicolon).toArraySlice().toIntAscii(radix: codepointRadix) ?? 0
                    reader.advance()
                } else {
                    cp2 = empty
                }
                let _ = reader.consumeToSlice(newline).toArraySlice().toIntAscii(radix: codepointRadix) ?? 0
                reader.advance()
                
                let entity = NamedCodepoint(scalar: UnicodeScalar(cp1)!, name: name)
                entitiesByNameMap.append(entity)
                
                if cp2 != empty {
                    multipoints[name] = [UnicodeScalar(cp1)!, UnicodeScalar(cp2)!]
                } else {
                    singleCodepointEntities.append(entity)
                }
            }
            // Entities should start in name order, but better safe than sorry...
            entitiesByNameMap.sort() { a, b in a.name < b.name }
            
            self.entitiesByName = entitiesByNameMap
            self.entitiesByCodepoint = singleCodepointEntities.sorted() { a, b in a.scalar < b.scalar }
        }
        
        /// Only returns the first of potentially multiple codepoints
        public func codepointForName(_ name: [UInt8]) -> UnicodeScalar? {
            return codepointForName(name[...])
        }
        
        /// Only returns the first of potentially multiple codepoints
        public func codepointForName(_ name: ArraySlice<UInt8>) -> UnicodeScalar? {
            let ix = entitiesByName.binarySearch { $0.name < name }
            guard ix < entitiesByName.endIndex else { return nil }
            let entity = entitiesByName[ix]
            guard entity.name == name else { return nil }
            return entity.scalar
        }
        
        public func codepointForName(_ name: String) -> UnicodeScalar? {
            return codepointForName(name.utf8Array)
        }
        
        /// Search by first codepoint only
        public func nameForCodepoint(_ codepoint: UnicodeScalar) -> String? {
            guard let best = bestNameForScalar(codepoint) else { return nil }
            return String(decoding: best, as: UTF8.self)
        }
        
        public func nameForCodepoint(_ codepoint: [UInt8]) -> [UInt8]? {
            guard !codepoint.isEmpty else { return nil }
            var iterator = codepoint.makeIterator()
            var utf8Decoder = UTF8()
            guard case .scalarValue(let scalar) = utf8Decoder.decode(&iterator) else {
                return nil
            }
            guard let best = bestNameForScalar(scalar) else { return nil }
            return Array(best)
        }

        public func nameForCodepoint(_ codepoint: ArraySlice<UInt8>) -> ArraySlice<UInt8>? {
            guard !codepoint.isEmpty else { return nil }
            var iterator = codepoint.makeIterator()
            var utf8Decoder = UTF8()
            guard case .scalarValue(let scalar) = utf8Decoder.decode(&iterator) else {
                return nil
            }
            return bestNameForScalar(scalar)
        }

        func nameForCodepoint(_ codepoint: ByteSlice) -> ArraySlice<UInt8>? {
            guard !codepoint.isEmpty else { return nil }
            var iterator = codepoint.makeIterator()
            var utf8Decoder = UTF8()
            guard case .scalarValue(let scalar) = utf8Decoder.decode(&iterator) else {
                return nil
            }
            return bestNameForScalar(scalar)
        }

        func codepointForName(_ name: ByteSlice) -> UnicodeScalar? {
            let ix = entitiesByName.binarySearch { Entities.compareName($0.name, name) < 0 }
            guard ix < entitiesByName.endIndex else { return nil }
            let entity = entitiesByName[ix]
            guard Entities.compareName(entity.name, name) == 0 else { return nil }
            return entity.scalar
        }

        @inline(__always)
        private func bestNameForScalar(_ scalar: UnicodeScalar) -> ArraySlice<UInt8>? {
            var ix = entitiesByCodepoint.binarySearch { $0.scalar < scalar }
            var best: ArraySlice<UInt8>? = nil
            while ix < entitiesByCodepoint.endIndex && entitiesByCodepoint[ix].scalar == scalar {
                let candidate = entitiesByCodepoint[ix].name
                if let current = best {
                    if current.lexicographicallyPrecedes(candidate) {
                        best = candidate
                    }
                } else {
                    best = candidate
                }
                entitiesByCodepoint.formIndex(after: &ix)
            }
            return best
        }
        
        private func size() -> Int {
            return entitiesByName.count
        }
    }
    
    /**
     Check if the input is a known named entity
     - parameter name: the possible entity name (e.g. "lt" or "amp")
     - returns: true if a known named entity
     */
    public static func isNamedEntity(_ name: ArraySlice<UInt8>) -> Bool {
        return (EscapeMode.extended.codepointForName(name) != nil)
    }
    
    /**
     Check if the input is a known named entity in the base entity set.
     - parameter name: the possible entity name (e.g. "lt" or "amp")
     - returns: true if a known named entity in the base set
     - seealso: ``isNamedEntity(_:)``
     */
    public static func isBaseNamedEntity(_ name: ArraySlice<UInt8>) -> Bool {
        return EscapeMode.base.codepointForName(name) != nil
    }
    
    /**
     Get the character(s) represented by the named entitiy
     - parameter name: entity (e.g. "lt" or "amp")
     - returns: the string value of the character(s) represented by this entity, or "" if not defined
     */
    public static func getByName(name: String) -> String? {
        return getByName(name: name.utf8ArraySlice)
    }
    
    public static func getByName(name: ArraySlice<UInt8>) -> String? {
        if let scalars = codepointsForName(name) {
            return String(String.UnicodeScalarView(scalars))
        }
        return nil
    }

    static func getByName(name: ByteSlice) -> String? {
        if let scalars = codepointsForName(name) {
            return String(String.UnicodeScalarView(scalars))
        }
        return nil
    }

    public static func codepointsForName(_ name: ArraySlice<UInt8>) -> [UnicodeScalar]? {
        if let common = commonNamedEntities[name] {
            return common
        }
        if let scalars = EscapeMode.staticData.multipoints[name] {
            return scalars
        }

        if let scalar = EscapeMode.extended.codepointForName(name) {
            return [scalar]
        }
        return nil
    }

    static func codepointsForName(_ name: ByteSlice) -> [UnicodeScalar]? {
        if let fast = lookupNamedEntityFast(name, allowExtended: true) {
            return fast.codepoints()
        }
        if let multipoints = multipointsForName(name) {
            return multipoints
        }
        if let scalar = EscapeMode.extended.codepointForName(name) {
            return [scalar]
        }
        return nil
    }

    @inline(__always)
    internal static func lookupNamedEntity(_ name: ArraySlice<UInt8>, allowExtended: Bool) -> [UnicodeScalar]? {
        if let fast = lookupNamedEntityFast(name, allowExtended: allowExtended) {
            return fast.codepoints()
        }
        if allowExtended {
            return codepointsForName(name)
        }
        return codepointsForBaseName(name)
    }

    @inline(__always)
    internal static func lookupNamedEntity(_ name: ByteSlice, allowExtended: Bool) -> [UnicodeScalar]? {
        if let fast = lookupNamedEntityFast(name, allowExtended: allowExtended) {
            return fast.codepoints()
        }
        if allowExtended {
            return codepointsForName(name)
        }
        return codepointsForBaseName(name)
    }

    
    public static func escape(_ string: String, _ encode: String.Encoding = .utf8 ) -> String {
        return Entities.escape(string, OutputSettings().charset(encode).escapeMode(Entities.EscapeMode.extended))
    }
    
    public static func escape(_ string: String, _ out: OutputSettings) -> String {
        let accum = StringBuilder.acquire()
        defer { StringBuilder.release(accum) }
        escape(accum, string.utf8Array, out, false, false, false)
        return accum.toString()
    }
    
    @inline(__always)
    internal static func utf8CharLength(for byte: UInt8) -> Int {
        if byte < asciiUpperLimitByte { return 1 }
        else if byte < utf8Lead3Min { return 2 }
        else if byte < utf8Lead4Min { return 3 }
        else { return 4 }
    }

    /// Other U+0080...U+00BF scalars share NBSP's C2 lead byte. Keep searching
    /// after a non-NBSP occurrence, without reading beyond the supplied buffer.
    @usableFromInline
    @inline(__always)
    internal static func containsNonBreakingSpace(_ bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        guard bytes.count >= 2, let base = bytes.baseAddress else { return false }
        var offset = 0
        while offset < bytes.count - 1,
            let found = unsafe memchr(base + offset, Int32(StringUtil.utf8NBSPLead), bytes.count - 1 - offset)
        {
            let index = unsafe base.distance(to: found.assumingMemoryBound(to: UInt8.self))
            if unsafe base[index + 1] == StringUtil.utf8NBSPTrail { return true }
            offset = index + 1
        }
        return false
    }

    @inline(__always)
    private static func escapeFastAscii(
        _ accum: StringBuilder,
        _ base: UnsafePointer<UInt8>,
        _ count: Int,
        _ escapeMode: EscapeMode,
        _ inAttribute: Bool,
        _ escapeLt: Bool
    ) {
        let table = inAttribute
            ? (escapeLt ? escapeTableAttrXhtml : escapeTableAttrHtml)
            : escapeTableHtml
        var i = 0
        while i < count {
            let b = unsafe base[i]
            if b < asciiUpperLimitByte {
                let escape = table[Int(b)]
                if escape == 0 {
                    var j = i &+ 1
                    while j < count {
                        let nb = unsafe base[j]
                        if nb >= asciiUpperLimitByte || table[Int(nb)] != 0 {
                            break
                        }
                        j &+= 1
                    }
                    unsafe accum.write(contentsOf: base.advanced(by: i), count: j &- i)
                    i = j
                    continue
                }
                switch escape {
                case 1:
                    accum.append(ampEntityUTF8)
                case 2:
                    accum.append(ltEntityUTF8)
                case 3:
                    accum.append(gtEntityUTF8)
                case 4:
                    accum.append(quotEntityUTF8)
                default:
                    accum.append(b)
                }
                i &+= 1
                continue
            }
            let len = utf8CharLength(for: b)
            let end = min(i &+ len, count)
            if unsafe end &- i == 2 && base[i] == StringUtil.utf8NBSPLead && base[i &+ 1] == StringUtil.utf8NBSPTrail {
                accum.append(escapeMode == .xhtml ? xa0EntityUTF8 : nbspEntityUTF8)
                i = end
                continue
            }
            var runEnd = end
            while runEnd < count {
                let next = unsafe base[runEnd]
                if next < asciiUpperLimitByte { break }
                let nextEnd = min(runEnd &+ utf8CharLength(for: next), count)
                if unsafe nextEnd &- runEnd == 2 && next == StringUtil.utf8NBSPLead
                    && base[runEnd &+ 1] == StringUtil.utf8NBSPTrail
                {
                    break
                }
                runEnd = nextEnd
            }
            unsafe accum.write(contentsOf: base.advanced(by: i), count: runEnd &- i)
            i = runEnd
        }
    }

    // this method is ugly, and does a lot. but other breakups cause rescanning and stringbuilder generations
    @usableFromInline
    @inline(__always)
    static func escape(
        _ accum: StringBuilder,
        _ string: [UInt8],
        _ out: OutputSettings,
        _ inAttribute: Bool,
        _ normaliseWhite: Bool,
        _ stripLeadingWhite: Bool
    ) {
        let escapeMode = out.escapeMode()
        let escapeLt = out.escapesLtInAttributes
        let encoder = out.encoder()
        let encoderIsAscii = encoder == .ascii
        let encoderKnownToBeAbleToEncode = encoder == .utf8 || encoder == .utf16 || encoder == .unicode
        let count = string.count
        if count == 1, !stripLeadingWhite, !normaliseWhite {
            let b = string[0]
            if !(encoderIsAscii && b >= asciiUpperLimitByte) &&
                b != TokeniserStateVars.ampersandByte &&
                !(b == TokeniserStateVars.lessThanByte && (!inAttribute || escapeLt)) &&
                !(b == TokeniserStateVars.greaterThanByte && !inAttribute) &&
                !(b == TokeniserStateVars.quoteByte && inAttribute) {
                accum.append(b)
                return
            }
        }
        if !stripLeadingWhite,
           normaliseWhite,
           encoderKnownToBeAbleToEncode,
           count > 0 {
            let needsEscape = string.withUnsafeBufferPointer { buf -> Bool in
                guard let base = buf.baseAddress else { return false }
                let len = buf.count
                if unsafe memchr(base, Int32(TokeniserStateVars.spaceByte), len) != nil || memchr(base, Int32(TokeniserStateVars.tabByte), len) != nil
                    || memchr(base, Int32(TokeniserStateVars.newLineByte), len) != nil || memchr(base, Int32(TokeniserStateVars.formFeedByte), len) != nil
                    || memchr(base, Int32(TokeniserStateVars.carriageReturnByte), len) != nil || memchr(base, Int32(TokeniserStateVars.verticalTabByte), len) != nil
                {
                    return true
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.ampersandByte), len) != nil {
                    return true
                }
                if unsafe containsNonBreakingSpace(buf) { return true }
                if inAttribute {
                    if escapeLt,
                        unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil
                    {
                        return true
                    }
                    if unsafe memchr(base, Int32(TokeniserStateVars.quoteByte), len) != nil {
                        return true
                    }
                    return false
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil {
                    return true
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.greaterThanByte), len) != nil {
                    return true
                }
                return false
            }
            if !needsEscape {
                accum.append(string)
                return
            }
        }
        if !stripLeadingWhite,
           !normaliseWhite,
           encoderKnownToBeAbleToEncode,
           count > 0 {
            let needsEscape = string.withUnsafeBufferPointer { buf -> Bool in
                guard let base = buf.baseAddress else { return false }
                let len = buf.count
                if unsafe memchr(base, Int32(TokeniserStateVars.ampersandByte), len) != nil {
                    return true
                }
                if unsafe containsNonBreakingSpace(buf) { return true }
                if inAttribute {
                    if escapeLt,
                        unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil
                    {
                        return true
                    }
                    if unsafe memchr(base, Int32(TokeniserStateVars.quoteByte), len) != nil {
                        return true
                    }
                    return false
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil {
                    return true
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.greaterThanByte), len) != nil {
                    return true
                }
                return false
            }
            if !needsEscape {
                accum.append(string)
                return
            }
        }
        if !stripLeadingWhite,
           (encoderKnownToBeAbleToEncode || encoderIsAscii),
           count > 0 {
            var needsEscape = false
            var sawWhitespace = false
            for i in string.indices {
                let b = string[i]
                if encoderIsAscii && b >= asciiUpperLimitByte {
                    needsEscape = true
                    break
                }
                if b == StringUtil.utf8NBSPLead,
                   i + 1 < string.endIndex,
                   string[i + 1] == StringUtil.utf8NBSPTrail {
                    needsEscape = true
                    break
                }
                if normaliseWhite && b.isWhitespace {
                    sawWhitespace = true
                    break
                }
                if b == TokeniserStateVars.ampersandByte ||
                    b == TokeniserStateVars.lessThanByte ||
                    b == TokeniserStateVars.greaterThanByte ||
                    (inAttribute && b == TokeniserStateVars.quoteByte) {
                    needsEscape = true
                    break
                }
            }
            if !needsEscape && (!normaliseWhite || !sawWhitespace) {
                accum.append(string)
                return
            }
        }
        if !stripLeadingWhite,
           !normaliseWhite,
           encoderKnownToBeAbleToEncode,
           !encoderIsAscii,
           count > 0 {
            string.withUnsafeBufferPointer { buf in
                guard let base = buf.baseAddress else { return }
                unsafe escapeFastAscii(accum, base, count, escapeMode, inAttribute, escapeLt)
            }
            return
        }
        string.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else { return }
            var i = 0
            var lastWasWhite = false, reachedNonWhite = false
            while i < count {
                let b = unsafe base[i]
                if normaliseWhite && b.isWhitespace {
                    var j = i
                    while unsafe j < count && base[j].isWhitespace {
                        j += 1
                    }
                    if (!reachedNonWhite && stripLeadingWhite) || lastWasWhite {
                        i = j
                        continue
                    }
                    accum.append(TokeniserStateVars.spaceByte)
                    lastWasWhite = true
                    i = j
                    continue
                }
                lastWasWhite = false
                reachedNonWhite = true
                if b < asciiUpperLimitByte {
                    if b != TokeniserStateVars.ampersandByte &&
                        b != TokeniserStateVars.lessThanByte &&
                        b != TokeniserStateVars.greaterThanByte &&
                        (!inAttribute || b != TokeniserStateVars.quoteByte) {
                        var j = i + 1
                        while j < count {
                            let nb = unsafe base[j]
                            if nb >= asciiUpperLimitByte {
                                break
                            }
                            if normaliseWhite && nb.isWhitespace {
                                break
                            }
                            if nb == TokeniserStateVars.ampersandByte ||
                                nb == TokeniserStateVars.lessThanByte ||
                                nb == TokeniserStateVars.greaterThanByte ||
                                (inAttribute && nb == TokeniserStateVars.quoteByte) {
                                break
                            }
                            j += 1
                        }
                        if j > i {
                            unsafe accum.write(contentsOf: base.advanced(by: i), count: j - i)
                            i = j
                            continue
                        }
                    }
                    switch b {
                    case TokeniserStateVars.ampersandByte:
                        accum.append(ampEntityUTF8)
                    case TokeniserStateVars.lessThanByte:
                        if !inAttribute || escapeLt {
                            accum.append(ltEntityUTF8)
                        } else {
                            accum.append(b)
                        }
                    case TokeniserStateVars.greaterThanByte:
                        if !inAttribute {
                            accum.append(gtEntityUTF8)
                        } else {
                            accum.append(b)
                        }
                    case TokeniserStateVars.quoteByte:
                        if inAttribute {
                            accum.append(quotEntityUTF8)
                        } else {
                            accum.append(b)
                        }
                    default:
                        if encoderKnownToBeAbleToEncode || canEncode(byte: b, encoder: encoder) {
                            accum.append(b)
                        } else {
                            appendEncoded(accum: accum, escapeMode: escapeMode, bytes: [b])
                        }
                    }
                    i += 1
                } else {
                    let len = utf8CharLength(for: b)
                    let end = i + len <= count ? i + len : count
                    if unsafe end - i == 2 && base[i] == StringUtil.utf8NBSPLead && base[i + 1] == StringUtil.utf8NBSPTrail {
                        // UTF-8 encoding of "\u{A0}"
                        accum.append(escapeMode == .xhtml ? xa0EntityUTF8 : nbspEntityUTF8)
                    } else if encoderKnownToBeAbleToEncode {
                        unsafe accum.write(contentsOf: base.advanced(by: i), count: end - i)
                    } else {
                        let startIndex = string.startIndex
                        let sliceStart = string.index(startIndex, offsetBy: i)
                        let sliceEnd = string.index(startIndex, offsetBy: end)
                        let charBytes = string[sliceStart..<sliceEnd]
                        if canEncode(bytes: charBytes, encoder: encoder) {
                            accum.append(charBytes)
                        } else {
                            appendEncoded(accum: accum, escapeMode: escapeMode, bytes: charBytes)
                        }
                    }
                    i += len
                }
            }
        }
    }


    @usableFromInline
    @inline(__always)
    static func escape(
        _ accum: StringBuilder,
        _ string: ArraySlice<UInt8>,
        _ out: OutputSettings,
        _ inAttribute: Bool,
        _ normaliseWhite: Bool,
        _ stripLeadingWhite: Bool
    ) {
        let escapeMode = out.escapeMode()
        let escapeLt = out.escapesLtInAttributes
        let encoder = out.encoder()
        let encoderIsAscii = encoder == .ascii
        let encoderKnownToBeAbleToEncode = encoder == .utf8 || encoder == .utf16 || encoder == .unicode
        let count = string.count
        if count == 1, !stripLeadingWhite, !normaliseWhite, let b = string.first {
            if !(encoderIsAscii && b >= asciiUpperLimitByte) &&
                b != TokeniserStateVars.ampersandByte &&
                !(b == TokeniserStateVars.lessThanByte && (!inAttribute || escapeLt)) &&
                !(b == TokeniserStateVars.greaterThanByte && !inAttribute) &&
                !(b == TokeniserStateVars.quoteByte && inAttribute) {
                accum.append(b)
                return
            }
        }
        if !stripLeadingWhite,
           normaliseWhite,
           encoderKnownToBeAbleToEncode,
           count > 0 {
            let needsEscape = string.withUnsafeBufferPointer { buf -> Bool in
                guard let base = buf.baseAddress else { return false }
                let len = buf.count
                if unsafe memchr(base, Int32(TokeniserStateVars.spaceByte), len) != nil || memchr(base, Int32(TokeniserStateVars.tabByte), len) != nil
                    || memchr(base, Int32(TokeniserStateVars.newLineByte), len) != nil || memchr(base, Int32(TokeniserStateVars.formFeedByte), len) != nil
                    || memchr(base, Int32(TokeniserStateVars.carriageReturnByte), len) != nil || memchr(base, Int32(TokeniserStateVars.verticalTabByte), len) != nil
                {
                    return true
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.ampersandByte), len) != nil {
                    return true
                }
                if unsafe containsNonBreakingSpace(buf) { return true }
                if inAttribute {
                    if escapeLt,
                        unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil
                    {
                        return true
                    }
                    if unsafe memchr(base, Int32(TokeniserStateVars.quoteByte), len) != nil {
                        return true
                    }
                    return false
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil {
                    return true
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.greaterThanByte), len) != nil {
                    return true
                }
                return false
            }
            if !needsEscape {
                accum.append(string)
                return
            }
        }
        if !stripLeadingWhite,
           !normaliseWhite,
           encoderKnownToBeAbleToEncode,
           count > 0 {
            let needsEscape = string.withUnsafeBufferPointer { buf -> Bool in
                guard let base = buf.baseAddress else { return false }
                let len = buf.count
                if unsafe memchr(base, Int32(TokeniserStateVars.ampersandByte), len) != nil {
                    return true
                }
                if unsafe containsNonBreakingSpace(buf) { return true }
                if inAttribute {
                    if escapeLt,
                        unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil
                    {
                        return true
                    }
                    if unsafe memchr(base, Int32(TokeniserStateVars.quoteByte), len) != nil {
                        return true
                    }
                    return false
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil {
                    return true
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.greaterThanByte), len) != nil {
                    return true
                }
                return false
            }
            if !needsEscape {
                accum.append(string)
                return
            }
        }
        if !stripLeadingWhite,
           (encoderKnownToBeAbleToEncode || encoderIsAscii),
           count > 0 {
            var needsEscape = false
            var sawWhitespace = false
            for i in string.indices {
                let b = string[i]
                if encoderIsAscii && b >= asciiUpperLimitByte {
                    needsEscape = true
                    break
                }
                if b == StringUtil.utf8NBSPLead,
                   string.index(after: i) < string.endIndex,
                   string[string.index(after: i)] == StringUtil.utf8NBSPTrail {
                    needsEscape = true
                    break
                }
                if normaliseWhite && b.isWhitespace {
                    sawWhitespace = true
                    break
                }
                if b == TokeniserStateVars.ampersandByte ||
                    b == TokeniserStateVars.lessThanByte ||
                    b == TokeniserStateVars.greaterThanByte ||
                    (inAttribute && b == TokeniserStateVars.quoteByte) {
                    needsEscape = true
                    break
                }
            }
            if !needsEscape && (!normaliseWhite || !sawWhitespace) {
                accum.append(string)
                return
            }
        }
        if !stripLeadingWhite,
           !normaliseWhite,
           encoderKnownToBeAbleToEncode,
           !encoderIsAscii,
           count > 0 {
            string.withUnsafeBufferPointer { buf in
                guard let base = buf.baseAddress else { return }
                unsafe escapeFastAscii(accum, base, count, escapeMode, inAttribute, escapeLt)
            }
            return
        }
        string.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else { return }
            var i = 0
            var lastWasWhite = false, reachedNonWhite = false
            while i < count {
                let b = unsafe base[i]
                if normaliseWhite && b.isWhitespace {
                    var j = i
                    while unsafe j < count && base[j].isWhitespace {
                        j += 1
                    }
                    if (!reachedNonWhite && stripLeadingWhite) || lastWasWhite {
                        i = j
                        continue
                    }
                    accum.append(TokeniserStateVars.spaceByte)
                    lastWasWhite = true
                    i = j
                    continue
                }
                lastWasWhite = false
                reachedNonWhite = true
                if b < asciiUpperLimitByte {
                    if b != TokeniserStateVars.ampersandByte &&
                        b != TokeniserStateVars.lessThanByte &&
                        b != TokeniserStateVars.greaterThanByte &&
                        (!inAttribute || b != TokeniserStateVars.quoteByte) {
                        var j = i + 1
                        while j < count {
                            let nb = unsafe base[j]
                            if nb >= asciiUpperLimitByte {
                                break
                            }
                            if normaliseWhite && nb.isWhitespace {
                                break
                            }
                            if nb == TokeniserStateVars.ampersandByte ||
                                nb == TokeniserStateVars.lessThanByte ||
                                nb == TokeniserStateVars.greaterThanByte ||
                                (inAttribute && nb == TokeniserStateVars.quoteByte) {
                                break
                            }
                            j += 1
                        }
                        if j > i {
                            unsafe accum.write(contentsOf: base.advanced(by: i), count: j - i)
                            i = j
                            continue
                        }
                    }
                    switch b {
                    case TokeniserStateVars.ampersandByte:
                        accum.append(ampEntityUTF8)
                    case TokeniserStateVars.lessThanByte:
                        if !inAttribute || escapeLt {
                            accum.append(ltEntityUTF8)
                        } else {
                            accum.append(b)
                        }
                    case TokeniserStateVars.greaterThanByte:
                        if !inAttribute {
                            accum.append(gtEntityUTF8)
                        } else {
                            accum.append(b)
                        }
                    case TokeniserStateVars.quoteByte:
                        if inAttribute {
                            accum.append(quotEntityUTF8)
                        } else {
                            accum.append(b)
                        }
                    default:
                        if encoderKnownToBeAbleToEncode || canEncode(byte: b, encoder: encoder) {
                            accum.append(b)
                        } else {
                            appendEncoded(accum: accum, escapeMode: escapeMode, bytes: [b])
                        }
                    }
                    i += 1
                } else {
                    let len = utf8CharLength(for: b)
                    let end = i + len <= count ? i + len : count
                    if unsafe end - i == 2 && base[i] == StringUtil.utf8NBSPLead && base[i + 1] == StringUtil.utf8NBSPTrail {
                        accum.append(escapeMode == .xhtml ? xa0EntityUTF8 : nbspEntityUTF8)
                    } else if encoderKnownToBeAbleToEncode {
                        unsafe accum.write(contentsOf: base.advanced(by: i), count: end - i)
                    } else {
                        let startIndex = string.startIndex
                        let sliceStart = string.index(startIndex, offsetBy: i)
                        let sliceEnd = string.index(startIndex, offsetBy: end)
                        let charBytes = string[sliceStart..<sliceEnd]
                        if canEncode(bytes: charBytes, encoder: encoder) {
                            accum.append(charBytes)
                        } else {
                            appendEncoded(accum: accum, escapeMode: escapeMode, bytes: charBytes)
                        }
                    }
                    i = end
                }
            }
        }
    }

    @usableFromInline
    @inline(__always)
    static func escape(
        _ accum: StringBuilder,
        _ string: ByteSlice,
        _ out: OutputSettings,
        _ inAttribute: Bool,
        _ normaliseWhite: Bool,
        _ stripLeadingWhite: Bool
    ) {
        let escapeMode = out.escapeMode()
        let escapeLt = out.escapesLtInAttributes
        let encoder = out.encoder()
        let encoderIsAscii = encoder == .ascii
        let encoderKnownToBeAbleToEncode = encoder == .utf8 || encoder == .utf16 || encoder == .unicode
        let count = string.count
        if count == 1, !stripLeadingWhite, !normaliseWhite {
            let b = string[0]
            if !(encoderIsAscii && b >= asciiUpperLimitByte) &&
                b != TokeniserStateVars.ampersandByte &&
                !(b == TokeniserStateVars.lessThanByte && (!inAttribute || escapeLt)) &&
                !(b == TokeniserStateVars.greaterThanByte && !inAttribute) &&
                !(b == TokeniserStateVars.quoteByte && inAttribute) {
                accum.append(b)
                return
            }
        }
        if count > 0,
           !stripLeadingWhite,
           normaliseWhite,
           encoderKnownToBeAbleToEncode {
            let needsEscape = unsafe string.withUnsafeBytes { buf -> Bool in
                guard let base = buf.baseAddress else { return false }
                let len = buf.count
                if unsafe memchr(base, Int32(TokeniserStateVars.spaceByte), len) != nil || memchr(base, Int32(TokeniserStateVars.tabByte), len) != nil
                    || memchr(base, Int32(TokeniserStateVars.newLineByte), len) != nil || memchr(base, Int32(TokeniserStateVars.formFeedByte), len) != nil
                    || memchr(base, Int32(TokeniserStateVars.carriageReturnByte), len) != nil || memchr(base, Int32(TokeniserStateVars.verticalTabByte), len) != nil
                {
                    return true
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.ampersandByte), len) != nil {
                    return true
                }
                if unsafe containsNonBreakingSpace(buf) { return true }
                if inAttribute {
                    if escapeLt,
                        unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil
                    {
                        return true
                    }
                    if unsafe memchr(base, Int32(TokeniserStateVars.quoteByte), len) != nil {
                        return true
                    }
                    return false
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil {
                    return true
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.greaterThanByte), len) != nil {
                    return true
                }
                return false
            }
            if !needsEscape {
                accum.append(string)
                return
            }
        }
        if count > 0,
           !stripLeadingWhite,
           !normaliseWhite,
           encoderKnownToBeAbleToEncode {
            let needsEscape = unsafe string.withUnsafeBytes { buf -> Bool in
                guard let base = buf.baseAddress else { return false }
                let len = buf.count
                if unsafe memchr(base, Int32(TokeniserStateVars.ampersandByte), len) != nil {
                    return true
                }
                if unsafe containsNonBreakingSpace(buf) { return true }
                if inAttribute {
                    if escapeLt,
                        unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil
                    {
                        return true
                    }
                    if unsafe memchr(base, Int32(TokeniserStateVars.quoteByte), len) != nil {
                        return true
                    }
                    return false
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.lessThanByte), len) != nil {
                    return true
                }
                if unsafe memchr(base, Int32(TokeniserStateVars.greaterThanByte), len) != nil {
                    return true
                }
                return false
            }
            if !needsEscape {
                accum.append(string)
                return
            }
        }
        if !stripLeadingWhite,
           !normaliseWhite,
           encoderKnownToBeAbleToEncode,
           !encoderIsAscii,
           count > 0 {
            unsafe string.withUnsafeBytes { buf in
                guard let base = buf.baseAddress else { return }
                unsafe escapeFastAscii(accum, base, count, escapeMode, inAttribute, escapeLt)
            }
            return
        }
        unsafe string.withUnsafeBytes { buf in
            guard let base = buf.baseAddress else { return }
            var i = 0
            var lastWasWhite = false
            var reachedNonWhite = false
            while i < count {
                let b = unsafe base[i]
                if normaliseWhite && b.isWhitespace {
                    var j = i
                    while unsafe j < count && base[j].isWhitespace {
                        j += 1
                    }
                    if (!reachedNonWhite && stripLeadingWhite) || lastWasWhite {
                        i = j
                        continue
                    }
                    accum.append(TokeniserStateVars.spaceByte)
                    lastWasWhite = true
                    i = j
                    continue
                }
                lastWasWhite = false
                reachedNonWhite = true
                if b < asciiUpperLimitByte {
                    if b != TokeniserStateVars.ampersandByte &&
                        b != TokeniserStateVars.lessThanByte &&
                        b != TokeniserStateVars.greaterThanByte &&
                        (!inAttribute || b != TokeniserStateVars.quoteByte) {
                        var j = i + 1
                        while j < count {
                            let nb = unsafe base[j]
                            if nb >= asciiUpperLimitByte {
                                break
                            }
                            if normaliseWhite && nb.isWhitespace {
                                break
                            }
                            if nb == TokeniserStateVars.ampersandByte ||
                                nb == TokeniserStateVars.lessThanByte ||
                                nb == TokeniserStateVars.greaterThanByte ||
                                (inAttribute && nb == TokeniserStateVars.quoteByte) {
                                break
                            }
                            j += 1
                        }
                        if j > i {
                            unsafe accum.write(contentsOf: base.advanced(by: i), count: j - i)
                            i = j
                            continue
                        }
                    }
                    switch b {
                    case TokeniserStateVars.ampersandByte:
                        accum.append(ampEntityUTF8)
                    case TokeniserStateVars.lessThanByte:
                        if !inAttribute || escapeLt {
                            accum.append(ltEntityUTF8)
                        } else {
                            accum.append(b)
                        }
                    case TokeniserStateVars.greaterThanByte:
                        if !inAttribute {
                            accum.append(gtEntityUTF8)
                        } else {
                            accum.append(b)
                        }
                    case TokeniserStateVars.quoteByte:
                        if inAttribute {
                            accum.append(quotEntityUTF8)
                        } else {
                            accum.append(b)
                        }
                    default:
                        if encoderKnownToBeAbleToEncode || canEncode(byte: b, encoder: encoder) {
                            accum.append(b)
                        } else {
                            appendEncoded(accum: accum, escapeMode: escapeMode, bytes: [b])
                        }
                    }
                    i += 1
                } else {
                    let len = utf8CharLength(for: b)
                    let end = i + len <= count ? i + len : count
                    if unsafe end - i == 2 && base[i] == StringUtil.utf8NBSPLead && base[i + 1] == StringUtil.utf8NBSPTrail {
                        accum.append(escapeMode == .xhtml ? xa0EntityUTF8 : nbspEntityUTF8)
                    } else if encoderKnownToBeAbleToEncode {
                        unsafe accum.write(contentsOf: base.advanced(by: i), count: end - i)
                    } else {
                        let slice = ByteSlice(storage: string.storage, start: string.start + i, end: string.start + end)
                        if canEncode(bytes: slice, encoder: encoder) {
                            accum.append(slice)
                        } else {
                            appendEncoded(accum: accum, escapeMode: escapeMode, bytes: slice)
                        }
                    }
                    i += len
                }
            }
        }
    }
    
    @inlinable
    internal static func appendEncoded(accum: StringBuilder, escapeMode: EscapeMode, bytes: ArraySlice<UInt8>) {
        if let name = escapeMode.nameForCodepoint(bytes) {
            accum.append(TokeniserStateVars.ampersandByte) // '&'
            accum.append(name)
            accum.append(UTF8Arrays.semicolon[0]) // ';'
        } else {
            var iterator = bytes.makeIterator()
            var utf8Decoder = UTF8()
            guard case .scalarValue(let scalar) = utf8Decoder.decode(&iterator) else {
                accum.append([TokeniserStateVars.ampersandByte, TokeniserStateVars.hashByte, TokeniserStateVars.lowerXByte]) // '&#x'
                for b in bytes { appendHex(Int(b), accum) }
                accum.append(UTF8Arrays.semicolon[0])
                return
            }
            accum.append([TokeniserStateVars.ampersandByte, TokeniserStateVars.hashByte, TokeniserStateVars.lowerXByte])
            appendHex(Int(scalar.value), accum)
            accum.append(UTF8Arrays.semicolon[0])
        }
    }

    @inline(__always)
    internal static func appendEncoded(accum: StringBuilder, escapeMode: EscapeMode, bytes: ByteSlice) {
        if let name = escapeMode.nameForCodepoint(bytes) {
            accum.append(TokeniserStateVars.ampersandByte) // '&'
            accum.append(name)
            accum.append(UTF8Arrays.semicolon[0]) // ';'
        } else {
            var iterator = bytes.makeIterator()
            var utf8Decoder = UTF8()
            guard case .scalarValue(let scalar) = utf8Decoder.decode(&iterator) else {
                accum.append([TokeniserStateVars.ampersandByte, TokeniserStateVars.hashByte, TokeniserStateVars.lowerXByte])
                for b in bytes { appendHex(Int(b), accum) }
                accum.append(UTF8Arrays.semicolon[0])
                return
            }
            accum.append([TokeniserStateVars.ampersandByte, TokeniserStateVars.hashByte, TokeniserStateVars.lowerXByte])
            appendHex(Int(scalar.value), accum)
            accum.append(UTF8Arrays.semicolon[0])
        }
    }

    internal static func appendEncoded(accum: StringBuilder, escapeMode: EscapeMode, bytes: [UInt8]) {
        appendEncoded(accum: accum, escapeMode: escapeMode, bytes: bytes[...])
    }

    @usableFromInline
    @inline(__always)
    static func appendHex(_ n: Int, _ accum: StringBuilder) {
        if n < 16 {
            accum.append(TokeniserStateVars.spaceByte)
            accum.append(hexDigits[n])
            return
        }
        var temp = n
        var shift = 0
        while temp > 15 {
            temp >>= 4
            shift += 4
        }
        var s = shift
        while s >= 0 {
            let nibble = (n >> s) & hexNibbleMask
            accum.append(hexDigits[nibble])
            if s == 0 { break }
            s -= 4
        }
    }

    @usableFromInline
    static let hexDigits: [UInt8] = "0123456789abcdef".utf8Array
    
    public static func unescape(_ string: [UInt8]) throws -> [UInt8] {
        return try unescape(string: string, strict: false)
    }
    
    public static func unescape(_ string: String) throws -> String {
        return try String(decoding: unescape(string: string.utf8Array, strict: false), as: UTF8.self)
    }
    
    /**
     Unescape the input string.
     - parameter string: to un-HTML-escape
     - parameter strict: if "strict" (that is, requires trailing `;` char, otherwise that's optional)
     - returns: unescaped string
     */
    public static func unescape(string: String, strict: Bool) throws -> String {
        return try String(decoding: unescape(string: string.utf8Array, strict: strict), as: UTF8.self)
    }
    
    public static func unescape(string: [UInt8], strict: Bool) throws -> [UInt8] {
        return try Parser.unescapeEntities(string, strict)
    }
    
    /*
     * Provides a fast-path for Encoder.canEncode, which drastically improves performance on Android post JellyBean.
     * After KitKat, the implementation of canEncode degrades to the point of being useless. For non ASCII or UTF,
     * performance may be bad. We can add more encoders for common character sets that are impacted by performance
     * issues on Android if required.
     *
     * Benchmarks:     *
     * OLD toHtml() impl v New (fastpath) in millis
     * Wiki: 1895, 16
     * CNN: 6378, 55
     * Alterslash: 3013, 28
     * Jsoup: 167, 2
     */
    private static func canEncode(_ c: UnicodeScalar, _ fallback: String.Encoding) -> Bool {
        // todo add more charset tests if impacted by Android's bad perf in canEncode
        let value = c.value
        switch fallback {
        case .ascii:
            return value < asciiUpperLimitByte
        case .utf8, .utf16:
            // UTF-8, UTF-16 can encode all valid sequences
            return true
        default:
            return fallback.canEncode(c)
        }
    }
    
    @inlinable
    internal static func canEncode(bytes: [UInt8], encoder: String.Encoding) -> Bool {
        switch encoder {
        case .ascii:
            // Check if all bytes are within ASCII range
            return bytes.allSatisfy { $0 < asciiUpperLimitByte }
        case .utf8:
            // UTF-8 can encode all valid sequences
            return true
        case .utf16, .unicode:
            // UTF-16 can encode all valid sequences
            return true
        default:
            // Fallback: Try creating a string and see if it succeeds
            return String(bytes: bytes, encoding: encoder) != nil
        }
    }

    @inlinable
    internal static func canEncode(bytes: ArraySlice<UInt8>, encoder: String.Encoding) -> Bool {
        switch encoder {
        case .ascii:
            // Check if all bytes are within ASCII range
            return bytes.allSatisfy { $0 < asciiUpperLimitByte }
        case .utf8:
            // UTF-8 can encode all valid sequences
            return true
        case .utf16, .unicode:
            // UTF-16 can encode all valid sequences
            return true
        default:
            // Fallback: Try creating a string and see if it succeeds
            return String(bytes: bytes, encoding: encoder) != nil
        }
    }

    @inline(__always)
    internal static func canEncode(bytes: ByteSlice, encoder: String.Encoding) -> Bool {
        switch encoder {
        case .ascii:
            for b in bytes {
                if b >= asciiUpperLimitByte { return false }
            }
            return true
        case .utf8, .utf16, .unicode:
            return true
        default:
            return unsafe bytes.withUnsafeBytes { buf in
                return unsafe String(bytes: buf, encoding: encoder) != nil
            }
        }
    }
    
    @inline(__always)
    internal static func canEncode(byte: UInt8, encoder: String.Encoding) -> Bool {
        switch encoder {
        case .ascii:
            // Check if all bytes are within ASCII range
            return byte < asciiUpperLimitByte
        case .utf8:
            // UTF-8 can encode all valid sequences
            return true
        case .utf16, .unicode:
            // UTF-16 can encode all valid sequences
            return true
        default:
            // Fallback: Try creating a string and see if it succeeds
            return String(bytes: [byte], encoding: encoder) != nil
        }
    }
    
    static let xhtml: [UInt8] = "amp=12;1\ngt=1q;3\nlt=1o;2\nquot=y;0".utf8Array
    
    static let base: [UInt8] = table(terminated: false)

    static let full: [UInt8] = table(terminated: true)

    private static func table(terminated: Bool) -> [UInt8] {
        Standard.references(terminated: terminated).flatMap { name, scalars in
            let points = scalars.map { String($0.value, radix: codepointRadix) }.joined(separator: ",")
            return "\(name)=\(points);0\n".utf8Array
        }
    }
}
