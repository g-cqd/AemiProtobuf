internal import AemiKernels

extension ProtoMessageView {
    /// Every `uint32` varint of a repeated field, packed runs and single occurrences alike, in order, each truncated to
    /// its low 32 bits as ``uint32(_:)`` reads one. A packed run of 16 bytes or more is decoded at once by
    /// `AemiKernels.decodeVarintsUInt32` (Masked VByte, NEON or SSE2); a run the kernel stops short in (a varint over five
    /// bytes, or a malformed one) is read again by the checked reader, which decides.
    /// - Throws: ``WireError/malformedVarint(at:)`` or ``WireError/truncated(at:)`` for a packed run that is not varints.
    public func uint32Varints(_ field: FieldNumber) throws(WireError) -> [UInt32] {
        var values: [UInt32] = []
        try eachVarintEntry(
            field,
            single: { values.append(UInt32(truncatingIfNeeded: $0)) },
            packed: { (payload) throws(WireError) in
                if payload.count >= 16, let decoded = decodedUInt32Run(payload) {
                    // The usual message holds one packed run: it becomes the result without a copy.
                    if values.isEmpty { values = decoded } else { values.append(contentsOf: decoded) }
                } else {
                    try appendPackedVarints(payload, to: &values) { UInt32(truncatingIfNeeded: $0) }
                }
            }
        )
        return values
    }

    /// The packed run at `payload` decoded by the kernel, or nil when it stops before the run's end.
    private func decodedUInt32Run(_ payload: Range<Int>) -> [UInt32]? {
        var complete = false
        // Each varint takes a byte at least, so `payload.count` values hold the run.
        let decoded = unsafe [UInt32](unsafeUninitializedCapacity: payload.count) { buffer, initialized in
            initialized = 0
            bytes.withUnsafeBufferPointer { source in
                guard let base = source.baseAddress, let out = buffer.baseAddress else { return }
                // SAFETY: indexing checked that `payload` lies in `bytes`; the kernel writes at most `buffer.count`
                // values, and only the `initialized` first are kept (UInt32 needs no deinitialization).
                guard
                    let run = unsafe AemiKernels.decodeVarintsUInt32(
                        source: base + payload.lowerBound,
                        count: payload.count,
                        into: out,
                        capacity: buffer.count
                    ),
                    run.consumed == payload.count
                else { return }
                initialized = run.decoded
                complete = true
            }
        }
        return complete ? decoded : nil
    }

    /// Calls `single` with the value of each varint occurrence of `field` and `packed` with each length-delimited
    /// payload's range, in order; other wire types are passed over.
    func eachVarintEntry(
        _ field: FieldNumber,
        single: (UInt64) -> Void,
        packed: (Range<Int>) throws(WireError) -> Void
    ) throws(WireError) {
        for entry in entries where entry.number == field.rawValue {
            switch entry.wireType {
                case .varint: single(entry.value)
                case .lengthDelimited: try packed(entry.payload)
                default: continue
            }
        }
    }

    /// Appends each varint of the packed run at `payload` to `values`, as `convert` makes it.
    func appendPackedVarints<Value>(
        _ payload: Range<Int>,
        to values: inout [Value],
        _ convert: (UInt64) -> Value
    ) throws(WireError) {
        try WireReader.withReader(over: bytes, in: payload, depth: depth, limits: limits) { (run) throws(WireError) in
            while !run.isAtEnd { values.append(convert(try run.readVarint())) }
        }
    }
}
