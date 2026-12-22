import Foundation
import BokrdExtensionAPI

public struct DexMethodInvocation: Sendable {
    public let className: String
    public let methodName: String
    public let descriptor: String
    public let args: [DexValue]

    public init(className: String, methodName: String, descriptor: String, args: [DexValue]) {
        self.className = className
        self.methodName = methodName
        self.descriptor = descriptor
        self.args = args
    }
}

/// Implemented by `BokrdAndroidShims` to supply native Swift backs for Android/Java/OkHttp/Jsoup/Tachiyomi classes.
public protocol NativeClassBridge: AnyObject, Sendable {
    func handlesClass(_ descriptor: String) -> Bool
    func construct(className: String, descriptor: String, args: [DexValue], interpreter: DexInterpreter) throws -> DexObject
    func invokeStatic(className: String, methodName: String, descriptor: String, args: [DexValue], interpreter: DexInterpreter) throws -> DexValue
    func invokeVirtual(target: DexObject, methodName: String, descriptor: String, args: [DexValue], interpreter: DexInterpreter) throws -> DexValue
    func getStaticField(className: String, fieldName: String, descriptor: String) throws -> DexValue?
}

public extension NativeClassBridge {
    func getStaticField(className: String, fieldName: String, descriptor: String) throws -> DexValue? {
        nil
    }
}
