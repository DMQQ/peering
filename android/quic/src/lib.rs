//! The Android app's QUIC: `peering-quic` behind a handle, called from Kotlin through JNI. Kotlin owns the sockets, the timer
//! and the thread; this owns the connection. Every call for one handle comes from that one thread.

mod frame_reader;
mod handle;
mod keystore;

use jni::objects::{JByteArray, JClass, JObject, JObjectArray, JString};
use jni::sys::{jboolean, jint, jlong, jlongArray, JNI_FALSE, JNI_TRUE};
use jni::JNIEnv;

use handle::Link;

fn text(env: &mut JNIEnv, value: &JString) -> Option<String> {
    env.get_string(value).ok().map(Into::into)
}

fn bytes(env: &JNIEnv, value: &JByteArray) -> Option<Vec<u8>> {
    env.convert_byte_array(value).ok()
}

fn link<'a>(handle: jlong) -> Option<&'a mut Link> {
    // SAFETY: the handle is a pointer `create` leaked from a `Box<Link>` and `free` has not been called on it; Kotlin makes
    // every call for one handle from a single thread, so nothing else holds a reference.
    unsafe { (handle as *mut Link).as_mut() }
}

fn flag(value: bool) -> jboolean {
    if value { JNI_TRUE } else { JNI_FALSE }
}

/// A phone's end whose key stays in the Android Keystore: `signer` is the Kotlin object that signs with it.
#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_createClient(
    mut env: JNIEnv,
    _class: JClass,
    certificate: JByteArray,
    signer: JObject,
    local: JString,
    peer: JString,
) -> jlong {
    let (Some(certificate), Some(local), Some(peer)) = (bytes(&env, &certificate), text(&mut env, &local), text(&mut env, &peer)) else {
        return 0;
    };
    let Some(signer) = keystore::KotlinSigner::new(&mut env, &signer) else { return 0 };
    Link::client(&certificate, signer, &local, &peer).map_or(0, |link| Box::into_raw(Box::new(link)) as jlong)
}

/// The host's end, with a key given as PKCS8. Only the JVM tests use it, to have something for the client to talk to.
#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_createServer(
    mut env: JNIEnv,
    _class: JClass,
    certificate: JByteArray,
    pkcs8: JByteArray,
    local: JString,
    peer: JString,
) -> jlong {
    let (Some(certificate), Some(pkcs8), Some(local), Some(peer)) =
        (bytes(&env, &certificate), bytes(&env, &pkcs8), text(&mut env, &local), text(&mut env, &peer))
    else {
        return 0;
    };
    Link::server(&certificate, &pkcs8, &local, &peer).map_or(0, |link| Box::into_raw(Box::new(link)) as jlong)
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_free(_env: JNIEnv, _class: JClass, handle: jlong) {
    if handle != 0 {
        // SAFETY: see `link`; this is the one call that takes the box back, and Kotlin does not use the handle afterwards.
        drop(unsafe { Box::from_raw(handle as *mut Link) });
    }
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_receive(
    mut env: JNIEnv,
    _class: JClass,
    handle: jlong,
    packet: JByteArray,
    length: jint,
    from: JString,
    to: JString,
) -> jboolean {
    let (Some(link), Some(mut packet), Some(from), Some(to)) = (link(handle), bytes(&env, &packet), text(&mut env, &from), text(&mut env, &to)) else {
        return JNI_FALSE;
    };
    let length = usize::try_from(length).unwrap_or(0).min(packet.len());
    flag(link.receive(&mut packet[..length], &from, &to))
}

/// The length of the next packet written into `out`, or -1 when there is nothing to send.
#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_pollSend(env: JNIEnv, _class: JClass, handle: jlong, out: JByteArray) -> jint {
    let Some(link) = link(handle) else { return -1 };
    let Some(packet) = link.poll_send() else { return -1 };
    let signed: Vec<i8> = packet.iter().map(|byte| *byte as i8).collect();
    match env.set_byte_array_region(&out, 0, &signed) {
        Ok(()) => jint::try_from(signed.len()).unwrap_or(-1),
        Err(_) => -1,
    }
}

/// Where the packet `pollSend` just produced is to be sent, as `host:port`.
#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_sendDestination<'a>(env: JNIEnv<'a>, _class: JClass, handle: jlong) -> JString<'a> {
    let text = link(handle).and_then(|link| link.last_destination()).unwrap_or_default();
    env.new_string(text).unwrap_or_default()
}

/// Nanoseconds until the connection's timer wants `onTimeout`, or -1 when it has none.
#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_timeoutNanos(_env: JNIEnv, _class: JClass, handle: jlong) -> jlong {
    link(handle).and_then(|link| link.timeout()).map_or(-1, |wait| jlong::try_from(wait.as_nanos()).unwrap_or(jlong::MAX))
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_onTimeout(_env: JNIEnv, _class: JClass, handle: jlong) {
    if let Some(link) = link(handle) {
        link.on_timeout();
    }
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_sendFrame(env: JNIEnv, _class: JClass, handle: jlong, kind: jint, payload: JByteArray) -> jboolean {
    let (Some(link), Some(payload)) = (link(handle), bytes(&env, &payload)) else { return JNI_FALSE };
    flag(u8::try_from(kind).ok().is_some_and(|kind| link.send_frame(kind, payload)))
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_keepAlive(_env: JNIEnv, _class: JClass, handle: jlong) {
    if let Some(link) = link(handle) {
        link.keep_alive();
    }
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_liftFrameLimit(_env: JNIEnv, _class: JClass, handle: jlong) {
    if let Some(link) = link(handle) {
        link.lift_frame_limit();
    }
}

/// The next whole frame that arrived, as its kind and then its payload, or null when there is none. Throws
/// `IllegalStateException` when a stream carried bytes that are not frames, or a frame over the limit.
#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_takeFrame<'a>(mut env: JNIEnv<'a>, _class: JClass, handle: jlong) -> JByteArray<'a> {
    let null = || JByteArray::from(JObject::null());
    let Some(link) = link(handle) else { return null() };
    match link.take_frame() {
        Ok(None) => null(),
        Ok(Some(frame)) => env.byte_array_from_slice(&frame).unwrap_or_else(|_| null()),
        Err(reason) => {
            let _ = env.throw_new("java/lang/IllegalStateException", reason);
            null()
        }
    }
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_isEstablished(_env: JNIEnv, _class: JClass, handle: jlong) -> jboolean {
    flag(link(handle).is_some_and(|link| link.is_established()))
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_isEnded(_env: JNIEnv, _class: JClass, handle: jlong) -> jboolean {
    flag(link(handle).is_none_or(|link| link.is_ended()))
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_peerCertificate<'a>(env: JNIEnv<'a>, _class: JClass, handle: jlong) -> JByteArray<'a> {
    link(handle)
        .and_then(|link| link.peer_certificate())
        .and_then(|der| env.byte_array_from_slice(&der).ok())
        .unwrap_or_else(|| JByteArray::from(JObject::null()))
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_close(mut env: JNIEnv, _class: JClass, handle: jlong, reason: JString) {
    let reason = text(&mut env, &reason).unwrap_or_default();
    if let Some(link) = link(handle) {
        link.close(&reason);
    }
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_closeReason<'a>(env: JNIEnv<'a>, _class: JClass, handle: jlong) -> JString<'a> {
    match link(handle).and_then(|link| link.close_reason()) {
        Some(reason) => env.new_string(reason).unwrap_or_default(),
        None => JString::from(JObject::null()),
    }
}

/// `[round trip ns, minimum round trip ns, congestion window, delivery rate, bandwidth, lost bytes, sent bytes, datagram
/// backlog bytes]`, or null before the path has been measured.
#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_pathSample(env: JNIEnv, _class: JClass, handle: jlong) -> jlongArray {
    let Some(figures) = link(handle).and_then(|link| link.path_figures()) else { return std::ptr::null_mut() };
    let Ok(array) = env.new_long_array(figures.len() as jint) else { return std::ptr::null_mut() };
    if env.set_long_array_region(&array, 0, &figures).is_err() {
        return std::ptr::null_mut();
    }
    array.into_raw()
}

/// The `host:port` the path in use leads to, or null before it has been measured.
#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_pathPeer<'a>(env: JNIEnv<'a>, _class: JClass, handle: jlong) -> JString<'a> {
    match link(handle).and_then(|link| link.path_peer()) {
        Some(peer) => env.new_string(peer).unwrap_or_default(),
        None => JString::from(JObject::null()),
    }
}

/// Moves sending to a new local address, for a phone that changed network. False when no connection id is left to move with.
#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_migrateSource(mut env: JNIEnv, _class: JClass, handle: jlong, local: JString) -> jboolean {
    let (Some(link), Some(local)) = (link(handle), text(&mut env, &local)) else { return JNI_FALSE };
    flag(link.migrate_source(&local))
}

/// Whether the path from `local` to `peer`, each `host:port`, has been validated.
#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_isPathValidated(mut env: JNIEnv, _class: JClass, handle: jlong, local: JString, peer: JString) -> jboolean {
    let (Some(link), Some(local), Some(peer)) = (link(handle), text(&mut env, &local), text(&mut env, &peer)) else { return JNI_FALSE };
    flag(link.is_path_validated(&local, &peer))
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_probePath(mut env: JNIEnv, _class: JClass, handle: jlong, local: JString, peer: JString) -> jboolean {
    let (Some(link), Some(local), Some(peer)) = (link(handle), text(&mut env, &local), text(&mut env, &peer)) else { return JNI_FALSE };
    flag(link.probe_path(&local, &peer))
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_migrate(mut env: JNIEnv, _class: JClass, handle: jlong, local: JString, peer: JString) -> jboolean {
    let (Some(link), Some(local), Some(peer)) = (link(handle), text(&mut env, &local), text(&mut env, &peer)) else { return JNI_FALSE };
    flag(link.migrate(&local, &peer))
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_pathEvents<'a>(env: JNIEnv<'a>, _class: JClass, handle: jlong) -> JString<'a> {
    let events = link(handle).map(|link| link.path_events()).unwrap_or_default();
    env.new_string(events).unwrap_or_default()
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_spareIds(_env: JNIEnv, _class: JClass, handle: jlong) -> jint {
    link(handle).map_or(0, |link| jint::try_from(link.spare_ids()).unwrap_or(jint::MAX))
}

#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_unsentBytes(_env: JNIEnv, _class: JClass, handle: jlong) -> jlong {
    link(handle).map_or(0, |link| jlong::try_from(link.unsent_bytes()).unwrap_or(jlong::MAX))
}

/// A fresh self-signed identity for the JVM tests, as `[certificate, PKCS8 key]` (both DER). Nothing checked into the repository
/// holds a key.
#[no_mangle]
pub extern "system" fn Java_pl_dmq_peering_quic_QuicNative_selfSignedIdentity<'a>(mut env: JNIEnv<'a>, _class: JClass, name: JString) -> JObjectArray<'a> {
    let name = text(&mut env, &name).unwrap_or_default();
    let material = peering_quic::testing::make(&name);
    let make = |env: &mut JNIEnv<'a>| -> Option<JObjectArray<'a>> {
        let array = env.new_object_array(2, "[B", JObject::null()).ok()?;
        let certificate = env.byte_array_from_slice(&material.certificate).ok()?;
        let key = env.byte_array_from_slice(&material.pkcs8).ok()?;
        env.set_object_array_element(&array, 0, certificate).ok()?;
        env.set_object_array_element(&array, 1, key).ok()?;
        Some(array)
    };
    make(&mut env).unwrap_or_else(|| JObjectArray::from(JObject::null()))
}
