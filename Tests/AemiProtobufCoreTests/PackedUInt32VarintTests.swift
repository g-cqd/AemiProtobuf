import Testing

@testable import AemiProtobufCore

/// `uint32Varints` against its oracle, `varints` truncated to 32 bits: the kernel's runs (16 bytes and more), the
/// checked reader's (shorter runs, varints over five bytes, malformed runs) and single occurrences between them.
@Suite struct PackedUInt32VarintTests {
    private static func packed(_ values: [UInt64]) -> [UInt8] {
        var run = WireWriter()
        for value in values { run.appendVarint(value) }
        return run.bytes
    }

    private static func message(_ parts: [(packed: Bool, values: [UInt64])]) -> [UInt8] {
        var writer = WireWriter()
        for part in parts {
            if part.packed {
                writer.appendTag(4, .lengthDelimited)
                writer.appendBytes(packed(part.values))
            } else {
                for value in part.values {
                    writer.appendTag(4, .varint)
                    writer.appendVarint(value)
                }
            }
            writer.appendTag(5, .varint)  // another field between, which is passed over
            writer.appendVarint(9)
        }
        return writer.bytes
    }

    private static func check(_ parts: [(packed: Bool, values: [UInt64])]) throws {
        let view = try ProtoMessageView(message(parts))
        let expected = parts.flatMap(\.values).map { UInt32(truncatingIfNeeded: $0) }
        #expect(try view.uint32Varints(4) == expected)
        #expect(try view.varints(4).map { UInt32(truncatingIfNeeded: $0) } == expected)
    }

    @Test func `a long run of one-byte varints, a run of every width to five bytes, and a short run`() throws {
        try Self.check([(true, (0 ..< 64).map { UInt64($0) })])
        let widths: [UInt64] = [
            0, 127, 128, 16_383, 16_384, 2_097_151, 2_097_152, 268_435_455, 268_435_456, 4_294_967_295
        ]
        try Self.check([(true, widths + widths)])
        try Self.check([(true, [1, 2, 300])])
    }

    @Test func `values over 32 bits keep their low bits, whether five bytes or ten`() throws {
        // 2^35 - 1 takes five bytes with bits over 32; -1 as an int32 takes ten.
        let wide: [UInt64] = [34_359_738_367, UInt64(bitPattern: -1), 5] + Array(repeating: 1, count: 20)
        try Self.check([(true, wide)])
    }

    @Test func `packed runs and single occurrences mix, in order`() throws {
        try Self.check([
            (false, [7]),
            (true, (0 ..< 40).map { UInt64($0 * 1_000) }),
            (false, [8, 4_294_967_296]),
            (true, (0 ..< 20).map { UInt64($0) })
        ])
    }

    @Test func `random runs agree with the checked reader`() throws {
        var seed: UInt64 = 0x2545_F491_4F6C_DD1D
        for _ in 0 ..< 200 {
            var parts: [(packed: Bool, values: [UInt64])] = []
            for _ in 0 ..< 3 {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                let count = Int(seed >> 58)
                var values: [UInt64] = []
                for _ in 0 ..< count {
                    seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                    // A width from 1 to 64 bits, so every varint length appears.
                    values.append(seed >> (seed & 63))
                }
                parts.append((seed & 1 == 0, values))
            }
            try Self.check(parts)
        }
    }

    @Test func `a long packed run cut inside its last varint is a wire error`() throws {
        var run = Self.packed(Array(repeating: 1, count: 20))
        run.append(0x80)  // a continuation with nothing after it
        var writer = WireWriter()
        writer.appendTag(4, .lengthDelimited)
        writer.appendBytes(run)
        let view = try ProtoMessageView(writer.bytes)
        #expect(throws: WireError.self) { try view.uint32Varints(4) }
        #expect(throws: WireError.self) { try view.varints(4) }
    }
}
