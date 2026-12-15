#!/usr/bin/env python3
"""Build and check Max for Live devices.

Each device has one source file, devices/<Name>.json. That file IS the Max
patcher (the same JSON Max saves). This tool checks it, then writes
devices/<Name>.amxd: a 32 byte header, the source text, and a newline plus a
zero byte. Nothing else is added, so the Windows tool (build.ps1) writes the
exact same bytes.

Use (from the project folder):
  python3 tools/build.py                       check and build every device
  python3 tools/build.py "devices/Name.json"   check and build one device
  python3 tools/build.py check                 check every device and that each
                                               .amxd matches its source
  python3 tools/build.py verify "file.amxd"    check a finished .amxd file
  python3 tools/build.py test                  run the self tests

Needs only Python 3 (Apple's Command Line Tools are enough). No packages.
"""

import json
import os
import re
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TABLE = json.load(open(os.path.join(ROOT, "tools", "objects.json"), encoding="utf-8"))
DEVICES = os.path.join(ROOT, "devices")


class Problems(object):
    def __init__(self):
        self.items = []

    def add(self, code, message):
        self.items.append((code, message))

    def codes(self):
        return [c for c, _ in self.items]


# ---------------------------------------------------------------- bytes

def normalize(raw):
    """Source bytes -> the patcher text that goes inside the .amxd.

    Drops a UTF-8 BOM, turns Windows line endings into plain newlines and
    trims whitespace at the end. Returns (bytes or None, problem or None).
    """
    if raw[:3] == b"\xef\xbb\xbf":
        raw = raw[3:]
    for i, byte in enumerate(bytearray(raw)):
        if byte > 127:
            line = raw[:i].count(b"\n") + 1
            return None, ("E_ASCII", "line %d has a character that is not plain ASCII. "
                          "Use plain letters, or write it as \\u00e9 style escapes." % line)
    raw = raw.replace(b"\r", b"")
    raw = raw.rstrip(b" \t\n")
    return raw, None


def header(type_code, body_len):
    return (b"ampf" + struct.pack("<I", 4) + type_code.encode("ascii") +
            b"meta" + struct.pack("<I", 4) + struct.pack("<I", 0) +
            b"ptch" + struct.pack("<I", body_len))


def wrap(text, type_code):
    body = text + b"\n\x00"
    return header(type_code, len(body)) + body


# ---------------------------------------------------------------- object table

def words_of(text):
    """Split box text into words. Text in double quotes is one word."""
    return re.findall(r'"(?:[^"\\]|\\.)*"|\S+', text)


def args_of(text):
    words = words_of(text)
    name = words[0] if words else ""
    args = []
    for w in words[1:]:
        if w.startswith("@"):
            break
        args.append(w)
    return name, args


def as_int(word, fallback):
    try:
        return int(float(word))
    except ValueError:
        return fallback


def expected_counts(box):
    """(inlets, outlets, outlet types) for a box, or (None, message)."""
    cls = box.get("maxclass")
    if cls in TABLE["boxes"]:
        e = TABLE["boxes"][cls]
        return (e["in"], e["out"], e["types"]), None
    if cls != "newobj":
        return None, "maxclass '%s' is not in tools/objects.json" % cls
    text = box.get("text")
    if not isinstance(text, str) or not text.strip():
        return None, "object box has no text"
    name, args = args_of(text)
    entry = TABLE["objects"].get(name)
    if entry is None:
        return None, "'%s' is not in tools/objects.json" % name
    if "rule" not in entry:
        return (entry["in"], entry["out"], entry["types"]), None
    rule = entry["rule"]
    n = len(args)
    if rule == "trigger":
        if n == 0:
            return None, "'%s' needs letters after it, for example 't b i'" % name
        names = {"b": "bang", "i": "int", "f": "float"}
        return (1, n, [names.get(a, "") for a in args]), None
    if rule == "makenote":
        if n >= 3:
            return (4, 3, ["float", "float", "int"]), None
        return (3, 2, ["float", "float"]), None
    if rule == "pack":
        k = n if n > 0 else 2
        return (k, 1, [""]), None
    if rule == "unpack":
        k = n if n > 0 else 2
        return (1, k, [""] * k), None
    if rule == "select":
        k = n + 1 if n > 0 else 2
        return (k, k, [""] * k), None
    if rule == "gate":
        k = as_int(args[0], 1) if n > 0 else 1
        return (2, k, [""] * k), None
    if rule == "switch":
        k = as_int(args[0], 2) if n > 0 else 2
        return (k + 1, 1, [""]), None
    if rule == "expr":
        found = [int(m) for m in re.findall(r"\$[ifs](\d+)", text)]
        k = max(found) if found else 1
        return (k, 1, [""]), None
    if rule == "tapout":
        k = n if n > 0 else 1
        return (k, k, ["signal"] * k), None
    if rule == "selector":
        k = as_int(args[0], 1) if n > 0 else 1
        return (k + 1, 1, ["signal"]), None
    if rule == "signalgate":
        k = as_int(args[0], 1) if n > 0 else 1
        return (2, k, ["signal"] * k), None
    return None, "unknown rule '%s' in tools/objects.json" % rule


# ---------------------------------------------------------------- checks

def is_num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def check_param(box, p, longnames):
    bid = box["id"]
    vo = (box.get("saved_attribute_attributes") or {}).get("valueof")
    if box.get("parameter_enable") != 1 or not isinstance(vo, dict):
        p.add("E_PARAM", "'%s' (%s) needs \"parameter_enable\": 1 and a "
              "saved_attribute_attributes.valueof block, or Live cannot save or automate it"
              % (bid, box["maxclass"]))
        return
    longname = vo.get("parameter_longname")
    short = vo.get("parameter_shortname")
    if not isinstance(longname, str) or not longname.strip():
        p.add("E_PARAM", "'%s' has no parameter_longname (the name Live shows for automation)" % bid)
    elif longname in longnames:
        p.add("E_PARAM", "two controls are both named '%s'. Each parameter_longname must be different" % longname)
    else:
        longnames.add(longname)
    if not isinstance(short, str) or not short.strip():
        p.add("E_PARAM", "'%s' has no parameter_shortname (the label on the device)" % bid)
    elif len(short) > TABLE["max_short_name"]:
        p.add("E_PARAM", "'%s' label '%s' is longer than %d characters"
              % (bid, short, TABLE["max_short_name"]))
    ptype = vo.get("parameter_type")
    if ptype not in (0, 1, 2):
        p.add("E_PARAM", "'%s' parameter_type must be 0 (decimal), 1 (whole number) or 2 (list of choices)" % bid)
        return
    init = vo.get("parameter_initial")
    if vo.get("parameter_initial_enable") != 1 or not isinstance(init, list) or len(init) != 1 or not is_num(init[0]):
        p.add("E_PARAM", "'%s' needs \"parameter_initial_enable\": 1 and \"parameter_initial\": [a number] (its default)" % bid)
        return
    if ptype == 2:
        enum = vo.get("parameter_enum")
        if not isinstance(enum, list) or len(enum) == 0:
            p.add("E_PARAM", "'%s' is a list of choices but has no parameter_enum" % bid)
            return
        if init[0] < 0 or init[0] > len(enum) - 1:
            p.add("E_PARAM", "'%s' default %s is not one of the %d choices (0 to %d)"
                  % (bid, init[0], len(enum), len(enum) - 1))
        return
    lo, hi = vo.get("parameter_mmin"), vo.get("parameter_mmax")
    if not is_num(lo) or not is_num(hi):
        p.add("E_PARAM", "'%s' needs a number for parameter_mmin and parameter_mmax (its range)" % bid)
        return
    if lo >= hi:
        p.add("E_PARAM", "'%s' range is empty: parameter_mmin %s is not below parameter_mmax %s" % (bid, lo, hi))
    elif init[0] < lo or init[0] > hi:
        p.add("E_PARAM", "'%s' default %s is outside its range %s to %s" % (bid, init[0], lo, hi))


def check_patcher(text):
    """Check patcher JSON text. Returns (Problems, parsed or None, type code or None)."""
    p = Problems()
    try:
        doc = json.loads(text.decode("ascii"))
    except ValueError as err:
        p.add("E_JSON", "the file is not valid JSON: %s" % err)
        return p, None, None
    patcher = doc.get("patcher") if isinstance(doc, dict) else None
    if not isinstance(patcher, dict) or not isinstance(patcher.get("boxes"), list) or not isinstance(patcher.get("lines"), list):
        p.add("E_TOP", "the file must be {\"patcher\": {... \"boxes\": [...], \"lines\": [...] ...}}")
        return p, None, None

    project = patcher.get("project")
    amxdtype = project.get("amxdtype") if isinstance(project, dict) else None
    tinfo = TABLE["types"].get(str(amxdtype))
    if tinfo is None:
        p.add("E_TYPE", "patcher.project.amxdtype must be 1835887981 (MIDI effect), "
              "1633771873 (audio effect) or 1768515945 (instrument)")
        return p, None, None
    code = tinfo["code"]

    # device view
    width = patcher.get("devicewidth")
    if patcher.get("openinpresentation") != 1:
        p.add("E_DEVICE", "\"openinpresentation\" must be 1 so Live shows the device view")
    if not is_num(width) or width <= 0 or width > TABLE["max_device_width"]:
        p.add("E_DEVICE", "\"devicewidth\" must be a number above 0 and at most %d" % TABLE["max_device_width"])
        width = None

    boxes = {}
    order = []
    for item in patcher["boxes"]:
        box = item.get("box") if isinstance(item, dict) else None
        if not isinstance(box, dict) or not isinstance(box.get("id"), str) or not box["id"]:
            p.add("E_ID", "every entry in boxes must be {\"box\": {\"id\": \"some-name\", ...}}")
            continue
        if box["id"] in boxes:
            p.add("E_ID_DUP", "two boxes share the id '%s'. Every id must be different" % box["id"])
            continue
        boxes[box["id"]] = box
        order.append(box)

    counts = {}
    longnames = set()
    shown = []
    for box in order:
        bid = box["id"]
        if "patcher" in box:
            p.add("E_SUBPATCHER", "'%s' contains a sub-patcher. Keep the whole device in one flat patcher" % bid)
        exp, why = expected_counts(box)
        if exp is None:
            p.add("E_UNKNOWN_OBJECT", "'%s': %s" % (bid, why))
            continue
        ins, outs, types = exp
        counts[bid] = (ins, outs, types)
        if box.get("numinlets") != ins or box.get("numoutlets") != outs:
            p.add("E_COUNTS", "'%s' (%s) must have \"numinlets\": %d and \"numoutlets\": %d"
                  % (bid, box.get("text", box.get("maxclass")), ins, outs))
        ot = box.get("outlettype")
        if ot is not None and (not isinstance(ot, list) or len(ot) != outs):
            p.add("E_COUNTS", "'%s' outlettype must list %d entries, one per outlet" % (bid, outs))
        rect = box.get("patching_rect")
        if not (isinstance(rect, list) and len(rect) == 4 and all(is_num(v) for v in rect)):
            p.add("E_LAYOUT", "'%s' needs \"patching_rect\": [x, y, width, height]" % bid)
        entry = TABLE["boxes"].get(box.get("maxclass"), {})
        if entry.get("param"):
            check_param(box, p, longnames)
        if box.get("presentation") == 1:
            pr = box.get("presentation_rect")
            if not (isinstance(pr, list) and len(pr) == 4 and all(is_num(v) for v in pr)):
                p.add("E_LAYOUT", "'%s' is shown on the device, so it needs \"presentation_rect\": [x, y, width, height]" % bid)
                continue
            if not box.get("maxclass", "").startswith("live."):
                p.add("E_LAYOUT", "'%s' is shown on the device but is not a live.* object, so it will not follow Live's colours" % bid)
            x, y, w, h = pr
            if x < 0 or y < 0 or y + h > TABLE["device_height"] or (width is not None and x + w > width):
                p.add("E_LAYOUT", "'%s' sits outside the device (width %s, height %d): presentation_rect %s"
                      % (bid, width, TABLE["device_height"], pr))
            shown.append((bid, x, y, w, h))
    for i in range(len(shown)):
        for j in range(i + 1, len(shown)):
            a, b = shown[i], shown[j]
            if a[1] < b[1] + b[3] and b[1] < a[1] + a[3] and a[2] < b[2] + b[4] and b[2] < a[2] + a[4]:
                p.add("E_LAYOUT", "'%s' and '%s' overlap on the device" % (a[0], b[0]))

    # patch cords
    hot = {}
    into = {}
    for item in patcher["lines"]:
        line = item.get("patchline") if isinstance(item, dict) else None
        src = line.get("source") if isinstance(line, dict) else None
        dst = line.get("destination") if isinstance(line, dict) else None
        if not (isinstance(src, list) and isinstance(dst, list) and len(src) == 2 and len(dst) == 2):
            p.add("E_CORD_BOX", "every entry in lines must be {\"patchline\": {\"source\": [id, outlet], \"destination\": [id, inlet]}}")
            continue
        (sid, so), (did, di) = src, dst
        bad = False
        for who in (sid, did):
            if who not in boxes:
                p.add("E_CORD_BOX", "a patch cord connects to '%s', but there is no box with that id" % who)
                bad = True
        if bad or sid not in counts or did not in counts:
            continue
        souts = counts[sid][1]
        dins = counts[did][0]
        if not isinstance(so, int) or so < 0 or so >= souts:
            p.add("E_CORD_PORT", "cord from '%s' outlet %s, but it has %d outlet(s), numbered 0 to %d"
                  % (sid, so, souts, souts - 1))
            continue
        if not isinstance(di, int) or di < 0 or di >= dins:
            p.add("E_CORD_PORT", "cord into '%s' inlet %s, but it has %d inlet(s), numbered 0 to %d"
                  % (did, di, dins, dins - 1))
            continue
        into.setdefault((did, di), []).append(sid)
        if di == 0 and counts[sid][2][so] != "signal":
            hot.setdefault((sid, so), set()).add(did)
    for (sid, so), dests in sorted(hot.items()):
        if len(dests) > 1:
            p.add("E_FANOUT", "'%s' outlet %d goes to the left inlet of %d boxes (%s). The order is not "
                  "defined, so put a trigger (for example 't b b' or 't f f') in between"
                  % (sid, so, len(dests), ", ".join(sorted(dests))))

    # what each kind of device must have
    def find(name):
        return [b for b in order if b.get("maxclass") == "newobj" and args_of(b.get("text", ""))[0] == name]
    kind = tinfo["kind"]
    if code == "mmmm":
        if not find("midiout"):
            p.add("E_IO", "a MIDI effect needs a midiout object to send notes to Live")
        for name in ("plugin~", "plugout~"):
            if find(name):
                p.add("E_IO", "a MIDI effect cannot use %s. Make an audio effect or an instrument instead" % name)
    if code == "aaaa":
        if not find("plugin~"):
            p.add("E_IO", "an audio effect needs plugin~ to get audio from Live")
        for name in ("midiin", "midiout"):
            if find(name):
                p.add("E_IO", "an audio effect cannot use %s" % name)
    if code == "iiii":
        if not find("midiin"):
            p.add("E_IO", "an instrument needs midiin to get notes from Live")
        if find("midiout") or find("plugin~"):
            p.add("E_IO", "an instrument cannot use midiout or plugin~")
    if code in ("aaaa", "iiii"):
        outs = find("plugout~")
        if len(outs) != 1:
            p.add("E_IO", "an %s needs exactly one plugout~ (it has %d)" % (kind, len(outs)))
        for box in outs:
            for inlet in (0, 1):
                if (box["id"], inlet) not in into:
                    p.add("E_IO", "plugout~ inlet %d (%s channel) has no cord, so that side is silent"
                          % (inlet, "left" if inlet == 0 else "right"))
    if code == "iiii":
        for box in find("plugout~"):
            for inlet in (0, 1):
                for sid in into.get((box["id"], inlet), []):
                    src = boxes[sid]
                    name, args = args_of(src.get("text", ""))
                    ok = name == "clip~" and len(args) == 2
                    if ok:
                        try:
                            lo, hi = float(args[0]), float(args[1])
                            ok = -1.0 <= lo < hi <= 1.0
                        except ValueError:
                            ok = False
                    if not ok:
                        p.add("E_SAFETY", "instrument output must come straight from a limiter such as "
                              "'clip~ -0.5 0.5' (numbers between -1 and 1). '%s' feeds plugout~ directly" % sid)
    return p, doc, code


def build_bytes(src_raw):
    text, prob = normalize(src_raw)
    if prob:
        p = Problems()
        p.add(*prob)
        return p, None
    p, _, code = check_patcher(text)
    if p.items:
        return p, None
    return p, wrap(text, code)


def verify_amxd(data):
    p = Problems()
    if len(data) < 34 or data[0:4] != b"ampf" or data[12:16] != b"meta" or data[24:28] != b"ptch":
        p.add("E_HEADER", "this is not a plain .amxd file (the first 32 bytes are wrong)")
        return p
    if struct.unpack("<I", data[4:8])[0] != 4 or struct.unpack("<I", data[16:20])[0] != 4 or struct.unpack("<I", data[20:24])[0] != 0:
        p.add("E_HEADER", "the header fields are not the ones this tool writes")
    code = data[8:12].decode("ascii", "replace")
    size = struct.unpack("<I", data[28:32])[0]
    if size != len(data) - 32:
        p.add("E_SIZE", "the header says the patcher is %d bytes, but %d bytes follow it" % (size, len(data) - 32))
        return p
    body = data[32:]
    if body[-2:] != b"\n\x00":
        p.add("E_SIZE", "the file must end with a newline and a zero byte")
        return p
    text = body[:-2]
    sub, _, found = check_patcher(text)
    p.items.extend(sub.items)
    if found is not None and found != code:
        p.add("E_TYPE", "the header says '%s' but the patcher says '%s'" % (code, found))
    return p


# ---------------------------------------------------------------- commands

def report(name, p):
    for code, msg in p.items:
        print("  %s  %s" % (code, msg))
    if p.items:
        print("FAILED %s (%d problem%s)" % (name, len(p.items), "" if len(p.items) == 1 else "s"))


def sources():
    return sorted(os.path.join(DEVICES, f) for f in os.listdir(DEVICES) if f.endswith(".json"))


def out_path(src):
    return src[:-len(".json")] + ".amxd"


def read(path):
    with open(path, "rb") as fh:
        return fh.read()


def cmd_build(paths):
    failed = 0
    for src in paths:
        name = os.path.basename(src)
        p, data = build_bytes(read(src))
        if data is None:
            report(name, p)
            failed += 1
            continue
        dest = out_path(src)
        with open(dest, "wb") as fh:
            fh.write(data)
        again = verify_amxd(read(dest))
        if again.items:
            report(os.path.basename(dest), again)
            failed += 1
            continue
        print("ok  %s  (%d bytes)" % (os.path.relpath(dest, ROOT), len(data)))
    return 1 if failed else 0


def cmd_check():
    failed = 0
    for src in sources():
        name = os.path.basename(src)
        p, data = build_bytes(read(src))
        if data is None:
            report(name, p)
            failed += 1
            continue
        dest = out_path(src)
        if not os.path.exists(dest) or read(dest) != data:
            print("  E_STALE  %s does not match its source. Build it again." % os.path.basename(dest))
            failed += 1
            continue
        print("ok  %s" % name)
    return 1 if failed else 0


def cmd_verify(path):
    p = verify_amxd(read(path))
    if p.items:
        report(os.path.basename(path), p)
        return 1
    print("ok  %s" % os.path.basename(path))
    return 0


def cmd_test():
    tests = os.path.join(ROOT, "tests")
    cases = json.load(open(os.path.join(tests, "cases.json"), encoding="ascii"))["cases"]
    failed = 0
    for case in cases:
        path = os.path.join(tests, case["file"])
        if path.endswith(".amxd"):
            got = verify_amxd(read(path)).codes()
        else:
            p, _ = build_bytes(read(path))
            got = p.codes()
        if case["expect"] in got:
            print("ok  %s  caught %s" % (case["file"], case["expect"]))
        else:
            print("FAIL  %s  expected %s, got %s" % (case["file"], case["expect"], got or "no problems"))
            failed += 1
    # every example builds, and Windows line endings give the same bytes
    for src in sources():
        raw = read(src)
        p, data = build_bytes(raw)
        p2, data2 = build_bytes(raw.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n"))
        if data is None or data != data2:
            print("FAIL  %s  does not build the same way with Windows line endings" % os.path.basename(src))
            failed += 1
        else:
            print("ok  %s  builds, same bytes with Windows line endings" % os.path.basename(src))
    print("%d problem%s" % (failed, "" if failed == 1 else "s"))
    return 1 if failed else 0


def main(argv):
    if not argv:
        return cmd_build(sources())
    if argv[0] == "check" and len(argv) == 1:
        return cmd_check()
    if argv[0] == "test" and len(argv) == 1:
        return cmd_test()
    if argv[0] == "verify" and len(argv) == 2:
        return cmd_verify(argv[1])
    if all(a.endswith(".json") for a in argv):
        return cmd_build(argv)
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
