import AppKit
import CoreLocation
import CoreWLAN
import SwiftUI
import SystemConfiguration

private struct WiFiDetails {
    var isConnected = false
    var isWiFiOn = false
    var ssid = "-"
    var bssid = "-"
    var signal = "-"
    var security = "-"
    var ipAddress = "-"
    var gateway = "-"
    var dns = "-"
    var transmitRate = "-"

    var summary: String {
        [
            "\(L10n.tr("SSID")): \(ssid)",
            "\(L10n.tr("BSSID")): \(bssid)",
            "\(L10n.tr("Signal")): \(signal)",
            "\(L10n.tr("Security")): \(security)",
            "\(L10n.tr("IP Address")): \(ipAddress)",
            "\(L10n.tr("Gateway")): \(gateway)",
            "\(L10n.tr("DNS")): \(dns)",
            "\(L10n.tr("Transmit Rate")): \(transmitRate)"
        ].joined(separator: "\n")
    }
}

@MainActor
private final class WiFiInfoService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var details = WiFiDetails()
    @Published private(set) var authorizationStatus = CLAuthorizationStatus.notDetermined
    private let locationManager = CLLocationManager()

    override init() {
        super.init()
        locationManager.delegate = self
        authorizationStatus = locationManager.authorizationStatus
        refresh()
    }

    var needsLocationPermissionAction: Bool {
        authorizationStatus == .notDetermined || authorizationStatus == .denied || authorizationStatus == .restricted
    }

    var locationPermissionButtonTitle: String {
        authorizationStatus == .notDetermined ? "Request Location Permission" : "Open Location Settings"
    }

    func handleLocationPermissionAction() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
        case .authorized, .authorizedAlways:
            refresh()
        @unknown default:
            refresh()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.authorizationStatus = manager.authorizationStatus
            switch manager.authorizationStatus {
            case .authorized, .authorizedAlways:
                self.refresh()
            case .denied, .restricted:
                self.refresh()
            case .notDetermined:
                break
            @unknown default:
                self.refresh()
            }
        }
    }

    func refresh() {
        var next = WiFiDetails()
        let store = SCDynamicStoreCreate(nil, "ArcDock" as CFString, nil, nil)
        guard let interface = CWWiFiClient.shared().interface() else {
            details = next
            return
        }

        next.isWiFiOn = interface.powerOn()
        if next.isWiFiOn,
           let ssid = interface.ssid(),
           !ssid.isEmpty {
            next.isConnected = true
            next.ssid = ssid
            next.bssid = interface.bssid() ?? "-"
            next.signal = "\(interface.rssiValue()) dBm / \(interface.noiseMeasurement()) dBm"
            next.security = String(describing: interface.security())
            next.transmitRate = "\(interface.transmitRate()) Mbps"

            if let name = interface.interfaceName {
                let ipv4 = store.flatMap { SCDynamicStoreCopyValue($0, "State:/Network/Interface/\(name)/IPv4" as CFString) } as? [String: Any]
                next.ipAddress = (ipv4?["Addresses"] as? [String])?.first ?? "-"
                next.gateway = ipv4?["Router"] as? String ?? "-"
            }
            let dns = store.flatMap { SCDynamicStoreCopyValue($0, "State:/Network/Global/DNS" as CFString) } as? [String: Any]
            next.dns = (dns?["ServerAddresses"] as? [String])?.joined(separator: ", ") ?? "-"
        }
        details = next
    }
}

struct WiFiInfoView: View {
    let context: ToolContext
    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @StateObject private var service = WiFiInfoService()

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.tr("Wi-Fi Info"), systemImage: "wifi")
                    .font(.headline)
                Spacer()
                Button(L10n.tr("Refresh"), systemImage: "arrow.clockwise", action: service.refresh)
                    .labelStyle(.iconOnly)
                    .help(L10n.tr("Refresh Wi-Fi information"))
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close)
                    .labelStyle(.iconOnly)
                    .help(L10n.tr("Close Wi-Fi Info"))
            }

            if service.details.isConnected {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 7) {
                    row("SSID", service.details.ssid)
                    row("BSSID", service.details.bssid)
                    row("Signal", service.details.signal)
                    row("Security", service.details.security)
                    row("IP Address", service.details.ipAddress)
                    row("Gateway", service.details.gateway)
                    row("DNS", service.details.dns)
                    row("Transmit Rate", service.details.transmitRate)
                }
                .font(.system(size: 12))

                HStack {
                    Button(L10n.tr("Copy IP")) { copy(service.details.ipAddress) }
                        .disabled(service.details.ipAddress == "-")
                    Button(L10n.tr("Copy SSID")) { copy(service.details.ssid) }
                    Button(L10n.tr("Copy Summary")) { copy(service.details.summary) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else {
                VStack(spacing: 8) {
                    Label(
                        L10n.tr(service.details.isWiFiOn ? "Wi-Fi Not Connected" : "Wi-Fi Is Off"),
                        systemImage: "wifi.slash"
                    )
                    .font(.headline)
                    Button(L10n.tr("Open Wi-Fi Settings"), action: openWiFiSettings)
                    if service.needsLocationPermissionAction {
                        Button(L10n.tr(service.locationPermissionButtonTitle), action: service.handleLocationPermissionAction)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(L10n.tr(label)).foregroundStyle(.secondary)
            Text(value).textSelection(.enabled).lineLimit(1)
        }
    }

    private func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }

    private func openWiFiSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension")!)
    }
}
