#!/usr/bin/env python3
"""OCHNA-G8: helper of tools/ochna-backup/backup.sh (stdlib only, runs from the SATA SSD without the repo).

  plan   SRC DROP_CONF WORKDIR   walk SRC, write WORKDIR/filelist.nul (names for `tar --null -T`) and WORKDIR/plan.bytes,
                                 print what is dropped
  check  SRC WORKDIR            read a tar stream on stdin, fail when a member is missing or extra, or its xattrs
                                 or ACL presence differ from what SRC has now

Why this exists: `tar --compare` exits 0 for a changed or removed xattr (measured 2026-12-12 on tar 1.35), so it cannot be
the evidence of SPEC stage 8 criterion 1 alone. `check` compares the archive's pax headers with what the source has at verify time.
Limits: needs root to see security.* and trusted.* xattrs of root-owned files; owner, mode, mtime, content
and links are checked by `tar --compare` in backup.sh verify.
"""
import fnmatch
import hashlib
import os
import stat
import sys
import tarfile



def load_conf(path):
    """Rules: `drop <path relative to SRC>` (a tree left out), `keep-name <glob>...` and `keep-max-bytes <n>` (files
    inside a dropped tree that are still archived: logs, screenshots, evidence files)."""
    conf = {"drop": [], "keep": [], "max": 0}
    for line in open(path, encoding="utf-8"):
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        key, *args = line.split()
        if key == "drop" and len(args) == 1:
            conf["drop"].append(args[0].strip("/"))
        elif key == "keep-name" and args:
            conf["keep"].extend(args)
        elif key == "keep-max-bytes" and len(args) == 1:
            conf["max"] = int(args[0])
        else:
            sys.exit(f"{path}: cannot read line: {line!r}")
    return conf


def xattrs_of(path):
    """{name: sha256 of value} of one path, no symlink following. POSIX ACLs are the kernel xattrs system.posix_acl_*,
    so they are compared by value like any other xattr. Raises OSError."""
    out = {}
    for name in os.listxattr(path, follow_symlinks=False):
        out[name] = hashlib.sha256(os.getxattr(path, name, follow_symlinks=False)).hexdigest()
    return out


def plan(src, conf_path, work):
    conf = load_conf(conf_path)
    src = os.path.abspath(src)
    root_dev = os.lstat(src).st_dev
    drop = set(conf["drop"])
    names, manifest, emitted = [], {}, set()
    dropped, kept, errors, other_fs, sockets, xnames = {}, {}, [], [], [], {}
    total = {"bytes": 0}

    def emit(rel, st):
        names.append(rel)
        emitted.add(rel)
        try:
            x = xattrs_of(os.path.join(src, rel))
        except OSError as err:
            errors.append(f"{rel}: xattr read failed: {err}")
            return
        if x:
            manifest[rel] = x
            for n in x:
                xnames[n] = xnames.get(n, 0) + 1
        if stat.S_ISREG(st.st_mode):
            total["bytes"] += st.st_size

    def emit_ancestors(rel):
        parts = rel.split("/")[:-1]
        for i in range(1, len(parts) + 1):
            anc = "/".join(parts[:i])
            if anc not in emitted:
                emit(anc, os.lstat(os.path.join(src, anc)))

    def walk(rel, root):
        try:
            entries = sorted(os.scandir(os.path.join(src, rel) if rel else src), key=lambda e: e.name)
        except OSError as err:
            errors.append(f"{rel or '.'}: cannot list: {err}")
            return
        for e in entries:
            r = f"{rel}/{e.name}" if rel else e.name
            st = e.stat(follow_symlinks=False)
            if st.st_dev != root_dev:
                other_fs.append(r)
                continue
            if stat.S_ISSOCK(st.st_mode):
                # tar skips sockets with a warning; a socket in the list would make the member count never match.
                sockets.append(r)
                continue
            isdir = stat.S_ISDIR(st.st_mode)
            if root is None and r in drop:
                dropped.setdefault(r, [0, 0])
                kept.setdefault(r, [0, 0])
                if isdir:
                    walk(r, r)
                else:
                    dropped[r][0] += 1
                    dropped[r][1] += st.st_size
                continue
            if root is None:
                emit(r, st)
                if isdir:
                    walk(r, None)
            elif isdir:
                walk(r, root)
            elif stat.S_ISREG(st.st_mode) and st.st_size <= conf["max"] and any(fnmatch.fnmatch(e.name, g) for g in conf["keep"]):
                emit_ancestors(r)
                emit(r, st)
                kept[root][0] += 1
                kept[root][1] += st.st_size
            else:
                dropped[root][0] += 1
                dropped[root][1] += st.st_size

    walk("", None)
    os.makedirs(work, exist_ok=True)
    with open(os.path.join(work, "filelist.nul"), "wb") as f:
        f.write(b"".join(n.encode("utf-8", "surrogateescape") + b"\0" for n in names))
    with open(os.path.join(work, "plan.bytes"), "w", encoding="utf-8") as f:
        f.write(str(total["bytes"]))
    gib = 1 << 30
    print(f"archived paths: {len(names)}; regular file bytes: {total['bytes']} ({total['bytes'] / gib:.1f} GiB)")
    print(f"paths with xattrs or ACL: {len(manifest)}; names (not values): "
          + ", ".join(f"{n} x{c}" for n, c in sorted(xnames.items())))
    for r in sockets:
        print(f"skipped, socket (tar does not archive sockets): {r}")
    for r in sorted(dropped):
        print(f"dropped {r}: {dropped[r][0]} files, {dropped[r][1] / gib:.1f} GiB; kept inside: {kept[r][0]} files, {kept[r][1] / gib:.3f} GiB")
    for r in other_fs:
        print(f"skipped, other file system: {r}")
    for msg in errors:
        print(f"ERROR {msg}")
    if errors:
        # A listing with holes is a backup with holes: remove it so `create` refuses until a plan runs clean (as root).
        for leftover in ("filelist.nul", "plan.bytes"):
            os.remove(os.path.join(work, leftover))
        print(f"{len(errors)} errors: no file list was left behind; run plan again as root")
    return 1 if errors else 0


def check(src, work):
    """Compare the archive on stdin with the source as it is NOW (read at verify time, not at plan time, so a change made
    after the archive was written is seen too). Names come from WORKDIR/filelist.nul."""
    src = os.path.abspath(src)
    raw = open(os.path.join(work, "filelist.nul"), "rb").read().split(b"\0")[:-1]
    listed = [n.decode("utf-8", "surrogateescape") for n in raw]
    want, count, bad = {}, 0, []
    for rel in listed:
        try:
            x = xattrs_of(os.path.join(src, rel))
        except OSError as err:
            bad.append(f"{rel}: source xattr read failed: {err}")
            continue
        if x:
            want[rel] = x
    m = {"count": len(listed)}
    with tarfile.open(fileobj=sys.stdin.buffer, mode="r|") as tf:
        for member in tf:
            count += 1
            name = member.name.rstrip("/")
            if member.islnk():
                continue  # a hard link carries no xattrs of its own; the first name of the inode does
            got = {}
            for k, v in member.pax_headers.items():
                # GNU tar writes an ACL twice: as SCHILY.acl.* text and as the raw system.posix_acl_* xattr. Only the
                # raw one is read here (it is what the kernel holds); the text form is ignored.
                if k.startswith("SCHILY.xattr."):
                    got[k[len("SCHILY.xattr."):]] = hashlib.sha256(v.encode("utf-8", "surrogateescape")).hexdigest()
            if got != want.get(name, {}):
                bad.append(f"{name}: source {sorted(want.get(name, {}))}, archive {sorted(got)}"
                           + ("" if set(got) != set(want.get(name, {})) else " (same names, a value differs)"))
    if count != m["count"]:
        bad.append(f"member count: archive {count}, plan {m['count']}")
    for line in bad[:20]:
        print(f"MISMATCH {line}")
    print(f"members checked: {count}; xattr or ACL mismatches: {len(bad)}")
    return 1 if bad else 0


if __name__ == "__main__":
    if len(sys.argv) == 5 and sys.argv[1] == "plan":
        sys.exit(plan(*sys.argv[2:]))
    if len(sys.argv) == 4 and sys.argv[1] == "check":
        sys.exit(check(sys.argv[2], sys.argv[3]))
    sys.exit(__doc__)
