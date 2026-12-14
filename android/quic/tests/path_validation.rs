use std::net::SocketAddr;

use peering_quic::config::Identity;
use peering_quic::connection::{random_connection_id, Connection};
use peering_quic::testing::make;

fn pump(client: &mut Connection, server: &mut Connection) {
    for _ in 0..1000 {
        let mut moved = false;
        while let Some(mut packet) = client.poll_send() {
            moved = true;
            let _ = server.receive(&mut packet.bytes, packet.from, packet.to);
        }
        while let Some(mut packet) = server.poll_send() {
            moved = true;
            let _ = client.receive(&mut packet.bytes, packet.from, packet.to);
        }
        if !moved {
            return;
        }
    }
}

#[test]
fn a_client_that_moves_to_a_new_local_address_has_that_path_validated_once_the_server_answers() {
    let (phone, host) = (make("phone"), make("host"));
    let first: SocketAddr = "10.0.0.2:40000".parse().unwrap();
    let second: SocketAddr = "10.0.1.2:40001".parse().unwrap();
    let server_address: SocketAddr = "10.0.0.1:51515".parse().unwrap();
    let mut client_config = Identity::from_x963(&phone.certificate, &phone.x963).unwrap().quic_config().unwrap();
    let mut server_config = Identity::from_x963(&host.certificate, &host.x963).unwrap().quic_config().unwrap();
    let mut client = Connection::connect(first, server_address, &mut client_config).unwrap();
    let mut server = Connection::accept(random_connection_id().unwrap(), None, server_address, first, &mut server_config).unwrap();
    pump(&mut client, &mut server);
    assert!(client.is_established());
    client.top_up_spare_connection_ids();
    server.top_up_spare_connection_ids();
    pump(&mut client, &mut server);

    client.migrate_source(second).unwrap();
    let _ = client.probe_path(second, server_address);
    assert!(!client.is_path_validated(second, server_address));
    pump(&mut client, &mut server);

    assert!(client.is_path_validated(second, server_address));
}
