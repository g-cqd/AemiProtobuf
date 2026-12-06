import AemiProtobufCore

extension ProtobufEncoder {
    /// Encodes `value` and hands its serialized wire bytes to `body` as a borrowed `RawSpan`.
    public func encode<T: Encodable, R>(_ value: T, into body: (RawSpan) throws -> R) throws -> R {
        try withRawSpan(try encodeToBytes(value), body)
    }

    /// Encodes a fast-path-only message and hands its serialized wire bytes to `body` as a `RawSpan`.
    public func encodeFast<T: AemiProtoFastEncodable, R>(_ value: T, into body: (RawSpan) throws -> R) throws -> R {
        try withRawSpan(try encodeToBytes(value), body)
    }

    private func withRawSpan<R>(_ bytes: [UInt8], _ body: (RawSpan) throws -> R) throws -> R {
        try bytes.withUnsafeBytes { raw in
            try body(RawSpan(_unsafeBytes: raw))
        }
    }
}
