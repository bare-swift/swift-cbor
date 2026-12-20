// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

import Bytes

/// Sendable, Foundation-free CBOR encoder + decoder per
/// [RFC 8949](https://www.rfc-editor.org/rfc/rfc8949.html).
///
/// `CBOR.encode(_:)` round-trips a ``CBORValue`` to `Bytes`;
/// `CBOR.decode(_:)` parses `Bytes` back into a ``CBORValue``.
///
/// Negative-integer fidelity is preserved by storing the wire-form
/// magnitude in ``CBORValue/negative(_:)`` (the actual integer is
/// `-1 - storedValue`); CBOR can express negative integers down to
/// `-2^64`, exceeding `Int64.min`.
public enum CBOR: Sendable {
    /// Encode a ``CBORValue`` to its CBOR wire form.
    public static func encode(_ value: CBORValue) -> Bytes {
        var out = Bytes(reservingCapacity: 32)
        Encoder.encode(value, into: &out)
        return out
    }

    /// The nesting limit that ``decode(_:)`` applies: 128 levels of arrays,
    /// maps and tags (RFC-0055).
    public static let defaultMaxDepth = 128

    /// Decode CBOR-encoded `Bytes` into a ``CBORValue``, allowing at most
    /// ``defaultMaxDepth`` levels of nested arrays, maps and tags.
    ///
    /// Deeper input throws ``CBORError/nestingTooDeep(offset:)`` instead of
    /// exhausting the stack, and a length or count larger than the remaining
    /// input throws ``CBORError/truncated(needed:available:)`` before anything
    /// is allocated.
    public static func decode(_ bytes: Bytes) throws(CBORError) -> CBORValue {
        try decode(bytes, maxDepth: defaultMaxDepth)
    }

    /// Decode CBOR-encoded `Bytes` into a ``CBORValue``, allowing at most
    /// `maxDepth` levels of nested arrays, maps and tags.
    ///
    /// The decoder recurses once per level, so keep `maxDepth` well within the
    /// thread's stack; a few thousand is safe on default stacks.
    public static func decode(_ bytes: Bytes, maxDepth: Int) throws(CBORError) -> CBORValue {
        var cursor = 0
        let value = try Decoder.decode(bytes, cursor: &cursor, depth: 0, maxDepth: maxDepth)
        if cursor != bytes.count {
            throw .trailingBytes(consumed: cursor, total: bytes.count)
        }
        return value
    }
}
