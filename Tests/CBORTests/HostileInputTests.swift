// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

import Bytes
import Testing
import CBOR

/// RFC-0055: hostile input throws instead of crashing.
@Suite("Hostile input")
struct HostileInputTests {
    /// `depth` nested one-element arrays around `0`.
    static func arrays(_ depth: Int) -> Bytes {
        Bytes(ContiguousArray(repeating: 0x81, count: depth) + [0x00])
    }

    @Test("the default limit is 128 levels")
    func defaultLimit() throws(CBORError) {
        _ = try CBOR.decode(Self.arrays(CBOR.defaultMaxDepth))
        #expect(throws: CBORError.nestingTooDeep(offset: 128)) { try CBOR.decode(Self.arrays(129)) }
    }

    @Test("a million levels throw instead of overflowing the stack")
    func hostileDepth() {
        #expect(throws: CBORError.nestingTooDeep(offset: 128)) { try CBOR.decode(Self.arrays(1_000_000)) }
        // Maps (0xA1, key 0) and tags (0xC1) count too.
        let maps = Bytes(Array(repeating: [0xA1, 0x00] as [UInt8], count: 500_000).flatMap { $0 } + [0x00])
        #expect(throws: CBORError.nestingTooDeep(offset: 256)) { try CBOR.decode(maps) }
        let tags = Bytes(ContiguousArray(repeating: 0xC1, count: 1_000_000) + [0x00])
        #expect(throws: CBORError.nestingTooDeep(offset: 128)) { try CBOR.decode(tags) }
    }

    @Test("maxDepth is configurable; 0 allows scalars only")
    func custom() throws(CBORError) {
        #expect(try CBOR.decode(Bytes([0x01]), maxDepth: 0) == .uint(1))
        #expect(throws: CBORError.nestingTooDeep(offset: 0)) { try CBOR.decode(Bytes([0x80]), maxDepth: 0) }
        _ = try CBOR.decode(Self.arrays(3), maxDepth: 3)
    }

    @Test("depth is released when a container closes")
    func siblings() throws(CBORError) {
        // [[0], [0], ... 1000 times] at maxDepth 2.
        var wire: [UInt8] = [0x99, 0x03, 0xE8]
        for _ in 0..<1000 { wire += [0x81, 0x00] }
        guard case .array(let items) = try CBOR.decode(Bytes(wire), maxDepth: 2) else {
            Issue.record("expected an array"); return
        }
        #expect(items.count == 1000)
    }

    @Test("declared counts and lengths beyond the input throw before allocating", arguments: [
        [0x9B, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF],  // array, 2^64-1 items
        [0x9B, 0x7F, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF],  // array, Int.max items
        [0x9A, 0x7F, 0xFF, 0xFF, 0xFF],                          // array, 2^31-1 items
        [0xBA, 0x7F, 0xFF, 0xFF, 0xFF],                          // map, 2^31-1 entries
        [0x5B, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF],  // byte string, 2^64-1 bytes
        [0x7A, 0x7F, 0xFF, 0xFF, 0xFF],                          // text string, 2^31-1 bytes
        [0x82, 0x00],                                            // array of 2, one present
        [0xA1, 0x00],                                            // map of 1, value missing
    ] as [[UInt8]])
    func oversizedCounts(wire: [UInt8]) {
        #expect {
            try CBOR.decode(Bytes(wire))
        } throws: { error in
            guard let error = error as? CBORError, case .truncated = error else { return false }
            return true
        }
    }
}
