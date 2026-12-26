#!/usr/bin/python3
"""Writes the .DS_Store of a mounted disk image: how Finder shows its window.
Finder itself is not asked, so no window opens on this Mac while a release is being made.

  dmg-layout.py <volume> <picture inside it> <width> <height> <icon size> <text size> <name=x,y> ...

Width and height are what is seen of the picture; x and y are the middle of an icon in it."""
import ctypes, plistlib, struct, sys

core = ctypes.CDLL("/System/Library/Frameworks/CoreServices.framework/CoreServices")
P, L = ctypes.c_void_p, ctypes.c_long


def function(name, result, *arguments):
    f = getattr(core, name)
    f.restype, f.argtypes = result, arguments
    return f


def alias(path):
    """How Finder of every version remembers the picture."""
    ref, handle = ctypes.create_string_buffer(80), P()
    if function("FSPathMakeRef", ctypes.c_int32, ctypes.c_char_p, P, P)(path.encode(), ref, None):
        sys.exit(f"no picture at {path}")
    if function("FSNewAlias", ctypes.c_int16, P, P, ctypes.POINTER(P))(None, ref, ctypes.byref(handle)):
        sys.exit("no alias")
    size = function("GetAliasSize", L, P)(handle)
    return ctypes.string_at(ctypes.cast(handle, ctypes.POINTER(P))[0], size)


def bookmark(path):
    """How newer ones do."""
    raw = path.encode()
    url = function("CFURLCreateFromFileSystemRepresentation", P, P, ctypes.c_char_p, L, ctypes.c_bool)(None, raw, len(raw), False)
    data = function("CFURLCreateBookmarkData", P, P, P, ctypes.c_ulong, P, P, P)(None, url, 1 << 10, None, None, None)
    if not data:
        sys.exit("no bookmark")
    return ctypes.string_at(function("CFDataGetBytePtr", P, P)(data), function("CFDataGetLength", L, P)(data))


def store(records):
    """The file format of .DS_Store with a single page of records."""
    def blob(data): return b"blob" + struct.pack(">I", len(data)) + data
    page = struct.pack(">II", 0, len(records))
    for name, code, value in sorted(records, key=lambda r: (r[0].lower(), r[1])):
        utf16 = name.encode("utf-16-be")
        page += struct.pack(">I", len(utf16) // 2) + utf16 + code
        page += value if value[:4] in (b"long", b"type") else blob(value)
    if len(page) > 4096:
        sys.exit("the layout does not fit one page")

    # Blocks are powers of two; an address holds the place and, in its low five bits, the power.
    tree = struct.pack(">5I", 2, 0, len(records), 1, 4096)
    addresses = [2048 | 11, 32 | 5, 4096 | 12]
    root = struct.pack(">II", 3, 0) + struct.pack(">256I", *addresses, *[0] * 253)
    root += struct.pack(">I", 1) + b"\x04DSDB" + struct.pack(">I", 1)
    free = {power: 1 << power for power in (6, 7, 8, 9, 10, *range(13, 31))}
    for power in range(32):
        root += struct.pack(">II", 1, free[power]) if power in free else struct.pack(">I", 0)
    file = bytearray(4 + 8192)
    file[0:36] = struct.pack(">I4sIII", 1, b"Bud1", 2048, 2048, 2048) + bytes.fromhex("0000100c000000870000200b00000000")
    for place, data in ((32, tree), (2048, root), (4096, page)):
        file[4 + place:4 + place + len(data)] = data
    return bytes(file)


volume, picture, width, height, icon, text = sys.argv[1], sys.argv[2], *map(int, sys.argv[3:7])
# The title bar belongs to the window too: 32 points since macOS 26. Before that it was 28, so the picture is a little taller than what is seen.
bounds = f"{{{{400, 300}}, {{{width}, {height + 32}}}}}"
window = dict(WindowBounds=bounds, ShowSidebar=False, ContainerShowSidebar=False, ShowToolbar=False, ShowTabView=False,
              ShowStatusBar=False, ShowPathbar=False, PreviewPaneVisibility=False, SidebarWidth=0)
view = dict(viewOptionsVersion=1, arrangeBy="none", iconSize=float(icon), textSize=float(text), labelOnBottom=True,
            showIconPreview=False, showItemInfo=False, gridSpacing=100.0, gridOffsetX=0.0, gridOffsetY=0.0,
            backgroundType=2, backgroundColorRed=1.0, backgroundColorGreen=1.0, backgroundColorBlue=1.0,
            backgroundImageAlias=alias(f"{volume}/{picture}"))
binary = dict(fmt=plistlib.FMT_BINARY)
records = [(".", b"bwsp", plistlib.dumps(window, **binary)), (".", b"icvp", plistlib.dumps(view, **binary)),
           (".", b"icvl", b"typeicnv"), (".", b"pBBk", bookmark(f"{volume}/{picture}")), (".", b"vSrn", b"long" + struct.pack(">I", 1))]
for item in sys.argv[7:]:
    name, place = item.split("=")
    x, y = map(int, place.split(","))
    records.append((name, b"Iloc", struct.pack(">II", x, y) + bytes.fromhex("ffffffffffff0000")))
with open(f"{volume}/.DS_Store", "wb") as out:
    out.write(store(records))
