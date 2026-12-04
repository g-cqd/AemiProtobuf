import AemiProtobufCore
#if canImport(FoundationEssentials)
    import FoundationEssentials
#else
    import Foundation
#endif
/// caller's `userInfo`.
struct _ProtobufDecodeContext {
    let bytes: [UInt8]
    let limits: WireLimits
    let userInfo: [CodingUserInfoKey: Any]
}
