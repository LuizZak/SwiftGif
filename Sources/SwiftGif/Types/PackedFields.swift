struct PackedFields {
    let bits: UInt8

    init<Integer: BinaryInteger>(data: Integer) {
        bits = UInt8(truncatingIfNeeded: data)
    }

    func getBit(at index: Int) -> Bool {
        (bits >> (7 - index)) & 1 == 1
    }

    func getBits(index: Int, length: Int) -> Int {
        if length == 0 {
            return 0
        }

        // example: index: 3 length: 2
        // 0b0000_0001 << 2
        // 0b0000_0100 - 1
        // 0b0000_0011
        // (bits)      & ((shift_mask) << (8 - index - length))
        // 0b1111_1111 & (0b0000_0011  << (8 - 3 - 2))
        // 0b1111_1111 &  0b0011_0000
        // 0b0011_0000 >> (8 - 3 - 2)
        // 0b0000_0011 - result
        let shift = 8 - index - length
        let mask: UInt8 = (1 &<< length) &- 1
        let masked = bits & (mask << shift)

        return Int(masked >> shift)
    }
}
