use super::*;
use crate::vectors_dir::load;
use serde::de::DeserializeOwned;

fn round_trip<T: Serialize + DeserializeOwned>(json: &str) {
    let original: Value = serde_json::from_str(json).expect("vector is JSON");
    let parsed: T = serde_json::from_str(json).expect("vector decodes into the model");
    assert_eq!(serde_json::to_value(&parsed).expect("model encodes"), original);
}

#[test]
fn the_host_stopped_frame_is_an_error_with_the_code_clients_must_not_retry_on() {
    let frame = ErrorPayload::host_stopped_frame();
    assert_eq!(frame.kind, MessageKind::Error);
    let payload: ErrorPayload = serde_json::from_slice(&frame.payload).expect("the payload decodes");
    assert_eq!(payload.code, "hostStopped");
}

#[test]
fn every_handshake_vector_round_trips_through_its_model() {
    type VectorCheck = fn(&str);
    let table: [(&str, VectorCheck); 10] = [
        ("clientHello", round_trip::<ClientHello>),
        ("serverHello", round_trip::<ServerHello>),
        ("pairCommit", round_trip::<PairingCommit>),
        ("pairReveal", round_trip::<PairingReveal>),
        ("pairConfirm", round_trip::<PairConfirm>),
        ("pairResult", round_trip::<PairResult>),
        ("ping", round_trip::<PingPayload>),
        ("error", round_trip::<ErrorPayload>),
        ("videoKey", round_trip::<VideoKeyGrant>),
        ("videoTransport", round_trip::<VideoTransportRequest>),
    ];
    let cases = load("messages.json")["cases"].as_array().expect("cases array").clone();
    for (prefix, check) in table {
        let matching: Vec<&Value> = cases
            .iter()
            .filter(|case| case["name"].as_str().is_some_and(|name| name.starts_with(prefix)))
            .collect();
        assert!(!matching.is_empty(), "no vector named {prefix}");
        for case in matching {
            check(case["json"].as_str().expect("json text"));
        }
    }
}

#[test]
fn missing_optional_hello_fields_decode_as_none() {
    let hello: ClientHello = serde_json::from_str(r#"{"clientID":"c","clientName":"p","protocolVersion":20,"wantsPairing":false}"#).unwrap();
    assert_eq!(hello.lost_pairing, None);
    assert_eq!(hello.resume_source, None);

    let server: ServerHello = serde_json::from_str(r#"{"serverID":"s","hostName":"h","protocolVersion":20,"alreadyPaired":true}"#).unwrap();
    assert_eq!(server.pushes_terminal_alerts_while_connected, None);
    assert_eq!(server.mac_addresses, None);
    assert_eq!(server.agent_chat_agents, None);
}

#[test]
fn a_hello_from_before_the_skipping_field_still_decodes_and_reads_as_not_skipping() {
    let hello: ClientHello = serde_json::from_str(r#"{"clientID":"c","clientName":"p","protocolVersion":21,"wantsPairing":false}"#).unwrap();
    assert_eq!(hello.skips_unknown_messages, None);
    assert!(!serde_json::to_string(&hello).unwrap().contains("skipsUnknownMessages"));

    let server: ServerHello = serde_json::from_str(r#"{"serverID":"s","hostName":"h","protocolVersion":21,"alreadyPaired":true}"#).unwrap();
    assert_eq!(server.skips_unknown_messages, None);
    assert!(!serde_json::to_string(&server).unwrap().contains("skipsUnknownMessages"));
}

#[test]
fn the_skipping_field_survives_the_wire_on_both_hellos() {
    round_trip::<ClientHello>(r#"{"clientID":"c","clientName":"p","protocolVersion":21,"wantsPairing":false,"skipsUnknownMessages":true}"#);
    round_trip::<ServerHello>(r#"{"serverID":"s","hostName":"h","protocolVersion":21,"alreadyPaired":true,"skipsUnknownMessages":true}"#);

    let server: ServerHello =
        serde_json::from_str(r#"{"serverID":"s","hostName":"h","protocolVersion":21,"alreadyPaired":true,"skipsUnknownMessages":false}"#).unwrap();
    assert_eq!(server.skips_unknown_messages, Some(false));
    let client = ClientHello { skips_unknown_messages: Some(true), ..ClientHello::default() };
    assert_eq!(serde_json::to_value(&client).unwrap()["skipsUnknownMessages"], true);
}

#[test]
fn a_hello_with_the_platform_and_codec_list_round_trips() {
    let json = r#"{"clientID":"c","clientName":"p","protocolVersion":20,"wantsPairing":false,"clientPlatform":"android","videoCodecs":["h264","hevc"]}"#;
    let hello: ClientHello = serde_json::from_str(json).unwrap();
    assert_eq!(hello.client_platform.as_deref(), Some("android"));
    assert_eq!(hello.video_codecs, Some(vec!["h264".to_owned(), "hevc".to_owned()]));
    assert_eq!(serde_json::to_value(&hello).unwrap(), serde_json::from_str::<Value>(json).unwrap());
}

#[test]
fn a_hello_from_an_older_client_has_no_platform_or_codec_list() {
    let json = r#"{"clientID":"c","clientName":"p","protocolVersion":20,"wantsPairing":false}"#;
    let hello: ClientHello = serde_json::from_str(json).unwrap();
    assert_eq!(hello.client_platform, None);
    assert_eq!(hello.video_codecs, None);
}

#[test]
fn a_server_hello_carries_the_host_platform_when_it_is_set() {
    let json = r#"{"serverID":"s","hostName":"h","protocolVersion":20,"alreadyPaired":false,"hostPlatform":"windows"}"#;
    let server: ServerHello = serde_json::from_str(json).unwrap();
    assert_eq!(server.host_platform.as_deref(), Some("windows"));
    assert_eq!(serde_json::to_value(&server).unwrap(), serde_json::from_str::<Value>(json).unwrap());
}

#[test]
fn the_host_version_build_and_system_survive_the_wire() {
    let json = r#"{"serverID":"s","hostName":"h","protocolVersion":21,"alreadyPaired":true,"hostAppVersion":"1.4.2","hostAppBuild":"87","hostSystemVersion":"10.0.22631"}"#;
    let server: ServerHello = serde_json::from_str(json).unwrap();
    assert_eq!(server.host_app_version.as_deref(), Some("1.4.2"));
    assert_eq!(server.host_app_build.as_deref(), Some("87"));
    assert_eq!(server.host_system_version.as_deref(), Some("10.0.22631"));
    assert_eq!(serde_json::to_value(&server).unwrap(), serde_json::from_str::<Value>(json).unwrap());
}

#[test]
fn a_hello_without_the_host_build_fields_sends_no_keys_for_them() {
    let server = ServerHello { server_id: "s".into(), host_name: "h".into(), protocol_version: 21, already_paired: true, ..ServerHello::default() };
    let json = serde_json::to_string(&server).unwrap();
    assert!(!json.contains("hostApp") && !json.contains("hostSystem"), "{json}");
}

#[test]
fn the_capability_flags_the_apple_client_reads_use_apple_names() {
    let json = r#"{"serverID":"s","hostName":"h","protocolVersion":21,"alreadyPaired":true,"supportsVirtualDisplayManagement":true,"supportsDirectInput":true,"supportsStreams":true,"answersPathPings":true,"acceptsClientCandidates":true}"#;
    let server: ServerHello = serde_json::from_str(json).unwrap();
    assert_eq!(
        [server.supports_virtual_display_management, server.supports_direct_input, server.supports_streams, server.answers_path_pings, server.accepts_client_candidates],
        [Some(true); 5]
    );
    assert_eq!(serde_json::to_value(&server).unwrap(), serde_json::from_str::<Value>(json).unwrap());
}

#[test]
fn a_client_hello_carries_the_capability_flags_the_apple_host_reads() {
    let json = r#"{"clientID":"c","clientName":"p","protocolVersion":21,"wantsPairing":false,"takesOver":true,"supportsDirectCandidates":true,"supportsStreams":false,"sessionRef":"r","supportsFrontmostApp":true,"readsAgentThinking":true,"readsWallpaper":true,"acceptsFileOffers":true}"#;
    let hello: ClientHello = serde_json::from_str(json).unwrap();
    assert_eq!(hello.reads_wallpaper, Some(true));
    assert_eq!(hello.accepts_file_offers, Some(true));
    assert_eq!(hello.session_ref.as_deref(), Some("r"));
    assert_eq!(serde_json::to_value(&hello).unwrap(), serde_json::from_str::<Value>(json).unwrap());
}

#[test]
fn unset_optional_fields_are_absent_when_serialised() {
    let hello = ClientHello {
        client_id: "c".into(),
        client_name: "p".into(),
        protocol_version: 20,
        wants_pairing: false,
        resume_source: None,
        lost_pairing: None,
        ..ClientHello::default()
    };
    let value = serde_json::to_value(&hello).unwrap();
    let keys: Vec<&str> = value.as_object().unwrap().keys().map(String::as_str).collect();
    assert_eq!(keys.len(), 4, "only the required keys are written: {keys:?}");
    assert!(value.get("lostPairing").is_none());

    let server = ServerHello {
        server_id: "s".into(),
        host_name: "h".into(),
        protocol_version: 20,
        already_paired: true,
        mac_addresses: None,
        pushes_terminal_alerts_while_connected: None,
        agent_chat_agents: None,
        host_platform: None,
        ..ServerHello::default()
    };
    let value = serde_json::to_value(&server).unwrap();
    assert_eq!(value.as_object().unwrap().len(), 4);
}

#[test]
fn client_state_is_kind_0x23_with_a_background_flag() {
    assert_eq!(MessageKind::from_byte(0x23), Some(MessageKind::ClientState));
    assert_eq!(serde_json::to_string(&ClientStatePayload { background: true }).unwrap(), r#"{"background":true}"#);
    let parsed: ClientStatePayload = serde_json::from_str(r#"{"background":false,"later":1}"#).unwrap();
    assert!(!parsed.background);
}

#[test]
fn a_pinned_key_is_trusted_unless_the_phone_lost_the_pin() {
    assert!(ClientHello::host_treats_as_paired(true, None));
    assert!(ClientHello::host_treats_as_paired(true, Some(false)));
    assert!(!ClientHello::host_treats_as_paired(true, Some(true)));
    assert!(!ClientHello::host_treats_as_paired(false, None));
    assert!(!ClientHello::host_treats_as_paired(false, Some(false)));
    assert!(!ClientHello::host_treats_as_paired(false, Some(true)));
}

#[test]
fn a_hello_that_does_not_mention_quitting_apps_reads_as_no() {
    let json = r#"{"serverID":"a","hostName":"b","protocolVersion":1,"alreadyPaired":true}"#;
    let server: ServerHello = serde_json::from_str(json).unwrap();
    assert_eq!(server.quits_applications, None);
    assert!(!serde_json::to_string(&server).unwrap().contains("quitsApplications"));
}

#[test]
fn the_quit_capability_uses_the_apple_name() {
    let json = r#"{"serverID":"a","hostName":"b","protocolVersion":21,"alreadyPaired":true,"quitsApplications":true}"#;
    let server: ServerHello = serde_json::from_str(json).unwrap();
    assert_eq!(server.quits_applications, Some(true));
    assert_eq!(serde_json::to_value(&server).unwrap(), serde_json::from_str::<Value>(json).unwrap());
}

#[test]
fn a_notice_carries_the_prompt_words_and_display_under_the_apple_keys() {
    let json = r#"{"message":"m","code":"promptOutsidePicture","promptDisplayID":3,"promptText":"Allow this app to make changes?"}"#;
    let notice: NoticePayload = serde_json::from_str(json).unwrap();
    assert_eq!(notice.prompt_display_id, Some(3));
    assert_eq!(notice.prompt_text.as_deref(), Some("Allow this app to make changes?"));
    assert_eq!(serde_json::to_value(&notice).unwrap(), serde_json::from_str::<Value>(json).unwrap());
}

#[test]
fn a_notice_without_prompt_fields_writes_no_keys_for_them() {
    let notice = NoticePayload { message: Some("m".into()), ..NoticePayload::default() };
    let json = serde_json::to_string(&notice).unwrap();
    assert!(!json.contains("prompt"), "{json}");
}

#[test]
fn the_unpair_capability_uses_the_apple_name_and_is_left_out_when_unset() {
    let json = r#"{"serverID":"a","hostName":"b","protocolVersion":21,"alreadyPaired":true,"unpairsOnRequest":true}"#;
    let server: ServerHello = serde_json::from_str(json).unwrap();
    assert_eq!(server.unpairs_on_request, Some(true));
    assert_eq!(serde_json::to_value(&server).unwrap(), serde_json::from_str::<Value>(json).unwrap());
    assert!(!serde_json::to_string(&ServerHello::default()).unwrap().contains("unpairsOnRequest"));
}
