//! The settings both ends of a Peering QUIC connection use. Mirrors `QuicConfiguration.swift` and the `peering_quic_config_new`
//! shim in `apple/Quic`.

use boring::bn::{BigNum, BigNumContext};
use boring::ec::{EcGroup, EcKey, EcPoint};
use boring::nid::Nid;
use boring::pkey::{PKey, Private};
use boring::ssl::{
    PrivateKeyMethod, PrivateKeyMethodError, SslContextBuilder, SslMethod, SslRef, SslSignatureAlgorithm, SslVerifyMode,
};
use std::sync::Arc;
use boring::x509::X509;

/// `peering/<protocol version>`: a peer on another protocol version fails the handshake instead of mis-parsing frames.
pub const APPLICATION_PROTOCOL: &str = "peering/21";

/// Past the session's own silence limits (a backgrounded phone is allowed 180 s) so QUIC never ends a session first.
pub const IDLE_TIMEOUT_MS: u64 = 190_000;

/// The smallest packet QUIC allows (RFC 9000 section 14): a path that finished the handshake has carried packets this big,
/// so no tunnel or VPN on it drops a full one. It is advertised too, which caps what an older peer sends. At 1350 a path that
/// carried 1200 connected and then froze, and Tailscale split every full packet in two.
pub const MAX_UDP_PAYLOAD: usize = 1200;

#[derive(Debug, thiserror::Error, PartialEq, Eq)]
pub enum ConfigError {
    #[error("the private key could not be read")]
    PrivateKey,
    #[error("the certificate could not be read")]
    Certificate,
    #[error("the TLS context rejected the identity")]
    Tls,
}

/// Signs with a P-256 key this process cannot read, such as one in the Android Keystore.
pub trait Signer: Send + Sync + 'static {
    /// ECDSA over SHA-256 of `message`, DER encoded: what TLS 1.3's `ecdsa_secp256r1_sha256` is. `None` when signing failed,
    /// which fails the handshake.
    fn sign(&self, message: &[u8]) -> Option<Vec<u8>>;
}

enum Key {
    Local(PKey<Private>),
    External(Arc<dyn Signer>),
}

/// This device's identity: a DER certificate and its P-256 private key, held here or behind a [`Signer`].
pub struct Identity {
    certificate_der: Vec<u8>,
    key: Key,
}

impl Identity {
    /// `x963` is `04 || X || Y || K`, the form the Apple keychain exports.
    pub fn from_x963(certificate_der: &[u8], x963: &[u8]) -> Result<Self, ConfigError> {
        Ok(Self { certificate_der: certificate_der.to_vec(), key: Key::Local(p256_from_x963(x963)?) })
    }

    /// `pkcs8` is the DER form `ring` and `rcgen` produce.
    pub fn from_pkcs8(certificate_der: &[u8], pkcs8: &[u8]) -> Result<Self, ConfigError> {
        let key = PKey::private_key_from_pkcs8(pkcs8).map_err(|_| ConfigError::PrivateKey)?;
        Ok(Self { certificate_der: certificate_der.to_vec(), key: Key::Local(key) })
    }

    /// An identity whose private key stays behind `signer`; only the certificate is given to TLS.
    pub fn with_signer(certificate_der: &[u8], signer: Arc<dyn Signer>) -> Self {
        Self { certificate_der: certificate_der.to_vec(), key: Key::External(signer) }
    }

    pub fn certificate_der(&self) -> &[u8] {
        &self.certificate_der
    }

    /// The TLS context accepts any certificate: each end checks the other's key against its pin once the handshake is done.
    /// A client certificate is requested so the host learns the phone's key the way the phone learns the host's.
    ///
    /// Never call `verify_peer` on the result: quiche implements it by resetting the verify mode with no callback, which
    /// silently stops the host asking for the client certificate.
    pub fn quic_config(&self) -> Result<quiche::Config, ConfigError> {
        let certificate = X509::from_der(&self.certificate_der).map_err(|_| ConfigError::Certificate)?;
        let mut tls = SslContextBuilder::new(SslMethod::tls()).map_err(|_| ConfigError::Tls)?;
        tls.set_certificate(&certificate).map_err(|_| ConfigError::Tls)?;
        match &self.key {
            Key::Local(key) => {
                tls.set_private_key(key).map_err(|_| ConfigError::Tls)?;
                tls.check_private_key().map_err(|_| ConfigError::PrivateKey)?;
            }
            Key::External(signer) => tls.set_private_key_method(ExternalKey(signer.clone())),
        }
        tls.set_verify_callback(SslVerifyMode::PEER, |_, _| true);
        let mut config =
            quiche::Config::with_boring_ssl_ctx_builder(quiche::PROTOCOL_VERSION, tls).map_err(|_| ConfigError::Tls)?;
        apply_settings(&mut config);
        Ok(config)
    }
}

/// Hands BoringSSL's signing to a [`Signer`]. Only P-256 with SHA-256 is offered, so that is all that is ever asked for.
struct ExternalKey(Arc<dyn Signer>);

impl PrivateKeyMethod for ExternalKey {
    fn sign(
        &self,
        _ssl: &mut SslRef,
        input: &[u8],
        signature_algorithm: SslSignatureAlgorithm,
        output: &mut [u8],
    ) -> Result<usize, PrivateKeyMethodError> {
        if signature_algorithm != SslSignatureAlgorithm::ECDSA_SECP256R1_SHA256 {
            return Err(PrivateKeyMethodError::FAILURE);
        }
        let signature = self.0.sign(input).ok_or(PrivateKeyMethodError::FAILURE)?;
        let slot = output.get_mut(..signature.len()).ok_or(PrivateKeyMethodError::FAILURE)?;
        slot.copy_from_slice(&signature);
        Ok(signature.len())
    }

    /// Only RSA keys are decrypted with, and this key is not one.
    fn decrypt(&self, _ssl: &mut SslRef, _input: &[u8], _output: &mut [u8]) -> Result<usize, PrivateKeyMethodError> {
        Err(PrivateKeyMethodError::FAILURE)
    }

    /// Signing finishes inside `sign`, so nothing is ever pending.
    fn complete(&self, _ssl: &mut SslRef, _output: &mut [u8]) -> Result<usize, PrivateKeyMethodError> {
        Err(PrivateKeyMethodError::FAILURE)
    }
}

fn apply_settings(config: &mut quiche::Config) {
    let mut protocols = vec![APPLICATION_PROTOCOL.len() as u8];
    protocols.extend_from_slice(APPLICATION_PROTOCOL.as_bytes());
    // The list is length-prefixed already, so it is set through the wire-format entry point.
    let _ = config.set_application_protos_wire_format(&protocols);
    config.set_max_idle_timeout(IDLE_TIMEOUT_MS);
    config.set_max_recv_udp_payload_size(MAX_UDP_PAYLOAD);
    config.set_max_send_udp_payload_size(MAX_UDP_PAYLOAD);
    config.set_initial_max_data(32 * 1024 * 1024);
    config.set_initial_max_stream_data_bidi_local(4 * 1024 * 1024);
    config.set_initial_max_stream_data_bidi_remote(4 * 1024 * 1024);
    config.set_initial_max_streams_bidi(64);
    // One unidirectional stream per class each way. At quiche's default of none every stream frame is dropped without an
    // error while datagrams still work, which looks like a framing bug.
    config.set_initial_max_stream_data_uni(4 * 1024 * 1024);
    config.set_initial_max_streams_uni(16);
    // Each move of a phone uses one of the ids the other end issued, so the limit is how many moves one connection can make
    // before it must be replaced. The peer's own limit caps it: an iPhone declares 4.
    config.set_active_connection_id_limit(8);
    config.enable_dgram(true, 4096, 4096);
    config.set_cc_algorithm(quiche::CongestionControlAlgorithm::Bbr2Gcongestion);
}

fn p256_from_x963(x963: &[u8]) -> Result<PKey<Private>, ConfigError> {
    if x963.len() != 97 || x963[0] != 0x04 {
        return Err(ConfigError::PrivateKey);
    }
    let build = || -> Result<PKey<Private>, boring::error::ErrorStack> {
        let group = EcGroup::from_curve_name(Nid::X9_62_PRIME256V1)?;
        let mut context = BigNumContext::new()?;
        let public = EcPoint::from_bytes(&group, &x963[..65], &mut context)?;
        let private = BigNum::from_slice(&x963[65..])?;
        let key = EcKey::from_private_components(&group, &private, &public)?;
        key.check_key()?;
        PKey::from_ec_key(key)
    };
    build().map_err(|_| ConfigError::PrivateKey)
}

#[cfg(test)]
mod tests {
    use crate::testing::make;
    use super::*;

    #[test]
    fn a_keychain_form_identity_builds_a_config() {
        let material = make("host");
        let identity = Identity::from_x963(&material.certificate, &material.x963).unwrap();
        assert!(identity.quic_config().is_ok());
    }

    #[test]
    fn a_pkcs8_identity_builds_a_config() {
        let material = make("host");
        let identity = Identity::from_pkcs8(&material.certificate, &material.pkcs8).unwrap();
        assert!(identity.quic_config().is_ok());
    }

    #[test]
    fn a_key_of_the_wrong_length_or_form_is_refused() {
        let material = make("host");
        assert_eq!(Identity::from_x963(&material.certificate, &material.x963[..96]).err(), Some(ConfigError::PrivateKey));
        let mut compressed = material.x963.clone();
        compressed[0] = 0x02;
        assert_eq!(Identity::from_x963(&material.certificate, &compressed).err(), Some(ConfigError::PrivateKey));
    }

    #[test]
    fn a_key_that_does_not_belong_to_the_certificate_is_refused() {
        let first = make("one");
        let second = make("two");
        let identity = Identity::from_x963(&first.certificate, &second.x963).unwrap();
        assert!(identity.quic_config().is_err());
    }

    #[test]
    fn garbage_instead_of_a_certificate_is_refused() {
        let material = make("host");
        let identity = Identity::from_x963(b"not a certificate", &material.x963).unwrap();
        assert_eq!(identity.quic_config().err(), Some(ConfigError::Certificate));
    }
}
