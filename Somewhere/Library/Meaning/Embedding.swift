import Accelerate
import Foundation

/// What some words mean or how a picture looks, as numbers. Two saves alike have numbers alike.
struct Embedding: Equatable, Sendable {
    /// Of length one, so comparing two takes a single multiplication of each pair.
    let values: [Float]

    /// `nil` when there is nothing in it to compare.
    init?(_ values: [Float]) {
        let length = vDSP.sumOfSquares(values).squareRoot()
        guard length.isFinite, length > 0 else { return nil }
        self.values = vDSP.divide(values, length)
    }

    /// As the index keeps it.
    init?(data: Data?) {
        guard let data else { return nil }
        self.init([Float](unsafeUninitializedCapacity: data.count / MemoryLayout<Float>.size) { buffer, count in
            count = data.copyBytes(to: buffer) / MemoryLayout<Float>.size
        })
    }

    var data: Data { values.withUnsafeBytes { Data($0) } }

    /// 1 for the same, and around 0 for nothing in common.
    func closeness(to other: Embedding) -> Double {
        guard values.count == other.values.count else { return 0 }
        return Double(vDSP.dot(values, other.values))
    }
}
