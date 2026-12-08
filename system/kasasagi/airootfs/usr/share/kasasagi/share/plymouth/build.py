# Fills in the Replika splash theme for this machine: the build banner and hardware readout that desktop.nix bakes
# in on NixOS. build.py <template dir> <out dir> <install dir> <version> <root device>
import os, re, sys

src, out, dest, version, root = sys.argv[1:6]
os.makedirs(out, exist_ok=True)


def plain(s):
    s = s.replace("(R)", "").replace("(TM)", "")
    return re.sub(" +", " ", re.sub(r"[^A-Za-z0-9 ._+/:()-]", "", s)).strip().upper()


def proc(name):
    with open("/proc/" + name) as f:
        return f.read().splitlines()


cpu = proc("cpuinfo")
model = next((l.split(":", 1)[1] for l in cpu if l.startswith("model name")), "unknown cpu")
threads = sum(l.startswith("processor") for l in cpu)
mem = next(int(l.split()[1]) for l in proc("meminfo") if l.startswith("MemTotal"))
disks = [m.groups() for l in proc("partitions")
         if (m := re.match(r" *\d+ +\d+ +(\d+) +(nvme\d+n\d+|sd[a-z]+|vd[a-z]+)$", l))]
flags = " ".join(l for l in cpu if l.startswith("flags"))
virt = "VT-X" if " vmx" in flags else "AMD-V" if " svm" in flags else "NONE"
kernel = os.uname().release

lines = [f"Kernel {plain(kernel)}", plain(f"CPU {model} ({threads} THREADS)"), f"MEM {(mem + 1048575) // 1048576} GB"]
lines += [plain(f"DISK {name} {int(blocks) * 1024 // 1000000000} GB") for blocks, name in disks]
lines += [f"VIRT {virt} / KVM {'READY' if os.path.exists('/dev/kvm') else 'OFF'}"]

specs = [
    'banner = put("DICHTUNG WERKE + KASASAGI OS", 1, 1, 1, mx, spec_y);',
    f'version = put("V{plain(version)}", 1, 1, 1, mx + banner.GetWidth() + 8 * k, spec_y);',
    # the corner brackets are images: the early boot splash draws text through a label that decodes UTF-8 by the
    # process locale, and the boot image has none, so anything but ASCII comes out wrong there
    'fun put_img(img, x, y) {',
    '    n = global.kept_n;',
    '    global.kept_img[n] = img;',
    '    global.kept[n] = Sprite(img);',
    '    global.kept[n].SetPosition(x, y, 10);',
    '    global.kept_n = n + 1;',
    '    return img;',
    '}',
    'tag_k = k;',
    'if (tag_k > 8) tag_k = 8;',
    'tag_x = mx + banner.GetWidth() + version.GetWidth() + 16 * k;',
    'bracket_l = put_img(Image("bracket-l-" + tag_k + ".png"), tag_x, spec_y);',
    'tag = put("STATESIDE", 0.831, 0.098, 0.0, tag_x + bracket_l.GetWidth(), spec_y);',
    'put_img(Image("bracket-r-" + tag_k + ".png"), tag_x + bracket_l.GetWidth() + tag.GetWidth(), spec_y);',
] + [f'put("{l}", 0.7, 0.7, 0.7, mx, spec_y + pitch * {i});' for i, l in enumerate(lines, 1)]

subst = {
    "@out@/share/plymouth/themes/replika": dest,
    "@DISK@": plain(os.path.basename(root)),
    "@SPECS@": "\n".join(specs),
    "@SPEC_N@": str(len(lines) + 1),
    "@CODE@": kernel.split("-")[0].replace(".", "-") + "-ARS-SYS-AN",
}
for name in ("replika.plymouth", "replika.script"):
    with open(os.path.join(src, name)) as f:
        text = f.read()
    for k, v in subst.items():
        text = text.replace(k, v)
    with open(os.path.join(out, name), "w") as f:
        f.write(text)
