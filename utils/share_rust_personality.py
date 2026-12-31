import struct
import sys

NAME = b"_rust_eh_personality"
MH_MAGIC_64 = 0xFEEDFACF
LC_SYMTAB = 0x2
N_EXT = 0x01
N_TYPE = 0x0E
N_SECT = 0x0E
N_WEAK_DEF = 0x0080


def main():
    path = sys.argv[1]
    with open(path, "rb") as f:
        data = bytearray(f.read())
    magic, _, _, _, command_count = struct.unpack_from("<5I", data, 0)
    if magic != MH_MAGIC_64:
        sys.exit("Not a 64 bit object")
    offset = 32
    found = 0
    for _ in range(command_count):
        command, size = struct.unpack_from("<2I", data, offset)
        if command == LC_SYMTAB:
            symbols, count, strings, _ = struct.unpack_from("<4I", data, offset + 8)
            for i in range(count):
                entry = symbols + 16 * i
                name, kind, _, description, _ = struct.unpack_from("<IBBHQ", data, entry)
                start = strings + name
                if data[start:data.index(0, start)] != NAME:
                    continue
                if not kind & N_EXT or kind & N_TYPE != N_SECT:
                    continue
                struct.pack_into("<H", data, entry + 6, description | N_WEAK_DEF)
                found += 1
        offset += size
    if found != 1:
        sys.exit(f"Found {found} of {NAME.decode()}")
    with open(path, "wb") as f:
        f.write(data)


main()
