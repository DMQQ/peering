//! A key that stays in the Android Keystore: signing is a call into a Kotlin object, made while a native call from the same
//! thread is already running, so the thread is attached to the JVM already.

use jni::objects::{GlobalRef, JObject, JValue};
use jni::{JNIEnv, JavaVM};
use peering_quic::config::Signer;

pub struct KotlinSigner {
    vm: JavaVM,
    signer: GlobalRef,
}

impl KotlinSigner {
    pub fn new(env: &mut JNIEnv, signer: &JObject) -> Option<Self> {
        Some(Self { vm: env.get_java_vm().ok()?, signer: env.new_global_ref(signer).ok()? })
    }
}

impl Signer for KotlinSigner {
    /// Calls `sign(ByteArray): ByteArray?` on the Kotlin object. A throw there, or a null, is a failed signature, which fails
    /// the handshake and nothing else.
    fn sign(&self, message: &[u8]) -> Option<Vec<u8>> {
        let mut env = self.vm.attach_current_thread().ok()?;
        let input = env.byte_array_from_slice(message).ok()?;
        let outcome = env.call_method(&self.signer, "sign", "([B)[B", &[JValue::Object(&input)]);
        match outcome.and_then(|value| value.l()) {
            Ok(object) if !object.is_null() => env.convert_byte_array(jni::objects::JByteArray::from(object)).ok(),
            Ok(_) => None,
            Err(_) => {
                let _ = env.exception_clear();
                None
            }
        }
    }
}
