struct SpeakerLine<Link: Equatable> {
    enum Step: Equatable {
        case connect
        case end(Link)
    }

    var connectedLink: Link? { nil }

    mutating func open(_ link: Link, isOver: Bool) -> Bool { false }
    mutating func close(_ link: Link) -> Bool { false }
    mutating func connected() -> Link? { nil }
    mutating func goodbye() -> Step? { nil }
    mutating func cut() -> Link? { nil }
}
