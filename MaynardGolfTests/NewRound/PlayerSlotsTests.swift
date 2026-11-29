import Foundation
import Testing
@testable import MaynardGolf

/// Pure slot transitions and refused operations (NR-PLY/TEE/TM, #325).
struct PlayerSlotsTests {
    @Test(arguments: [0, 1, 2, 3, 4])
    func conversionsPreserveOrderAndTees(count: Int) {
        let ids = (0..<count).map { _ in UUID() }
        var slots = PlayerSlots()
        for (index, id) in ids.enumerated() { #expect({ slots.add(id, tee: .blue, to: .slot(index)) }()) }
        #expect(slots.canStart == (count > 0))
        slots.setFormat(.match)
        #expect(slots.players.map(\.id) == ids)
        #expect(slots.players.map(\.side) == (0..<count).map { $0 < (count + 1) / 2 ? 0 : 1 })
        #expect(slots.canStart == (count > 1))
        #expect(slots.showsTeamFormat == (count > 2))
        slots.setFormat(.match)
        slots.setFormat(.stroke)
        #expect(slots.players.map(\.id) == ids && slots.players.allSatisfy { $0.tee == .blue && $0.side == nil })
    }

    @Test func positionsMembershipAndDefaults() {
        let id = UUID(), other = UUID()
        var slots = PlayerSlots(marqueeID: id, tee: .red)
        #expect(slots.positions.count == 4 && slots.positions[0]?.id == id)
        #expect(slots.nextDestination == .slot(1))
        #expect({ !slots.add(id, tee: .white, to: .slot(1)) }())
        #expect({ !slots.add(other, tee: .white, to: .slot(0)) }())
        #expect({ !slots.add(other, tee: .white, to: .slot(9)) }())
        #expect({ !slots.add(other, tee: .white, to: .side(0)) }())
        #expect({ slots.add(other, tee: .yellow, to: .slot(3)) }())
        slots.setTee(.blue, for: id)
        slots.setTee(.blue, for: UUID())
        #expect(slots.positions[0]?.tee == .blue)
        slots.remove(id)
        #expect(slots.positions[0] == nil && slots.positions[3]?.id == other)
        #expect({ slots.move(other, to: 0) }())
        #expect(slots.positions[0]?.id == other)
    }

    @Test func sideLimitsAndReorder() {
        let ids = (0..<5).map { _ in UUID() }
        var slots = PlayerSlots(format: .match, marqueeID: ids[0])
        #expect(slots.nextDestination == .side(1))
        #expect({ !slots.add(ids[1], tee: .blue, to: .side(2)) }())
        #expect({ !slots.add(ids[1], tee: .blue, to: .slot(1)) }())
        #expect({ slots.add(ids[1], tee: .blue, to: .side(0)) }())
        #expect({ slots.add(ids[2], tee: .red, to: .side(0)) }())
        #expect({ !slots.add(ids[3], tee: .white, to: .side(0)) }())
        #expect({ slots.add(ids[3], tee: .white, to: .side(1)) }())
        #expect(slots.nextDestination == nil)
        #expect({ !slots.add(ids[4], tee: .white, to: .side(1)) }())
        let full = slots
        #expect({ !slots.move(ids[3], to: 0, side: 0) && slots == full }())
        #expect({ !slots.move(ids[0], to: 0, side: 3) }())
        #expect({ !slots.move(ids[0], to: 0) }())
        #expect({ !slots.move(UUID(), to: 0, side: 0) }())
        #expect({ !slots.move(ids[0], to: -1, side: 0) }())
        #expect({ !slots.move(ids[0], to: 9, side: 0) }())
        #expect({ slots.move(ids[0], to: 1, side: 1) }())
        #expect(slots.players.map(\.id) == [ids[1], ids[2], ids[3], ids[0]])
        #expect({ slots.move(ids[0], to: 0, side: 1) }())
        #expect({ slots.move(ids[2], to: 2, side: 1) }())
        #expect({ slots.move(ids[0], to: 1, side: 0) }())
        #expect({ slots.move(ids[0], to: 1, side: 1) }())
        let threeToOne = slots
        #expect({ !slots.move(ids[1], to: 0, side: 1) && slots == threeToOne }())
        slots.remove(ids[0])
        #expect(slots.players.count == 3)
        slots.setFormat(.stroke)
        #expect({ !slots.move(ids[1], to: 0, side: 0) }())
        #expect({ slots.move(ids[1], to: 2) }())
    }
    @Test(arguments: [false, true])
    func rowDropsReachBothEdgesAndAppend(match: Bool) {
        let ids = (0..<4).map { _ in UUID() }
        var slots = PlayerSlots()
        for (index, id) in ids.enumerated() { _ = slots.add(id, tee: .blue, to: .slot(index)) }
        if match { slots.setFormat(.match); _ = slots.move(ids[1], to: 0, side: 1) }
        let side: Int? = match ? 1 : nil
        let first = match ? ids[1] : ids[0]
        #expect({ slots.drop(first, on: ids[3], after: true, side: side) }())
        #expect(slots.players.last?.id == first)
        #expect({ slots.drop(first, on: ids[2], after: false, side: side) }())
        let order = slots.players.filter { $0.side == side }.map(\.id)
        #expect(order.firstIndex(of: first)! < order.firstIndex(of: ids[2])!)
        #expect({ slots.drop(first, side: side) }())
        #expect(slots.players.last?.id == first && slots.players.allSatisfy { $0.tee == .blue })
        let before = slots
        #expect({ !slots.drop(first, on: first, after: true, side: side) && slots == before }())
        #expect({ !slots.drop(first, on: UUID(), side: side) && slots == before }())
        if match {
            #expect({ !slots.drop(ids[0], side: 1) && slots == before }())
        }
        slots.remove(ids[2])
        #expect({ slots.drop(ids[3], side: side) }())
        #expect(slots.players.last?.id == ids[3])
    }

}
