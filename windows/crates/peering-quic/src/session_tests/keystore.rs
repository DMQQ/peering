use std::sync::Arc;

use super::*;

#[test]
fn a_phone_whose_key_stays_in_a_keystore_completes_the_handshake_and_the_host_verifies_its_signature() {
    let material = make("phone");
    let key = boring::pkey::PKey::private_key_from_pkcs8(&material.pkcs8).expect("the test key parses");
    let mut pair = pair_with_client_signer(Arc::new(SoftwareSigner(key)), &material);

    pair.pump();

    assert!(pair.client.connection.is_established() && pair.server.connection.is_established());
    assert_eq!(pair.server.connection.peer_certificate().unwrap(), material.certificate, "the host saw the keystore identity's certificate");
}

#[test]
fn a_signature_that_does_not_verify_does_not_establish_a_connection() {
    let material = make("phone");
    let mut pair = pair_with_client_signer(Arc::new(CheatingSigner), &material);

    pair.pump();

    assert!(!pair.server.connection.is_established());
}

#[test]
fn a_keystore_that_refuses_to_sign_does_not_establish_a_connection() {
    let material = make("phone");
    let mut pair = pair_with_client_signer(Arc::new(Refusing), &material);

    pair.pump();

    assert!(!pair.client.connection.is_established() && !pair.server.connection.is_established());
}
