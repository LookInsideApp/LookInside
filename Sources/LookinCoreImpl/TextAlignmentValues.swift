//
//  TextAlignmentValues.swift
//  LookinCore
//
//  NSTextAlignment gives center and right different values on different
//  ABIs: right 1 and center 2 on Intel Macs (x86_64 Mac Catalyst included),
//  center 1 and right 2 everywhere else, Apple silicon Macs included
//  (`TARGET_ABI_USES_IOS_VALUES` in the SDK's NSText.h). The Host names an
//  alignment through one of two fixed enum tables: "NSTextAlignment" lists
//  center 1 and right 2, "NSTextAlignment_AppKit" right 1 and center 2. A
//  value from a process whose ABI does not match the table an attribute
//  names gets center and right swapped: on the Server when it reads or sets
//  one, on the Host when it imports one from an Xcode capture.
//

#if SHOULD_COMPILE_LOOKIN_SERVER

    import Foundation
    #if canImport(UIKit)
        import UIKit
    #elseif os(macOS)
        import AppKit
    #endif

    public enum TextAlignmentValues {
        /// The value this process's NSTextAlignment gives center.
        public static let processCenterValue = NSTextAlignment.center.rawValue

        /// The value an enum table gives center, for the two tables that list
        /// NSTextAlignment; nil for any other table.
        public static func centerValue(inEnumList enumListName: String?) -> Int? {
            switch enumListName {
            case "NSTextAlignment": 1
            case "NSTextAlignment_AppKit": 2
            default: nil
            }
        }

        /// `value` with center and right swapped when `enumListName` is an
        /// NSTextAlignment table whose center differs from
        /// `processCenterValue`, the center of the process the value comes
        /// from or goes to. The swap undoes itself, so the same call turns a
        /// process's value into the table's and the table's into a process's.
        public static func converting(_ value: Int, enumListName: String?, processCenterValue: Int = processCenterValue) -> Int {
            guard let tableCenterValue = centerValue(inEnumList: enumListName), tableCenterValue != processCenterValue else {
                return value
            }
            switch value {
            case 1: return 2
            case 2: return 1
            default: return value
            }
        }
    }

#endif /* SHOULD_COMPILE_LOOKIN_SERVER */
