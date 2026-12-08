import XCTest
@testable import InVoiceCore
final class DomainTests: XCTestCase {
    struct Example: Decodable { let text, client: String; let labels: [String]; let qty, unit: [Int]; let days, tax, total: Int }
    func testSharedExamples() throws {
        let u=try XCTUnwrap(Bundle.module.url(forResource:"dictation",withExtension:"json",subdirectory:"Fixtures"))
        let cases=try JSONDecoder().decode([Example].self,from:Data(contentsOf:u))
        for x in cases {let today=Date(); let b=Dictation.parse(x.text,Profile(),today:today)
            XCTAssertEqual(b.client,x.client);XCTAssertEqual(b.lines.map(\.label),x.labels);XCTAssertEqual(b.lines.map(\.qty100),x.qty);XCTAssertEqual(b.lines.map(\.unitCents),x.unit);XCTAssertEqual(b.taxBps,x.tax);XCTAssertEqual(b.total,x.total);XCTAssertEqual(b.due,Day.plus(x.days,today))}
    }
    func testBackupRoundTrip() throws {var b=Book(); b.put(Dictation.parse("Invoice Ada 10 dollars for parts",Profile()));XCTAssertEqual(try Book.decode(b.data()),b);XCTAssertEqual(b.merged(b),b)}
    func testInvalidBackup() {XCTAssertThrowsError(try Book.decode(Data("{}".utf8))); var b=Book();b.version=2;XCTAssertThrowsError(try b.data())}
    func testRounding(){let b=Bill(taxBps:1000,lines:[Line(label:"time",qty100:150,unitCents:101)]);XCTAssertEqual(b.total,167)}
}
