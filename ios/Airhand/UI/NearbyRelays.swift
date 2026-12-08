import Combine
import Foundation
import SwiftUI

/// Bonjour provides candidate addresses only. The settings form still verifies the relay's certificate.
final class NearbyRelays: NSObject, ObservableObject, NetServiceBrowserDelegate, NetServiceDelegate {
    struct Relay: Identifiable {
        let id: String
        let name: String
        let address: String
    }

    @Published private(set) var relays: [Relay] = []
    @Published private(set) var failed = false
    private var browser: NetServiceBrowser?
    private var services: [String: NetService] = [:]

    func start() {
        stop()
        failed = false
        let browser = NetServiceBrowser()
        self.browser = browser
        browser.delegate = self
        browser.searchForServices(ofType: "_airhand._udp.", inDomain: "local.")
    }

    func stop() {
        browser?.delegate = nil
        browser?.stop()
        browser = nil
        for service in services.values {
            service.delegate = nil
            service.stop()
        }
        services.removeAll()
        relays.removeAll()
    }

    private func key(_ service: NetService) -> String {
        "\(service.name)|\(service.type)|\(service.domain)"
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        let id = key(service)
        guard self.browser === browser, services[id] == nil, services.count < 32 else { return }
        services[id] = service
        service.delegate = self
        service.resolve(withTimeout: 5)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        guard self.browser === browser else { return }
        let id = key(service)
        if let removed = services.removeValue(forKey: id) {
            removed.delegate = nil
            removed.stop()
        }
        relays.removeAll { $0.id == id }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        if self.browser === browser { failed = true }
    }

    func netServiceDidResolveAddress(_ service: NetService) {
        let id = key(service)
        guard services[id] === service, let host = service.hostName,
              let address = Self.address(host: host, port: service.port) else { return }
        relays.removeAll { $0.id == id }
        relays.append(Relay(id: id, name: service.name, address: address))
    }

    static func address(host: String, port: Int) -> String? {
        guard (1...65535).contains(port) else { return nil }
        let hostname = host.hasSuffix(".") ? String(host.dropLast()) : host
        let labels = hostname.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count == 2, labels[1].lowercased() == "local",
              (1...63).contains(labels[0].utf8.count),
              labels[0].first != "-", labels[0].last != "-",
              labels[0].utf8.allSatisfy({
                  (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
              }) else { return nil }
        // Store the hostname rather than the current IP so it survives a DHCP address change.
        return "\(hostname.lowercased()):\(port)"
    }
}

struct NearbyRelayPicker: View {
    let picked: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var nearby = NearbyRelays()
    @State private var settling = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if nearby.relays.isEmpty {
                        if settling && !nearby.failed {
                            ProgressView(L.t("nearby_relay_searching"))
                        } else {
                            Text(L.t("nearby_relay_empty")).foregroundStyle(.secondary)
                        }
                    }
                    ForEach(nearby.relays.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { relay in
                        Button {
                            picked(relay.address)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading) {
                                Text(relay.name)
                                Text(relay.address).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    Text(L.t("nearby_relay_pin"))
                }
            }
            .navigationTitle(L.t("nearby_relays"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("cancel")) { dismiss() }
                }
            }
        }
        .task {
            settling = true
            nearby.start()
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled { settling = false }
        }
        .onDisappear { nearby.stop() }
    }
}
