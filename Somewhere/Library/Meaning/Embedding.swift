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

/// What the index knows of every save, by the save's id.
struct SaveEmbeddings: Sendable {
    /// What each is about.
    var subjects: [UUID: Embedding] = [:]
    /// How each picture looks.
    var looks: [UUID: Embedding] = [:]

    /// How close every save is to one of them.
    func likeness(to id: UUID) -> [UUID: Likeness] {
        var likeness = subjects[id].map { subject in subjects.mapValues { Likeness(subject: subject.closeness(to: $0)) } } ?? [:]
        if let look = looks[id] {
            for (id, other) in looks { likeness[id, default: Likeness()].look = look.closeness(to: other) }
        }
        return likeness
    }
}

/// Every part of every save, side by side so that all can be compared at once.
struct SavedParts: Sendable {
    private var values: [Float] = []
    private var size = 0
    /// Each save and how many parts it has, in the same order.
    private var saves: [(id: UUID, count: Int)] = []

    /// The parts of one save come one after another.
    mutating func append(_ part: Embedding, of id: UUID) {
        if size == 0 { size = part.values.count }
        guard part.values.count == size else { return }
        values += part.values
        if saves.last?.id == id { saves[saves.count - 1].count += 1 } else { saves.append((id, 1)) }
    }

    /// How close the closest part of each save is.
    func closeness(to other: Embedding) -> [UUID: Double] {
        guard size > 0, other.values.count == size else { return [:] }
        let count = values.count / size
        var all = [Float](repeating: 0, count: count)
        vDSP_mmul(values, 1, other.values, 1, &all, 1, vDSP_Length(count), 1, vDSP_Length(size))
        var closeness: [UUID: Double] = [:]
        closeness.reserveCapacity(saves.count)
        var start = 0
        for save in saves {
            closeness[save.id] = Double(vDSP.maximum(all[start..<start + save.count]))
            start += save.count
        }
        return closeness
    }
}
