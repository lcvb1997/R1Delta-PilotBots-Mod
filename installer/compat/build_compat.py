"""Builds the compatibility addons the installer adds for Frontier Overhaul and R1.5Delta AllStar.

Both addons replace whole R1Delta script files. AllStar's copies were made on R1Delta scripts older
than the client the mod targets, and FO and AllStar replace 23 of the same files, so neither can run
as shipped next to the other. The installer puts these addons at the top of addonlist.txt (the
first entry wins when two addons have the same file):

  PilotBots.Compat_AllStar     every R1Delta file AllStar replaces, as that file of the client with
                               AllStar's changes merged in (and Pilot Bots' menu_mode_select.nut).
                               Files AllStar copied unchanged are listed in client_copy.txt: the
                               installer copies them from the client, so the current version wins.
  PilotBots.Compat_FO_AllStar  every file both FO and AllStar have: AllStar's changes merged into FO's
                               file, or FO's file where AllStar's is an unchanged copy.

The merged files are made beforehand (tools/, see README.md) and their conflicts settled by hand;
this script gathers them and writes the fingerprints the installer checks: the compat addons are
only added for the exact FO and AllStar files they were made from.

usage: python -I build_compat.py --fo <FO addon> --allstar <AllStar checkout> --base <AllStar bases>
                                 --rebased <AllStar merged onto the client> --merged <FO + AllStar merged>
                                 --client-version 5.1.2 --out <installer/payload/POCompat>
"""
import argparse, hashlib, importlib.util, os, shutil, subprocess

# next to this script (python -I leaves the script's folder out of the import path)
_spec = importlib.util.spec_from_file_location("allstar_fixes", os.path.join(os.path.dirname(os.path.abspath(__file__)), "allstar_fixes.py"))
allstar_fixes = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(allstar_fixes)

ALLSTAR_TITLE = "R1Delta Titanfall1.5"
FO_TITLE = "Aphelion's Frontier Overhaul"


def norm(path):
    data = open(path, "rb").read().replace(b"\r\n", b"\n")
    # a CR as the last byte too: a file without a final line break, converted to CRLF, ends in a lone CR
    return data[:-1] if data.endswith(b"\r") else data


def sha1(path):
    # CRLF read as LF (and a final CR left out), as pilotbots.dll and PilotBotsSetupHelper --match do
    # (native/src/compat_fingerprint.h): a GitHub ZIP and a git checkout with core.autocrlf have different line ends
    return hashlib.sha1(norm(path)).hexdigest()


def tracked(repo):
    out = subprocess.run(["git", "-C", repo, "ls-files"], capture_output=True, text=True, check=True).stdout
    return [f for f in out.splitlines() if f]


def copy(src, dst):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copyfile(src, dst)


def addon_info(path, title, desc):
    with open(path, "w", encoding="utf-8", newline="\r\n") as f:
        f.write('"AddonInfo"\n{\n')
        f.write('\t"addontitle"\t\t\t"%s"\n' % title)
        f.write('\t"addonDescription"\t"%s"\n' % desc)
        f.write('\t"addonversion"\t\t"1.0.0"\n\t"addonauthor"\t\t"Pilot Bots"\n\t"addonContent_Script"\t"1"\n}\n')


def main():
    ap = argparse.ArgumentParser()
    for a in ("fo", "allstar", "base", "rebased", "merged", "client_version", "out"):
        ap.add_argument("--" + a.replace("_", "-"), required=True)
    args = ap.parse_args()

    out = args.out
    if os.path.exists(out):
        shutil.rmtree(out)
    as_dir = os.path.join(out, "PilotBots.Compat_AllStar")
    both_dir = os.path.join(out, "PilotBots.Compat_FO_AllStar")
    files = tracked(args.allstar)

    # AllStar onto the client
    client_copy = []
    for rel in files:
        base = os.path.join(args.base, rel)
        if not os.path.exists(base):
            continue  # AllStar's own file, or a file of the base game archives: nothing to merge
        if norm(base) == norm(os.path.join(args.allstar, rel)):
            client_copy.append(rel)
        else:
            copy(os.path.join(args.rebased, rel), os.path.join(as_dir, rel))
    # AllStar's own bugs (allstar_fixes.py); a file of AllStar's own gets into the compat addon this way
    fixed = allstar_fixes.apply(args.allstar, as_dir)
    addon_info(os.path.join(as_dir, "addoninfo.txt"), "Pilot Bots - AllStar fix",
               "R1.5Delta AllStar's copies of R1Delta files, brought up to this R1Delta version. Added by the Pilot Bots installer; keep it above AllStar in the addon list.")

    # FO + AllStar
    both = [f for f in files if f != "addoninfo.txt" and os.path.isfile(os.path.join(args.fo, f))]
    for rel in both:
        merged = os.path.join(args.merged, rel)
        copy(merged if os.path.exists(merged) else os.path.join(args.fo, rel), os.path.join(both_dir, rel))
    fixed_both = allstar_fixes.apply(args.allstar, both_dir, existing_only=True)
    addon_info(os.path.join(both_dir, "addoninfo.txt"), "Pilot Bots - Frontier Overhaul + AllStar",
               "The files Frontier Overhaul and R1.5Delta AllStar both replace, merged so the two run together. Added by the Pilot Bots installer; keep it above both in the addon list.")

    def write_list(name, lines):
        with open(os.path.join(out, name), "w", encoding="utf-8", newline="\r\n") as f:
            f.write("\n".join(lines) + "\n")

    win = lambda p: p.replace("/", "\\")
    write_list("client_copy.txt", [win(f) for f in client_copy])
    write_list("allstar.sha1", ["%s|%s" % (win(f), sha1(os.path.join(args.allstar, f)))
                                for f in files if f.startswith(("scripts/", "resource/"))])
    write_list("fo.sha1", ["%s|%s" % (win(f), sha1(os.path.join(args.fo, f))) for f in both])
    write_list("compat.txt", ["client_version=" + args.client_version, "allstar_title=" + ALLSTAR_TITLE,
                              "fo_title=" + FO_TITLE])
    print("Compat_AllStar: %d merged files, %d copied from the client, %d with AllStar fixes" % (
        sum(len(fs) for _, _, fs in os.walk(as_dir)) - 1, len(client_copy), len(fixed)))
    print("Compat_FO_AllStar: %d files, %d with AllStar fixes" % (sum(len(fs) for _, _, fs in os.walk(both_dir)) - 1, len(fixed_both)))


if __name__ == "__main__":
    main()
