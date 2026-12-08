import XCTest
@testable import Airhand

final class NearbyRelayTests: XCTestCase {
    func testStoresStableLocalHostnameRatherThanAddress() {
        XCTAssertEqual(NearbyRelays.address(host: "AirHand-abcd.local.", port: 4433), "airhand-abcd.local:4433")
    }

    func testRejectsNonlocalNamesAndInvalidPorts() {
        for host in ["outside.example.com.", "bad..local.", "-bad.local.", "bad:123.local.", "192.168.0.2", "💡.local."] {
            XCTAssertNil(NearbyRelays.address(host: host, port: 4433))
        }
        XCTAssertNil(NearbyRelays.address(host: "relay.local.", port: 0))
        XCTAssertNil(NearbyRelays.address(host: "relay.local.", port: 65536))
    }
}
