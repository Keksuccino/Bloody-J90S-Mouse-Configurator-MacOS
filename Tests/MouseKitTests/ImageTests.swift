import Testing
@testable import MouseKit

@Suite struct ImageTests {
    @Test func checksumsCoverWordsFromIndexFour() {
        var words: [UInt16] = [9, 9, 9, 9, 1, 2, 0xFFFF]
        FlashBlock.seal(&words)
        #expect(words[0] == 0xFFFF && words[1] == 0xFFFF)
        #expect(words[2] == 2)                               // 1 + 2 + 0xFFFF wraps to 2
        #expect(words[3] == UInt16(truncatingIfNeeded: 4 + 10 + 6 * 0xFFFF))
    }

    @Test func everyButtonHasItsOwnSlot() {
        let slots = MouseControl.allCases.map(\.slot)
        #expect(Set(slots).count == slots.count)
        #expect(slots.allSatisfy { (0..<24).contains($0) })
    }

    @Test func headerRootsPointAtTheirTables() {
        let image = ImageBuilder.build(MouseConfiguration())
        let root = { (index: Int) in Int(image[index]) }
        #expect(image.count < 0x1600)
        // Root lists hold the start of the per-profile table.
        let mouseTable = Int(image[root(ImageBuilder.Header.rootMouse)])
        #expect(image[mouseTable] == 0x2501 && image[mouseTable + 1] == 0x2401)   // left press / release
        let wheelTable = Int(image[root(ImageBuilder.Header.rootWheel)])
        #expect(image[wheelTable] == 0x262C && image[wheelTable + 1] == 0x262B)   // down, up
        #expect(image[root(ImageBuilder.Header.rootShoot)] == 0x262E)
        #expect(image[ImageBuilder.Header.reserved] == 0xFFFF)
        let list = root(ImageBuilder.Header.lightingList)
        #expect(image.count == list + 10)
        #expect(image[Int(image[list])] == 0x0000)                                  // rainbow = algorithm format 0
    }

    @Test func multiWordProgramsLiveInTheCodeAreaAndAreShared() {
        var configuration = MouseConfiguration()
        configuration.buttons[.button1] = .key(usage: 0x06, modifiers: .command)        // ⌘C
        configuration.buttons[.button3] = .key(usage: 0x06, modifiers: .command)
        let image = ImageBuilder.build(configuration)
        let table = Int(image[Int(image[ImageBuilder.Header.rootMouse])])
        let press = image[table + MouseControl.button1.slot * 2]
        #expect(press & 0xF000 == 0xC000)
        #expect(image[table + MouseControl.button3.slot * 2] == press)
        let start = Int(press & 0x0FFF)
        #expect(Array(image[start..<start + 3]) == [0x2308, 0x2106, 0x262F])
    }

    @Test func singleKeysAreInline() {
        let programs = ButtonAction.key(usage: 0x04, modifiers: []).programs(combined: false)
        #expect(programs.press == [0x2104] && programs.release == [0x2004])
        let modifierOnly = ButtonAction.key(usage: 0xE1, modifiers: []).programs(combined: false)
        #expect(modifierOnly.press == [0x2302] && modifierOnly.release == [0x2202])
    }

    @Test func wheelDirectionsFoldReleaseIntoPress() {
        let programs = ButtonAction.key(usage: 0x04, modifiers: .shift).programs(combined: true)
        #expect(programs.press == [0x2302, 0x2104, 0x2810, 0x2004, 0x2202, 0x262F, 0x262F])
        #expect(programs.release.isEmpty)
    }

    @Test func panelLightingFrame() {
        let words = LightingEffect.solid(LightColor(red: 0x11, green: 0x22, blue: 0x33)).words()
        #expect(words.count == 33)
        #expect(Array(words[0..<6]) == [1, 0, 3, 0x400, 0x2211, 0x1133])          // R,G,B,R packed little-endian
        #expect(Array(words[31...]) == [4, 0])
    }

    @Test(arguments: 1...5) func breathingIsAFrameAnimationOfOneCycle(speed: Int) {
        let words = LightingEffect.breathing(LightColor(red: 40, green: 90, blue: 255), speed: speed).words()
        #expect(Array(words[0..<2]) == [1, 0] && Array(words.suffix(2)) == [4, 0])
        let body = words.dropFirst(2).dropLast(2)
        #expect(body.count % 29 == 0)
        let frames = stride(from: body.startIndex, to: body.endIndex, by: 29).map { Array(body[$0..<($0 + 29)]) }
        #expect(frames.allSatisfy { $0[0] == 3 })
        #expect(frames.map { Int($0[1]) }.reduce(0, +) == Int(LightingEffect.breathingCycle(speed: speed) * 1000))
        #expect(frames.first?[2] == 0)                                           // starts dark
    }

    @Test func breathingProgramIsSharedByAllSlots() {
        var configuration = MouseConfiguration()
        configuration.lighting = .breathing(LightColor(red: 255, green: 0, blue: 0), speed: 5)
        let image = ImageBuilder.build(configuration)
        let list = Int(image[ImageBuilder.Header.lightingList])
        let starts = (0..<5).map { image[list + 2 * $0] }
        #expect(Set(starts).count == 1)
        #expect(image.count < 0x1600)
    }
}

@Suite struct SensorTests {
    @Test func registersFollowTheSensor3326Formula() {
        #expect(SensorSettings.registers(cpi: 800) == (0x40, 0x40, 18))
        #expect(SensorSettings.registers(cpi: 5000) == (0x40, 0x40, 115))
        #expect(SensorSettings.registers(cpi: 8000) == (102, 102, 115))
    }

    @Test func blockLayout() {
        let block = SensorSettings(levels: [400, 1600], activeLevel: 1, reportRate: 2000).block()
        #expect(block.count == 128)
        #expect(block[4] == 1 && block[5] == 1)
        #expect(Array(block[6..<12]) == [0x40, 0x40, 8, 0x40, 0x40, 36])
        #expect(block[0x1E] == 0x11)
        #expect(FlashBlock.checksums(block) == (block[2], block[3]))
    }

    @Test func liveBytesDescribeTheActiveLevel() {
        let bytes = SensorSettings(levels: [800, 6000], activeLevel: 1, reportRate: 500).liveBytes()
        #expect(bytes == [1, 1, 77, 77, 115, 2, 0, 0])
    }
}
