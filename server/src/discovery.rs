//! Optional Bonjour announcement; it never advertises credentials.
use std::net::SocketAddr;
use std::time::Duration;

use anyhow::{Result, ensure};
use mdns_sd::{IfKind, ServiceDaemon, ServiceInfo};

const SERVICE_TYPE: &str = "_airhand._udp.local.";

fn identity(fingerprint: &str) -> String {
    let id: String = fingerprint
        .chars()
        .filter(|c| c.is_ascii_hexdigit())
        .take(16)
        .map(|c| c.to_ascii_lowercase())
        .collect();
    format!("airhand-{id}")
}

pub struct Announcement {
    daemon: ServiceDaemon,
    fullname: String,
}

impl Announcement {
    pub fn start(listen: SocketAddr, fingerprint: &str) -> Result<Self> {
        ensure!(
            listen.is_ipv4() && !listen.ip().is_loopback(),
            "LAN discovery requires an IPv4 address reachable from the LAN"
        );
        let id = identity(fingerprint);
        let host = format!("{id}.local.");
        let label = format!("AirHand {}", id.trim_start_matches("airhand-"));
        let service = ServiceInfo::new(SERVICE_TYPE, &label, &host, "", listen.port(), None)?;
        let daemon = ServiceDaemon::new()?;
        let result = (|| {
            daemon.disable_interface(IfKind::IPv6)?;
            daemon.disable_interface(IfKind::LoopbackV4)?;
            let service = if listen.ip().is_unspecified() {
                service.enable_addr_auto()
            } else {
                daemon.disable_interface(IfKind::All)?;
                daemon.enable_interface(IfKind::Addr(listen.ip()))?;
                ServiceInfo::new(
                    SERVICE_TYPE,
                    &label,
                    &host,
                    listen.ip(),
                    listen.port(),
                    None,
                )?
            };
            let fullname = service.get_fullname().to_owned();
            daemon.register(service)?;
            Ok(Self {
                daemon: daemon.clone(),
                fullname,
            })
        })();
        if result.is_err() {
            let _ = daemon.shutdown();
        }
        result
    }
}

impl Drop for Announcement {
    fn drop(&mut self) {
        if let Ok(status) = self.daemon.unregister(&self.fullname) {
            let _ = status.recv_timeout(Duration::from_millis(250));
        }
        let _ = self.daemon.shutdown();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stable_dns_label_uses_public_certificate_identifier() {
        assert_eq!(
            identity("00:AA:BB:CC:DD:EE:FF:99:12"),
            "airhand-00aabbccddeeff99"
        );
    }

    #[test]
    fn does_not_advertise_a_loopback_or_ipv6_binding() {
        for address in ["127.0.0.1:4433", "[::]:4433"] {
            assert!(Announcement::start(address.parse().unwrap(), "0123456789abcdef").is_err());
        }
    }
}
