#!/usr/bin/env python3
"""Enumerate removable/internal storage, MTP/PTP phones & cameras, and USB peripherals."""
import json
import os
import re
import subprocess
import sys


def cmd_out(args, timeout=0.8):
    try:
        proc = subprocess.run(args, text=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=timeout)
        return (proc.stdout or "").strip()
    except Exception:
        return ""


def human_size(num):
    if not num or num <= 0:
        return ""
    val = float(num)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if val < 1024.0 or unit == "TB":
            return f"{val:.1f} {unit}" if unit in ("GB", "TB") else f"{int(round(val))} {unit}"
        val /= 1024.0
    return ""


SYSTEM_MOUNTS = {"/", "/efi", "/boot", "/boot/efi", "/home", "/var", "/usr", "[SWAP]"}


def collect_storage():
    raw = cmd_out([
        "lsblk", "-J", "-b", "-o",
        "NAME,PATH,TYPE,SIZE,FSAVAIL,FSUSED,RM,HOTPLUG,MOUNTPOINT,FSTYPE,LABEL,VENDOR,MODEL,TRAN,PKNAME",
    ], 0.8)
    if not raw:
        return []
    try:
        tree = json.loads(raw).get("blockdevices", [])
    except Exception:
        return []

    items = []

    def walk(node, parent_tran="", parent_rm=False, parent_hp=False, parent_model="", parent_vendor=""):
        ntype = node.get("type") or ""
        tran = (node.get("tran") or parent_tran or "").lower()
        rm = bool(node.get("rm")) or parent_rm
        hp = bool(node.get("hotplug")) or parent_hp
        model = (node.get("model") or parent_model or "").strip()
        vendor = (node.get("vendor") or parent_vendor or "").strip()
        children = node.get("children") or []

        for ch in children:
            walk(ch, tran, rm, hp, model, vendor)

        fstype = (node.get("fstype") or "").strip()
        mp = (node.get("mountpoint") or "").strip()
        if fstype == "swap" or mp == "[SWAP]":
            return
        if ntype == "disk" and children:
            return
        if ntype not in ("part", "rom", "disk"):
            return
        if not fstype and ntype != "rom":
            return

        size = int(node.get("size") or 0)
        avail = int(node.get("fsavail") or 0) if node.get("fsavail") is not None else -1
        used = int(node.get("fsused") or 0) if node.get("fsused") is not None else -1
        label = (node.get("label") or "").strip()
        if label:
            title = label
        elif ntype == "part" and mp == "/":
            title = f"System ({node.get('name') or 'root'})"
        elif ntype == "part" and mp in ("/efi", "/boot", "/boot/efi"):
            title = f"Boot ({node.get('name') or 'efi'})"
        elif ntype == "part":
            title = f"{node.get('name') or 'Partition'}"
        elif model and vendor and vendor.lower() not in model.lower() and vendor.lower() != "linux":
            title = f"{vendor} {model}"
        else:
            title = model or node.get("name") or "Drive"

        removable = bool(rm or hp or tran == "usb" or ntype == "rom")
        pkname = node.get("pkname") or node.get("name") or ""
        parent_disk = f"/dev/{pkname}" if pkname else (node.get("path") or "")
        used_pct = int(round(100.0 * used / size)) if (used >= 0 and size > 0 and mp) else -1
        system_mount = mp in SYSTEM_MOUNTS

        items.append({
            "name": node.get("name") or "",
            "path": node.get("path") or "",
            "parent_disk": parent_disk,
            "title": title,
            "fstype": fstype or ("iso9660" if ntype == "rom" else ""),
            "size_text": human_size(size),
            "avail_text": human_size(avail) if avail >= 0 else "",
            "used_pct": used_pct,
            "mounted": bool(mp),
            "mountpoint": mp,
            "removable": removable,
            "is_rom": ntype == "rom",
            "system_mount": system_mount,
            "bus": tran.upper() if tran else ("USB" if removable else "INT"),
        })

    for root_node in tree:
        walk(root_node)

    # Removable drives first, then mounted partitions, then unmounted internal
    items.sort(key=lambda d: (0 if d["removable"] else 1, 0 if d["mounted"] else 1, d["title"].lower()))
    return items


def parse_solid_details(udi):
    out = cmd_out(["solid-hardware6", "details", udi], 0.6)
    info = {"vendor": "", "product": "", "description": "", "mtp": False, "ptp": False, "device": ""}
    for line in out.splitlines():
        s = line.strip()
        m = re.match(r"^(vendor|product|description|Block\.device)\s*=\s*'([^']*)'", s)
        if m:
            k, v = m.group(1), m.group(2).strip()
            if k == "Block.device":
                info["device"] = v
            else:
                info[k] = v
        elif "PortableMediaPlayer.supportedProtocols" in s and "mtp" in s.lower():
            info["mtp"] = True
        elif "Camera.supportedProtocols" in s and "ptp" in s.lower():
            info["ptp"] = True
    return info


def collect_portable():
    udis = set()
    for query in ("IS PortableMediaPlayer", "IS Camera"):
        out = cmd_out(["solid-hardware6", "query", query], 0.7)
        for line in out.splitlines():
            m = re.search(r"udi\s*=\s*'([^']+)'", line)
            if m:
                udis.add(m.group(1))

    items = []
    for udi in sorted(udis):
        d = parse_solid_details(udi)
        if not (d["mtp"] or d["ptp"]):
            continue
        vendor, product, desc = d["vendor"], d["product"], d["description"]
        if vendor and product and vendor.lower() not in product.lower():
            title = f"{vendor} {product}"
        else:
            title = product or desc or vendor or "USB Device"
        protos = []
        if d["mtp"]:
            protos.append("MTP")
        if d["ptp"]:
            protos.append("PTP")
        items.append({
            "udi": udi,
            "title": title,
            "protocols": " / ".join(protos),
            "mtp": d["mtp"],
            "ptp": d["ptp"],
            "device": d["device"],
        })
    return items


INTERNAL_USB_HINTS = ("fingerprint", "integrated camera", "webcam", "bluetooth", "cnvi", "touchscreen", "ir camera")


def collect_usb():
    out = cmd_out(["lsusb"], 0.6)
    items = []
    for line in out.splitlines():
        m = re.match(r"^Bus\s+(\d+)\s+Device\s+(\d+):\s+ID\s+([0-9a-fA-F:]+)\s*(.*)$", line.strip())
        if not m:
            continue
        bus, dev, usb_id, desc = m.group(1), m.group(2), m.group(3), m.group(4).strip()
        low = desc.lower()
        if "root hub" in low or usb_id.startswith("1d6b:"):
            continue
        internal = any(h in low for h in INTERNAL_USB_HINTS)
        # Clean noisy corporate prefixes sparingly while preserving clarity
        items.append({
            "id": usb_id,
            "bus": f"{bus}:{dev}",
            "title": desc or f"USB {usb_id}",
            "internal": internal,
        })
    items.sort(key=lambda d: (1 if d["internal"] else 0, d["title"].lower()))
    return items


def main():
    storage = collect_storage()
    portable = collect_portable()
    usb = collect_usb()
    rem = [d for d in storage if d["removable"]]
    mounted_rem = [d for d in rem if d["mounted"]]
    ext_usb = [d for d in usb if not d["internal"]]
    print(json.dumps({
        "storage": storage,
        "portable": portable,
        "usb": usb,
        "summary": {
            "removable_count": len(rem),
            "mounted_removable": len(mounted_rem),
            "portable_count": len(portable),
            "external_usb_count": len(ext_usb),
        },
    }))


if __name__ == "__main__":
    main()
