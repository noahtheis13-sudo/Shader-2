use std::io::{self, Cursor, Read, Write};

pub const MAX_VARINT_BYTES: usize = 5;

pub fn write_varint(mut value: i32, out: &mut Vec<u8>) {
    loop {
        let mut byte = (value & 0x7F) as u8;
        value = (value as u32 >> 7) as i32;
        if value != 0 {
            byte |= 0x80;
        }
        out.push(byte);
        if value == 0 {
            break;
        }
    }
}

pub fn read_varint(cursor: &mut Cursor<&[u8]>) -> io::Result<i32> {
    let mut result = 0i32;
    for i in 0..MAX_VARINT_BYTES {
        let mut buf = [0u8; 1];
        cursor.read_exact(&mut buf)?;
        let byte = buf[0];
        result |= ((byte & 0x7F) as i32) << (7 * i);
        if byte & 0x80 == 0 {
            return Ok(result);
        }
    }
    Err(io::Error::new(
        io::ErrorKind::InvalidData,
        "varint too long",
    ))
}

pub fn write_varlong(mut value: i64, out: &mut Vec<u8>) {
    loop {
        let mut byte = (value & 0x7F) as u8;
        value = (value as u64 >> 7) as i64;
        if value != 0 {
            byte |= 0x80;
        }
        out.push(byte);
        if value == 0 {
            break;
        }
    }
}

pub fn read_varlong(cursor: &mut Cursor<&[u8]>) -> io::Result<i64> {
    let mut result = 0i64;
    for i in 0..10 {
        let mut buf = [0u8; 1];
        cursor.read_exact(&mut buf)?;
        let byte = buf[0];
        result |= ((byte & 0x7F) as i64) << (7 * i);
        if byte & 0x80 == 0 {
            return Ok(result);
        }
    }
    Err(io::Error::new(
        io::ErrorKind::InvalidData,
        "varlong too long",
    ))
}

pub fn write_string(s: &str, out: &mut Vec<u8>) {
    write_varint(s.len() as i32, out);
    out.extend_from_slice(s.as_bytes());
}

pub fn read_string(cursor: &mut Cursor<&[u8]>) -> io::Result<String> {
    let len = read_varint(cursor)?;
    if len < 0 {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "negative string length",
        ));
    }
    let mut buf = vec![0u8; len as usize];
    cursor.read_exact(&mut buf)?;
    String::from_utf8(buf).map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))
}

pub fn write_packet(packet_id: i32, payload: &[u8]) -> Vec<u8> {
    let mut body = Vec::with_capacity(5 + payload.len());
    write_varint(packet_id, &mut body);
    body.extend_from_slice(payload);
    let mut out = Vec::with_capacity(body.len() + 5);
    write_varint(body.len() as i32, &mut out);
    out.extend_from_slice(&body);
    out
}

/// Cursor-based packet reader: advances `cursor` past the packet.
pub fn read_packet_at(cursor: &mut Cursor<&[u8]>) -> io::Result<(i32, Vec<u8>)> {
    let len = read_varint(cursor)?;
    if len < 0 {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "negative packet length",
        ));
    }
    let body_len = len as usize;
    let pos = cursor.position() as usize;
    let data = cursor.get_ref();
    if pos + body_len > data.len() {
        return Err(io::Error::new(
            io::ErrorKind::UnexpectedEof,
            "truncated packet",
        ));
    }
    let body = &data[pos..pos + body_len];
    cursor.set_position((pos + body_len) as u64);
    let mut body_cursor = Cursor::new(body);
    let id = read_varint(&mut body_cursor)?;
    let payload = body[body_cursor.position() as usize..].to_vec();
    Ok((id, payload))
}

pub fn read_packet(data: &[u8]) -> io::Result<(i32, Vec<u8>)> {
    let mut cursor = Cursor::new(data);
    let len = read_varint(&mut cursor)?;
    if len < 0 {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "negative packet length",
        ));
    }
    let body_len = len as usize;
    let pos = cursor.position() as usize;
    if pos + body_len > data.len() {
        return Err(io::Error::new(
            io::ErrorKind::UnexpectedEof,
            "truncated packet",
        ));
    }
    let body = &data[pos..pos + body_len];
    let mut body_cursor = Cursor::new(body);
    let id = read_varint(&mut body_cursor)?;
    let payload = body[body_cursor.position() as usize..].to_vec();
    Ok((id, payload))
}

pub fn write_u8(v: u8, out: &mut Vec<u8>) {
    out.write_all(&[v]).unwrap();
}

pub fn write_i32(v: i32, out: &mut Vec<u8>) {
    out.write_all(&v.to_be_bytes()).unwrap();
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn varint_roundtrip() {
        for v in [0, 1, 127, 128, 255, 300, 2147483647, -1, -2147483648] {
            let mut buf = Vec::new();
            write_varint(v, &mut buf);
            assert!(buf.len() <= MAX_VARINT_BYTES);
            let mut c = Cursor::new(&buf[..]);
            assert_eq!(read_varint(&mut c).unwrap(), v, "failed for {}", v);
        }
    }

    #[test]
    fn varint_known_encoding() {
        let mut buf = Vec::new();
        write_varint(300, &mut buf);
        assert_eq!(buf, vec![0xAC, 0x02]);
    }

    #[test]
    fn varlong_roundtrip() {
        for v in [0i64, 127, 128, i64::MAX, -1, i64::MIN] {
            let mut buf = Vec::new();
            write_varlong(v, &mut buf);
            let mut c = Cursor::new(&buf[..]);
            assert_eq!(read_varlong(&mut c).unwrap(), v);
        }
    }

    #[test]
    fn string_roundtrip() {
        let mut buf = Vec::new();
        write_string("RustPerf 26.3", &mut buf);
        let mut c = Cursor::new(&buf[..]);
        assert_eq!(read_string(&mut c).unwrap(), "RustPerf 26.3");
    }

    #[test]
    fn packet_roundtrip() {
        let payload = b"hello world";
        let packet = write_packet(0x2F, payload);
        let (id, body) = read_packet(&packet).unwrap();
        assert_eq!(id, 0x2F);
        assert_eq!(body, payload);
    }

    #[test]
    fn truncated_packet_is_error() {
        let packet = write_packet(1, b"abc");
        assert!(read_packet(&packet[..packet.len() - 2]).is_err());
    }
}

#[cfg(test)]
mod quickcheck_tests {
    use super::*;
    use quickcheck::quickcheck;

    quickcheck! {
        fn qc_varint_roundtrip(v: i32) -> bool {
            let mut buf = Vec::new();
            write_varint(v, &mut buf);
            buf.len() <= MAX_VARINT_BYTES && read_varint(&mut Cursor::new(&buf[..])).unwrap() == v
        }

        fn qc_varlong_roundtrip(v: i64) -> bool {
            let mut buf = Vec::new();
            write_varlong(v, &mut buf);
            read_varlong(&mut Cursor::new(&buf[..])).unwrap() == v
        }

        fn qc_packet_roundtrip(id: i32, payload: Vec<u8>) -> bool {
            let packet = write_packet(id, &payload);
            let (rid, body) = read_packet(&packet).unwrap();
            rid == id && body == payload
        }
    }
}

#[cfg(test)]
mod quickcheck_palette {
    use super::super::palette;
    use quickcheck::quickcheck;

    quickcheck! {
        fn qc_palette_roundtrip(values: Vec<i16>, bits: u8) -> bool {
            let bits = (bits % 16 + 1) as usize;
            let clipped: Vec<i32> = values.iter().map(|&v| (v as i32).rem_euclid(1 << bits)).collect();
            let packed = palette::pack_palette(&clipped, bits);
            palette::unpack_palette(&packed, bits, clipped.len()) == clipped
        }
    }
}

pub const STATE_HANDSHAKING: i32 = 0;
pub const STATE_STATUS: i32 = 1;
pub const STATE_LOGIN: i32 = 2;

/// Write a batch of packets into one buffer: count varint + packets.
/// Fewer syscalls/allocations when flushing many small packets at once.
pub fn write_packet_batch(packets: &[(i32, &[u8])]) -> Vec<u8> {
    let mut out = Vec::new();
    write_varint(packets.len() as i32, &mut out);
    for (id, payload) in packets {
        out.extend_from_slice(&write_packet(*id, payload));
    }
    out
}

/// Read a batch written by [`write_packet_batch`].
pub fn read_packet_batch(data: &[u8]) -> io::Result<Vec<(i32, Vec<u8>)>> {
    let mut cursor = Cursor::new(data);
    let count = read_varint(&mut cursor)?;
    if count < 0 {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "negative batch count",
        ));
    }
    cursor.set_position(0); // rewind; re-read count to find body start
    let _ = read_varint(&mut cursor)?;
    let mut out = Vec::with_capacity(count as usize);
    for _ in 0..count {
        out.push(read_packet_at(&mut cursor)?);
    }
    Ok(out)
}

/// Status protocol: ping (id 0x01) with a random i64 payload.
pub fn build_ping(payload: i64) -> Vec<u8> {
    let mut body = Vec::with_capacity(8);
    body.extend_from_slice(&payload.to_be_bytes());
    write_packet(0x01, &body)
}

/// Pong (id 0x01) echoes the ping payload — used for latency measurement.
pub fn build_pong(payload: i64) -> Vec<u8> {
    build_ping(payload)
}

pub fn build_handshake(protocol: i32, host: &str, port: u16, next_state: i32) -> Vec<u8> {
    let mut payload = Vec::new();
    write_varint(protocol, &mut payload);
    write_string(host, &mut payload);
    payload.extend_from_slice(&port.to_be_bytes());
    write_varint(next_state, &mut payload);
    write_packet(0x00, &payload)
}

pub fn build_status_response(json: &str) -> Vec<u8> {
    let mut payload = Vec::new();
    write_string(json, &mut payload);
    write_packet(0x00, &payload)
}

#[cfg(test)]
mod handshake_tests {
    use super::*;

    #[test]
    fn handshake_roundtrip() {
        let pkt = build_handshake(999, "localhost", 25565, STATE_STATUS);
        let (id, body) = read_packet(&pkt).unwrap();
        assert_eq!(id, 0x00);
        let mut c = Cursor::new(&body[..]);
        assert_eq!(read_varint(&mut c).unwrap(), 999);
        assert_eq!(read_string(&mut c).unwrap(), "localhost");
        let mut port = [0u8; 2];
        c.read_exact(&mut port).unwrap();
        assert_eq!(u16::from_be_bytes(port), 25565);
        assert_eq!(read_varint(&mut c).unwrap(), STATE_STATUS);
    }

    #[test]
    fn status_response_roundtrip() {
        let json = r#"{"version":{"name":"26.3","protocol":999},"players":{"max":20,"online":0}}"#;
        let pkt = build_status_response(json);
        let (id, body) = read_packet(&pkt).unwrap();
        assert_eq!(id, 0x00);
        let mut c = Cursor::new(&body[..]);
        assert_eq!(read_string(&mut c).unwrap(), json);
    }
}

use flate2::{read::DeflateDecoder, write::DeflateEncoder, Compression};

/// Vanilla-style packet compression: if payload >= threshold, prefix with its length + deflate,
/// otherwise prefix with 0 + raw payload.
pub fn compress_packet_payload(payload: &[u8], threshold: usize) -> Vec<u8> {
    let mut out = Vec::new();
    if payload.len() >= threshold {
        write_varint(payload.len() as i32, &mut out);
        let mut enc = DeflateEncoder::new(Vec::new(), Compression::fast());
        enc.write_all(payload).unwrap();
        out.extend_from_slice(&enc.finish().unwrap());
    } else {
        write_varint(0, &mut out);
        out.extend_from_slice(payload);
    }
    out
}

pub fn decompress_packet_payload(data: &[u8]) -> std::io::Result<Vec<u8>> {
    let mut c = Cursor::new(data);
    let len = read_varint(&mut c)?;
    let rest = &data[c.position() as usize..];
    if len == 0 {
        return Ok(rest.to_vec());
    }
    let mut dec = DeflateDecoder::new(rest);
    let mut out = Vec::with_capacity(len as usize);
    dec.read_to_end(&mut out)?;
    Ok(out)
}

#[cfg(test)]
mod compress_tests {
    use super::*;

    #[test]
    fn small_payload_stored_raw() {
        let data = compress_packet_payload(b"hi", 1024);
        assert_eq!(decompress_packet_payload(&data).unwrap(), b"hi");
    }

    #[test]
    fn large_payload_is_deflated() {
        let payload = vec![42u8; 100_000];
        let data = compress_packet_payload(&payload, 256);
        assert!(data.len() < payload.len() / 10);
        assert_eq!(decompress_packet_payload(&data).unwrap(), payload);
    }
}

#[cfg(test)]
mod batch_tests {
    use super::*;

    #[test]
    fn batch_roundtrip() {
        let packets: Vec<(i32, &[u8])> = vec![(1, b"abc"), (2, b""), (7, &[0u8, 255, 1])];
        let buf = write_packet_batch(&packets);
        let back = read_packet_batch(&buf).unwrap();
        assert_eq!(back.len(), 3);
        assert_eq!(back[0], (1, b"abc".to_vec()));
        assert_eq!(back[1], (2, Vec::<u8>::new()));
        assert_eq!(back[2], (7, vec![0u8, 255, 1]));
    }

    #[test]
    fn empty_batch() {
        let buf = write_packet_batch(&[]);
        assert!(read_packet_batch(&buf).unwrap().is_empty());
    }
}

#[cfg(test)]
mod ping_tests {
    use super::*;

    #[test]
    fn ping_pong_roundtrip() {
        let ping = build_ping(-123456789i64);
        let (id, payload) = read_packet(&ping).unwrap();
        assert_eq!(id, 0x01);
        assert_eq!(
            i64::from_be_bytes(payload[..8].try_into().unwrap()),
            -123456789
        );
        let pong = build_pong(-123456789i64);
        assert_eq!(ping, pong, "pong echoes ping payload");
    }
}
