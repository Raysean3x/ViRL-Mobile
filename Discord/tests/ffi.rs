use virldiscord::ffi::*;

fn next(client: *mut VirlDiscord) -> Option<(i32, i32, Vec<u8>)> {
    let mut action = VirlDiscordAction {
        kind: -1,
        socket: -1,
        user: 0,
        lost: 0,
        data: std::ptr::null(),
        length: 0,
    };
    unsafe {
        virl_discord_next(client, &mut action).then(|| {
            let data = std::slice::from_raw_parts(action.data, action.length).to_vec();
            (action.kind, action.socket, data)
        })
    }
}

#[test]
fn speaks_with_the_app() {
    let token = b"secret";
    unsafe {
        let client = virl_discord_new(token.as_ptr(), token.len());
        assert!(next(client).is_none());
        virl_discord_tick(client, 1000);
        let (kind, socket, url) = next(client).unwrap();
        assert_eq!((kind, socket), (0, 0));
        assert_eq!(url, b"wss://gateway.discord.gg/?v=10&encoding=json");
        assert_eq!(next(client).unwrap().0, 8);
        virl_discord_opened(client, 0);
        let hello = br#"{"op":10,"d":{"heartbeat_interval":41250}}"#;
        virl_discord_text(client, 0, hello.as_ptr(), hello.len());
        let (kind, socket, text) = next(client).unwrap();
        assert_eq!((kind, socket), (2, 0));
        assert!(String::from_utf8(text).unwrap().contains("secret"));
        virl_discord_send(client, std::ptr::null(), 0);
        virl_discord_udp(client, std::ptr::null(), 0);
        virl_discord_binary(client, std::ptr::null(), 0);
        virl_discord_set_quiet(client, true, false);
        virl_discord_leave(client);
        virl_discord_free(client);
        virl_discord_free(std::ptr::null_mut());
    }
}
