//! Identities for tests, here and in the JVM tests of the Android bridge, which have none checked in. Enabled by the `testing`
//! feature.

use boring::asn1::Asn1Time;
use boring::bn::BigNum;
use boring::ec::{EcGroup, EcKey, PointConversionForm};
use boring::hash::MessageDigest;
use boring::nid::Nid;
use boring::pkey::PKey;
use boring::x509::{X509Builder, X509NameBuilder};

/// A fresh self-signed identity: its DER certificate, its X9.63 key and its PKCS8 key.
pub struct Material {
    pub certificate: Vec<u8>,
    pub x963: Vec<u8>,
    pub pkcs8: Vec<u8>,
}

pub fn make(name: &str) -> Material {
    let group = EcGroup::from_curve_name(Nid::X9_62_PRIME256V1).unwrap();
    let key = EcKey::generate(&group).unwrap();
    let mut context = boring::bn::BigNumContext::new().unwrap();
    let mut x963 = key.public_key().to_bytes(&group, PointConversionForm::UNCOMPRESSED, &mut context).unwrap();
    x963.extend(key.private_key().to_vec_padded(32).unwrap());
    let pkey = PKey::from_ec_key(key).unwrap();
    let pkcs8 = pkey.private_key_to_der_pkcs8().unwrap();

    let mut subject = X509NameBuilder::new().unwrap();
    subject.append_entry_by_text("CN", name).unwrap();
    let subject = subject.build();
    let mut builder = X509Builder::new().unwrap();
    builder.set_version(2).unwrap();
    builder.set_serial_number(&BigNum::from_u32(1).unwrap().to_asn1_integer().unwrap()).unwrap();
    builder.set_subject_name(&subject).unwrap();
    builder.set_issuer_name(&subject).unwrap();
    builder.set_pubkey(&pkey).unwrap();
    builder.set_not_before(&Asn1Time::days_from_now(0).unwrap()).unwrap();
    builder.set_not_after(&Asn1Time::days_from_now(365).unwrap()).unwrap();
    builder.sign(&pkey, MessageDigest::sha256()).unwrap();
    Material { certificate: builder.build().to_der().unwrap(), x963, pkcs8 }
}
