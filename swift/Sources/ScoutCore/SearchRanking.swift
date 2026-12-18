/// Swift's stable sort does not observe cancellation by itself. Periodic
/// checks let an obsolete sort leave the result actor before a newer query runs.
func sortSearchRows<T>(_ rows: inout [T],
                       checkCancellation: () throws -> Void = { try Task.checkCancellation() },
                       by precedes: (T, T) -> Bool) throws {
    try checkCancellation()
    var comparisons = 0
    try rows.sort {
        comparisons += 1
        if comparisons % 256 == 0 { try checkCancellation() }
        return precedes($0, $1)
    }
    try checkCancellation()
}

/// Rank once per row, allowing a superseded query to stop during scoring as well as sorting.
func rankSearchRows<Row, Score: Comparable>(
    _ rows: [Row],
    checkCancellation: () throws -> Void = { try Task.checkCancellation() },
    score: (Row) -> Score
) throws -> [Row] {
    try checkCancellation()
    // Sorting positions keeps large job records out of the temporary score buffer.
    var scored: [(position: Int, score: Score)] = []
    scored.reserveCapacity(rows.count)
    for position in rows.indices {
        if position > 0 && position.isMultiple(of: 32) { try checkCancellation() }
        scored.append((position, score(rows[position])))
    }
    try sortSearchRows(&scored, checkCancellation: checkCancellation) { $0.score > $1.score }
    var ranked: [Row] = []
    ranked.reserveCapacity(rows.count)
    for (offset, entry) in scored.enumerated() {
        if offset > 0 && offset.isMultiple(of: 256) { try checkCancellation() }
        ranked.append(rows[entry.position])
    }
    try checkCancellation()
    return ranked
}
