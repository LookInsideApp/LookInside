//
//  ObjectiveCClass.swift
//  LookinCore
//
//  `[object class]` for Swift code. KVO and swizzling libraries (RxCocoa's
//  `_RX_namespace_` classes among them) move an object onto a subclass they
//  create at run time and make it answer `-class` with the class it had
//  before, so `-class` is what the Server names an object by, never the isa
//  `type(of:)` and `object_getClass` see.
//

#if SHOULD_COMPILE_LOOKIN_SERVER

    import Foundation
    import ObjectiveC

    /// The class `[object class]` answers; for a class object, the class
    /// itself.
    ///
    /// `-class` is called through its implementation so the result arrives as
    /// `Class`. Never read it with `perform(_:)` and `as! AnyClass`: that cast
    /// aborts for a class the Objective-C runtime created as a subclass of a
    /// Swift class. `objc_allocateClassPair` copies the Swift superclass's
    /// metadata and marks the new metaclass as Swift as well, so the Swift
    /// runtime takes such a class object for an instance of its metaclass
    /// rather than for a class.
    public func objectiveCClass(of object: AnyObject) -> AnyClass {
        let classSelector = NSSelectorFromString("class")
        guard let receiverClass: AnyClass = object_getClass(object),
              class_respondsToSelector(receiverClass, classSelector),
              let implementation = class_getMethodImplementation(receiverClass, classSelector)
        else {
            return type(of: object)
        }
        typealias ClassGetter = @convention(c) (AnyObject, Selector) -> AnyClass?
        return unsafeBitCast(implementation, to: ClassGetter.self)(object, classSelector) ?? type(of: object)
    }

#endif
