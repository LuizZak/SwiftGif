/// Represents an internal color table color value as an ARGB color value.
public struct Color: Hashable, Sendable, BitwiseCopyable {
    public static let transparentBlack: Color = Color(hex: 0x00000000)
    public static let black: Color = Color(hex: 0xFF000000)

    public var alpha: UInt8
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    /// Returns the value of this color as a 32-bit integer ARGB color value.
    public var asARGB: UInt32 {
        (UInt32(alpha) << 24) | (UInt32(red) << 16) | (UInt32(green) << 8) | UInt32(blue)
    }

    /// Returns the value of this color as a 32-bit integer BGRA color value.
    public var asBGRA: UInt32 {
        (UInt32(blue) << 24) | (UInt32(green) << 16) | (UInt32(red) << 8) | UInt32(alpha)
    }

    public init(hex: UInt32) {
        blue = UInt8(truncatingIfNeeded: hex)
        green = UInt8(truncatingIfNeeded: hex >> 8)
        red = UInt8(truncatingIfNeeded: hex >> 16)
        alpha = UInt8(truncatingIfNeeded: hex >> 24)
    }
}
