import AemiProtobuf
import AemiProtobufCore
import Testing

@ProtoMessage(unknownFields: .discard)
private struct SpanPacket: Codable, Equatable {
    @ProtoField(1) var id: Int64 = 0
    @ProtoField(2) var label: String = ""
    @ProtoField(3) var values: [Int32] = []
}

@Suite("AemiProtobuf RawSpan zero-copy coding")
struct RawSpanCodingTests {
    @Test func `encode and decode fast-path message via RawSpan without intermediate Data`() throws {
        let original = SpanPacket(id: 99, label: "span-wire", values: [1, -2, 300])
        let encoder = ProtobufEncoder()
        let decoder = ProtobufDecoder()

        let decoded = try encoder.encode(original) { (span: RawSpan) throws -> SpanPacket in
            #expect(span.byteCount > 0)
            return try decoder.decode(SpanPacket.self, from: span)
        }
        #expect(decoded == original)
    }

    @Test func `WireReader withReader borrows RawSpan directly and rejects truncated wire`() throws {
        let original = SpanPacket(id: 7, label: "ok", values: [42])
        let bytes = try ProtobufEncoder().encodeToBytes(original)
        let firstField: FieldNumber? = try bytes.withUnsafeBytes { raw in
            try WireReader.withReader(over: RawSpan(_unsafeBytes: raw)) { reader throws(WireError) in
                try reader.nextTag()?.fieldNumber
            }
        }
        #expect(firstField == 1)

        // Truncated varint inside RawSpan fails closed with WireError
        let truncated: [UInt8] = [0x08, 0x80]
        _ = truncated.withUnsafeBytes { raw in
            #expect(throws: WireError.self) {
                try WireReader.withReader(over: RawSpan(_unsafeBytes: raw)) { reader throws(WireError) in
                    _ = try reader.nextTag()
                    _ = try reader.readVarint()
                }
            }
        }
    }

    @Test func `generic Codable decode and encode via RawSpan round-trip`() throws {
        struct Plain: Codable, Equatable {
            enum CodingKeys: Int, CodingKey {
                case count = 1
                case name = 2
            }
            var count: Int32
            var name: String
        }
        let sample = Plain(count: 12, name: "plain")
        let encoder = ProtobufEncoder()
        let decoder = ProtobufDecoder()
        let roundTripped = try encoder.encode(sample) { (span: RawSpan) throws -> Plain in
            try decoder.decode(Plain.self, from: span)
        }
        #expect(roundTripped == sample)
    }
}
