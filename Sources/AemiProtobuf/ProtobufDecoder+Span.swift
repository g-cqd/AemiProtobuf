import AemiProtobufCore

extension ProtobufDecoder {
    /// Decodes any `Decodable` type from a borrowed `RawSpan`, dispatching automatically to the
    /// fast `WireReader` path when `T` conforms to `AemiProtoFastDecodable`.
    public func decode<T: Decodable>(_ type: T.Type, from span: RawSpan) throws -> T {
        if let fast = type as? any AemiProtoFastDecodable.Type {
            return try decodeFastExistential(fast, from: span, as: type)
        }
        return try decode(type, fromBytes: span.withUnsafeBytes { Array($0) })
    }

    /// Decodes a fast-path message directly from a borrowed `RawSpan` without copying input bytes.
    public func decodeFast<T: AemiProtoFastDecodable>(_ type: T.Type, from span: RawSpan) throws -> T {
        let outcome: Result<T, WireError> = Result { () throws(WireError) -> T in
            try WireReader.withReader(over: span, limits: limits) { reader throws(WireError) in
                let message = try T.__aepbDecode(from: &reader)
                if let missingPath = message.__aepbMissingRequired() {
                    throw WireError.missingRequired(missingPath)
                }
                return message
            }
        }
        switch outcome {
            case .success(let message): return message
            case .failure(let wireError): throw ProtobufDecodingError.underlying(wireError)
        }
    }

    private func decodeFastExistential<T>(
        _ fast: any AemiProtoFastDecodable.Type,
        from span: RawSpan,
        as expected: T.Type
    ) throws -> T {
        let value: Any = try decodeFast(fast, from: span)
        guard let typed = value as? T else {
            throw ProtobufDecodingError.unsupported("\(expected) does not match its fast-path type")
        }
        return typed
    }
}
