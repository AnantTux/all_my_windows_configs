#!/usr/bin/env python3
r"""
Safety-first backup and reorganization for a Windows data drive.

The default mode is a DRY RUN. It fingerprints D:, creates and tests an
ultra-compressed 7z archive outside D:, confirms the source stayed unchanged,
then writes a reviewable JSON move plan. It does not move source data.

Applying a reviewed plan is a separate invocation. The archive is tested
again and the source fingerprint must still match before the first move.
Files are never deleted: less-preferred duplicate copies are moved to
Review\ExactDuplicates. Every applied move is journaled for rollback.

Examples (PowerShell):

    py D:\safe_drive_organizer.py --dry-run --backup-dir E:\D-Backups
    py D:\safe_drive_organizer.py --dry-run --backup-dir E:\D-Backups --loose-dir D:\Downloads
    py D:\safe_drive_organizer.py --apply --plan E:\D-Backups\reports\PLAN.json
    py D:\safe_drive_organizer.py --rollback E:\D-Backups\reports\APPLY.json

Important limitations:

* 7-Zip is a file-level archiver, not a VSS/disk-imaging program. Open or
  permission-protected files can make a complete live-volume backup
  impossible. Every 7-Zip warning is treated as failure, so no plan can be
  applied after an incomplete backup. Close applications and run from an
  elevated terminal if D: contains protected data.
* Exact duplicates are byte-identical; they cannot differ in image quality.
  "Less preferred" means a noisily named or loose copy. It is quarantined,
  not erased.
* The backup password is passed to the local 7z.exe process because that is
  how its CLI accepts passwords. It is never saved in the plan or log.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import datetime as dt
import getpass
import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from collections import defaultdict
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Any, Iterable, Sequence


PROGRAM_VERSION = "1.1"
CHUNK_SIZE = 4 * 1024 * 1024
BACKUP_HEADROOM = 512 * 1024 * 1024
REPARSE_FLAG = getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0x400)
HIDDEN_FLAG = getattr(stat, "FILE_ATTRIBUTE_HIDDEN", 0x2)
SYSTEM_FLAG = getattr(stat, "FILE_ATTRIBUTE_SYSTEM", 0x4)
SYSTEM_BACKUP_EXCLUSIONS = {
    "$recycle.bin",
    "system volume information",
    "found.000",
    "boottel.dat",
}

CATEGORY_ROOTS = {
    "photos", "documents", "scripts", "audio", "videos", "archives",
    "installers", "diskimages", "fonts", "data", "shortcuts", "other",
    "review", "projects", "learning", "software", "resources",
    "device backups", "backups", "media", "configurations",
}

KNOWN_FOLDER_TARGETS: dict[str, tuple[str, ...]] = {
    "wallpaper": ("Photos", "Wallpapers"),
    "wallpapers": ("Photos", "Wallpapers"),
    "backgrounds": ("Photos", "Wallpapers"),
    "photo": ("Photos", "Personal"),
    "pictures": ("Photos", "Personal"),
    "dcim": ("Photos", "Personal", "DCIM"),
    "camera uploads": ("Photos", "Personal", "Camera Uploads"),
    "code": ("Scripts", "Code"),
    "source": ("Scripts", "Source"),
    "music": ("Audio", "Music"),
    "movies": ("Videos", "Movies"),
    # Current D: names, intentionally exact so unrelated folders are untouched.
    "all my sites": ("Photos", "Screenshots", "Website Gallery"),
    "auto-hot key scripts": ("Scripts", "AutoHotkey"),
    "books (programming)": ("Documents", "Books", "Programming"),
    "dev stuff": ("Projects", "Development"),
    "dracula themes": ("Resources", "Themes", "Dracula"),
    "final_passwords_important_docs (2026)": (
        "Documents", "Sensitive", "Passwords 2026"
    ),
    "ibm_cybersecurity": ("Learning", "Cybersecurity", "IBM"),
    "important details [accounts]": (
        "Documents", "Sensitive", "Account Details"
    ),
    "indore (photos)": ("Photos", "Personal", "Indore"),
    "iq-z9x": ("Device Backups", "IQ-Z9X"),
    "my best photos": ("Photos", "Personal", "Favorites"),
    "new (cleaned pictures from ai)": ("Photos", "AI-Cleaned"),
    "project (epics)": ("Projects", "EPICS"),
    "protable": ("Software", "Portable"),
    "satoshi kon movies": ("Videos", "Movies", "Satoshi Kon"),
    "telegram chatexport_2025-11-06": (
        "Documents", "Chat Exports", "Telegram 2025-11-06"
    ),
    "text": ("Documents", "Text"),
    "vit (past sem) materials": ("Learning", "VIT", "Past Semesters"),
    # Current E: names. Exact matches keep unrelated folders untouched.
    "camera": ("Photos", "Camera"),
    "screenshots": ("Photos", "Screenshots"),
    "codeforces": ("Projects", "Competitive Programming", "CodeForces"),
    "cp_leetcode_patterns": (
        "Projects", "Competitive Programming", "LeetCode Patterns"
    ),
    "dsa_by_me": ("Projects", "Competitive Programming", "DSA"),
    "e-commerce": ("Projects", "E-Commerce"),
    "oops_java": ("Projects", "Java", "OOP Exercises"),
    "react_course - by supersimpledev": (
        "Learning", "Web Development", "React Course - SuperSimpleDev"
    ),
    "important details [accounts] (old)": (
        "Documents", "Sensitive", "Account Details Old"
    ),
    "important docs photos": ("Documents", "Scans", "Important Documents"),
    "manga (chapters)": ("Documents", "Books", "Manga"),
    "oppo": ("Device Backups", "Oppo"),
}

EXTENSION_RULES: dict[str, tuple[str, ...]] = {}


def _register(category: tuple[str, ...], extensions: str) -> None:
    for extension in extensions.split():
        EXTENSION_RULES[extension] = category


_register(("Documents", "PDF"), ".pdf")
_register(("Documents", "Word"), ".doc .docx .odt .rtf")
_register(("Documents", "Spreadsheets"), ".xls .xlsx .xlsm .ods")
_register(("Documents", "Presentations"), ".ppt .pptx .odp")
_register(("Documents", "Text"), ".txt .md .markdown .tex")
_register(("Documents", "Ebooks"), ".epub .mobi .azw .azw3 .fb2")
_register(("Documents", "Web"), ".html .htm .mhtml")
_register(("Documents", "Contacts"), ".vcf")
_register(("Archives",), ".7z .zip .rar .tar .gz .bz2 .xz .zst .tgz .tbz2")
_register(("Installers",), ".exe .msi .msix .appx .appxbundle")
_register(("DiskImages",), ".iso .img .vhd .vhdx .dmg")
_register(("Fonts",), ".ttf .otf .woff .woff2 .eot")
_register(("Audio",), ".mp3 .flac .wav .aac .m4a .ogg .opus .wma .aiff")
_register(("Videos",), ".mp4 .mkv .mov .avi .webm .wmv .m4v .mpeg .mpg")
_register(("Data",), ".csv .tsv .json .jsonl .xml .yaml .yml .sqlite .db .parquet")
_register(("Shortcuts",), ".lnk .url")
_register(("Scripts", "Python"), ".py .pyw .ipynb")
_register(("Scripts", "PowerShell"), ".ps1 .psm1 .psd1")
_register(("Scripts", "Shell"), ".sh .bash .zsh .fish .bat .cmd")
_register(("Scripts", "JavaScript"), ".js .jsx .mjs .cjs .ts .tsx")
_register(
    ("Scripts", "Source"),
    ".c .h .cpp .hpp .cc .cs .java .go .rs .rb .php .swift .kt .kts .lua .r .sql",
)

IMAGE_EXTENSIONS = {
    ".jpg", ".jpeg", ".jpe", ".png", ".gif", ".bmp", ".tif", ".tiff",
    ".webp", ".heic", ".heif", ".avif", ".dng", ".raw", ".cr2", ".cr3",
    ".nef", ".arw", ".orf", ".rw2", ".svg",
}

NOISY_COPY_RE = re.compile(
    r"(?:\bcopy\b|\bduplicate\b|\(\d+\)|[_ -](?:copy|backup|old|new)\d*)",
    re.IGNORECASE,
)
SCREENSHOT_RE = re.compile(r"screen[ _-]?(?:shot|capture)|snipping", re.IGNORECASE)
WALLPAPER_RE = re.compile(r"wallpaper|background|desktop[ _-]?bg", re.IGNORECASE)
INVALID_SEGMENT_RE = re.compile(r'[<>:"/\\|?*\x00-\x1f]')


class SafetyError(RuntimeError):
    """A condition that stops the workflow before source data is moved."""


@dataclass(frozen=True)
class Snapshot:
    fingerprint: str
    files: int
    directories: int
    reparse_points: int
    total_bytes: int


@dataclass(frozen=True)
class FileInfo:
    path: Path
    size: int
    mtime_ns: int
    attributes: int
    file_id: tuple[int, int]
    in_repository: bool = False


def now_utc() -> str:
    return dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")


def timestamp_slug() -> str:
    return dt.datetime.now().strftime("%Y%m%d_%H%M%S")


def normalized(path: Path) -> str:
    return os.path.normcase(os.path.abspath(str(path)))


def is_within(path: Path, parent: Path) -> bool:
    try:
        return os.path.commonpath([normalized(path), normalized(parent)]) == normalized(parent)
    except ValueError:
        return False


def relative_posix(path: Path, root: Path) -> str:
    return path.relative_to(root).as_posix()


def assert_windows() -> None:
    if os.name != "nt":
        raise SafetyError("This script is intentionally Windows-only.")


def validate_source(source: Path) -> Path:
    source = source.resolve()
    if not source.exists() or not source.is_dir():
        raise SafetyError(f"Source does not exist or is not a directory: {source}")
    if source.drive.casefold() not in {"d:", "e:"}:
        raise SafetyError(
            f"Refusing source {source}: this script is safety-locked to D: or E:."
        )
    if source != Path(source.anchor):
        raise SafetyError(f"Source must be a drive root, not {source}")
    return source


def validate_backup_directory(source: Path, backup_dir: Path) -> Path:
    backup_dir = backup_dir.expanduser().resolve()
    if not backup_dir.drive:
        raise SafetyError("The backup directory must be an absolute local or UNC path.")
    if is_within(backup_dir, source) or backup_dir.drive.casefold() == source.drive.casefold():
        raise SafetyError(
            f"Backup destination {backup_dir} is on {source.drive}. Choose another "
            f"volume or UNC share so {source.drive} cannot fill up and a drive failure "
            "cannot destroy both copies."
        )
    backup_dir.mkdir(parents=True, exist_ok=True)
    return backup_dir


def is_reparse(st: os.stat_result) -> bool:
    return bool(getattr(st, "st_file_attributes", 0) & REPARSE_FLAG)


def snapshot_drive(
    root: Path, excluded_root_names: Iterable[str] = SYSTEM_BACKUP_EXCLUSIONS
) -> Snapshot:
    """Fingerprint included data, failing on any unexpected unreadable path."""
    digest = hashlib.sha256()
    file_count = 0
    dir_count = 0
    reparse_count = 0
    total_bytes = 0
    errors: list[str] = []
    excluded = {name.casefold() for name in excluded_root_names}

    def add(kind: str, path: Path, st: os.stat_result) -> None:
        rel = relative_posix(path, root) if path != root else "."
        size = st.st_size if kind == "F" else 0
        record = f"{kind}\0{rel}\0{size}\0{st.st_mtime_ns}\n"
        digest.update(record.encode("utf-8", "surrogatepass"))

    def onerror(error: OSError) -> None:
        errors.append(f"{getattr(error, 'filename', '?')}: {error}")

    try:
        add("D", root, root.stat())
    except OSError as exc:
        raise SafetyError(f"Cannot stat source root {root}: {exc}") from exc

    for dirpath_text, dirnames, filenames in os.walk(
        root, topdown=True, onerror=onerror, followlinks=False
    ):
        dirpath = Path(dirpath_text)
        dirnames.sort(key=str.casefold)
        filenames.sort(key=str.casefold)

        kept_dirs: list[str] = []
        for name in dirnames:
            path = dirpath / name
            if dirpath == root and name.casefold() in excluded:
                continue
            try:
                st = path.stat(follow_symlinks=False)
                if is_reparse(st):
                    add("L", path, st)
                    reparse_count += 1
                else:
                    add("D", path, st)
                    dir_count += 1
                    kept_dirs.append(name)
            except OSError as exc:
                errors.append(f"{path}: {exc}")
        dirnames[:] = kept_dirs

        for name in filenames:
            path = dirpath / name
            if dirpath == root and name.casefold() in excluded:
                continue
            try:
                st = path.stat(follow_symlinks=False)
                kind = "L" if is_reparse(st) else "F"
                add(kind, path, st)
                if kind == "L":
                    reparse_count += 1
                else:
                    file_count += 1
                    total_bytes += st.st_size
            except OSError as exc:
                errors.append(f"{path}: {exc}")

    if errors:
        preview = "\n  ".join(errors[:20])
        extra = "" if len(errors) <= 20 else f"\n  ...and {len(errors) - 20} more"
        raise SafetyError(
            "A complete source inventory could not be made. No backup or moves were "
            f"attempted. Close applications or run elevated.\n  {preview}{extra}"
        )
    return Snapshot(digest.hexdigest(), file_count, dir_count, reparse_count, total_bytes)


def find_7z(explicit: str | None, source: Path) -> Path:
    candidates: list[str | None] = [
        explicit,
        shutil.which("7z.exe"),
        shutil.which("7zz.exe"),
        str(source / "7z.exe"),
        str(Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "7-Zip" / "7z.exe"),
        str(Path(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")) / "7-Zip" / "7z.exe"),
    ]
    for item in candidates:
        if item and Path(item).is_file():
            return Path(item).resolve()
    raise SafetyError(
        r"7z.exe was not found. Install 7-Zip or pass --seven-zip C:\path\to\7z.exe."
    )


def run_7z(arguments: Sequence[str], log_path: Path, temp_parent: Path) -> None:
    """Run 7-Zip, treating warnings (exit 1) and errors as fatal."""
    temp_dir = Path(tempfile.mkdtemp(prefix=".7z-work-", dir=temp_parent))
    environment = os.environ.copy()
    environment["TEMP"] = str(temp_dir)
    environment["TMP"] = str(temp_dir)
    creation_flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    print(f"7-Zip log: {log_path}")
    try:
        with log_path.open("w", encoding="utf-8", errors="replace") as log:
            process = subprocess.Popen(
                list(arguments),
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                encoding="utf-8",
                errors="replace",
                env=environment,
                creationflags=creation_flags,
            )
            assert process.stdout is not None
            for line in process.stdout:
                print(line.rstrip())
                log.write(line)
            code = process.wait()
        if code != 0:
            raise SafetyError(
                f"7-Zip returned exit code {code}. Exit code 1 is a warning and is "
                "intentionally treated as backup failure. See the log above."
            )
    finally:
        # This exact path was created above under the validated non-D folder.
        shutil.rmtree(temp_dir, ignore_errors=True)


def prompt_password(confirm: bool) -> str:
    password = getpass.getpass("7z backup password: ")
    if len(password) < 12:
        raise SafetyError("Use a backup password of at least 12 characters.")
    if confirm:
        repeated = getpass.getpass("Repeat backup password: ")
        if password != repeated:
            raise SafetyError("Passwords did not match.")
    return password


def atomic_write_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temp_name = tempfile.mkstemp(prefix=path.name + ".", suffix=".tmp", dir=path.parent)
    temp_path = Path(temp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
            json.dump(data, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temp_path, path)
    except BaseException:
        try:
            temp_path.unlink(missing_ok=True)
        finally:
            raise


def create_and_verify_backup(
    source: Path,
    backup_dir: Path,
    seven_zip: Path,
    encrypted: bool,
    allow_tight_destination: bool,
    exclusions: Sequence[str],
) -> tuple[Path, Path, Snapshot]:
    print(f"Step 1/4: fingerprinting {source.drive} before backup...")
    before = snapshot_drive(source)
    print(
        "Protected OS/recovery folders excluded because Windows denied access: "
        + ", ".join(sorted(SYSTEM_BACKUP_EXCLUSIONS))
    )
    print(
        f"Inventory: {before.files:,} files, {before.directories:,} folders, "
        f"{before.total_bytes / (1024 ** 3):,.2f} GiB."
    )

    free = shutil.disk_usage(backup_dir).free
    required = before.total_bytes + BACKUP_HEADROOM
    if free < required and not allow_tight_destination:
        raise SafetyError(
            f"Backup destination has {free / (1024 ** 3):,.2f} GiB free; the "
            f"worst-case safe requirement is {required / (1024 ** 3):,.2f} GiB. "
            "Compression may reduce the result, but it is not guaranteed. Free space, "
            "choose another destination, or pass --allow-tight-destination explicitly."
        )

    slug = timestamp_slug()
    drive_label = source.drive.rstrip(":\\/").upper()
    archive = backup_dir / f"{drive_label}_drive_full_{slug}.7z"
    add_log = backup_dir / f"{drive_label}_drive_full_{slug}.create.log"
    test_log = backup_dir / f"{drive_label}_drive_full_{slug}.test.log"
    password = prompt_password(confirm=True) if encrypted else None

    print(f"Step 2/4: creating the full 7z backup outside {source.drive}...")
    command = [
        str(seven_zip), "a", str(archive), str(source / "*"),
        "-t7z", "-mx=9", "-m0=lzma2", "-md=256m", "-mfb=273",
        "-ms=on", "-mmt=on", "-ssw", "-snl", "-snh",
        "-y", "-sccUTF-8", "-bb1",
    ]
    for name in sorted(SYSTEM_BACKUP_EXCLUSIONS):
        command.append(f"-xr!{name}")
    for pattern in exclusions:
        command.append(f"-xr!{pattern}")
    if password is not None:
        command.extend([f"-p{password}", "-mhe=on"])
    run_7z(command, add_log, backup_dir)
    if not archive.is_file() or archive.stat().st_size == 0:
        raise SafetyError("7-Zip reported success but no non-empty archive was created.")

    print("Step 3/4: testing every archive stream with 7z...")
    test_command = [str(seven_zip), "t", str(archive), "-y", "-sccUTF-8", "-bb0"]
    if password is not None:
        test_command.append(f"-p{password}")
    run_7z(test_command, test_log, backup_dir)

    print(f"Step 4/4: confirming {source.drive} did not change during backup...")
    after = snapshot_drive(source)
    if after != before:
        raise SafetyError(
            f"{source.drive} changed while it was being archived. The archive was retained, but it "
            "is not accepted as the safety backup and no move plan will be applied. "
            "Close programs that write to D: and run the dry run again."
        )

    receipt = archive.with_suffix(archive.suffix + ".receipt.json")
    receipt_data = {
        "program_version": PROGRAM_VERSION,
        "created_utc": now_utc(),
        "source": str(source),
        "archive": str(archive),
        "archive_size": archive.stat().st_size,
        "archive_mtime_ns": archive.stat().st_mtime_ns,
        "encrypted": encrypted,
        "source_snapshot": asdict(after),
        "seven_zip": str(seven_zip),
        "compression": [
            "-t7z", "-mx=9", "-m0=lzma2", "-md=256m", "-mfb=273", "-ms=on"
        ],
        "exclusions": list(exclusions),
        "system_exclusions": sorted(SYSTEM_BACKUP_EXCLUSIONS),
        "not_preserved_by_7z_format": [
            "NTFS access-control lists",
            "NTFS alternate data streams",
        ],
        "create_log": str(add_log),
        "test_log": str(test_log),
    }
    atomic_write_json(receipt, receipt_data)
    print(f"Verified backup: {archive}")
    print(f"Backup receipt:  {receipt}")
    return archive, receipt, after


def verify_existing_backup(
    archive: Path,
    receipt: Path,
    source: Path,
    seven_zip: Path,
    expected_snapshot: dict[str, Any] | None,
    report_dir: Path,
) -> dict[str, Any]:
    archive = archive.resolve()
    receipt = receipt.resolve()
    if not archive.is_file() or not receipt.is_file():
        raise SafetyError("The plan's archive or backup receipt is missing.")
    if is_within(archive, source) or archive.drive.casefold() == source.drive.casefold():
        raise SafetyError(
            f"The safety archive is on {source.drive}, so it cannot authorize moves."
        )

    receipt_data = json.loads(receipt.read_text(encoding="utf-8"))
    if normalized(Path(receipt_data["archive"])) != normalized(archive):
        raise SafetyError("Backup receipt does not identify this archive.")
    st = archive.stat()
    if (
        st.st_size != receipt_data.get("archive_size")
        or st.st_mtime_ns != receipt_data.get("archive_mtime_ns")
    ):
        raise SafetyError("The archive changed after verification; refusing to use it.")
    if expected_snapshot and receipt_data.get("source_snapshot") != expected_snapshot:
        raise SafetyError("Plan fingerprint and backup receipt fingerprint do not match.")

    password = prompt_password(confirm=False) if receipt_data.get("encrypted") else None
    test_log = report_dir / f"apply_backup_test_{timestamp_slug()}.log"
    command = [str(seven_zip), "t", str(archive), "-y", "-sccUTF-8", "-bb0"]
    if password is not None:
        command.append(f"-p{password}")
    print("Re-testing the verified backup before any move...")
    run_7z(command, test_log, report_dir)
    return receipt_data


def should_prune_scan(path: Path, source: Path) -> bool:
    rel = relative_posix(path, source).replace("/", "\\").casefold()
    if path.name.casefold() in {
        ".git", ".hg", ".svn", "$recycle.bin", "system volume information"
    }:
        return True
    return rel.startswith("review\\exactduplicates")


def scan_files(source: Path) -> tuple[list[FileInfo], list[Path]]:
    files: list[FileInfo] = []
    repository_roots: list[Path] = []
    errors: list[str] = []

    def onerror(error: OSError) -> None:
        errors.append(f"{getattr(error, 'filename', '?')}: {error}")

    for dirpath_text, dirnames, filenames in os.walk(
        source, topdown=True, onerror=onerror, followlinks=False
    ):
        dirpath = Path(dirpath_text)
        names_casefold = {name.casefold() for name in dirnames + filenames}
        if ".git" in names_casefold or ".hg" in names_casefold or ".svn" in names_casefold:
            repository_roots.append(dirpath)

        kept_dirs: list[str] = []
        for name in sorted(dirnames, key=str.casefold):
            path = dirpath / name
            try:
                st = path.stat(follow_symlinks=False)
                if not is_reparse(st) and not should_prune_scan(path, source):
                    kept_dirs.append(name)
            except OSError as exc:
                errors.append(f"{path}: {exc}")
        dirnames[:] = kept_dirs

        for name in sorted(filenames, key=str.casefold):
            path = dirpath / name
            if should_prune_scan(path, source):
                continue
            try:
                st = path.stat(follow_symlinks=False)
                if is_reparse(st) or not stat.S_ISREG(st.st_mode):
                    continue
                files.append(
                    FileInfo(
                        path=path,
                        size=st.st_size,
                        mtime_ns=st.st_mtime_ns,
                        attributes=getattr(st, "st_file_attributes", 0),
                        file_id=(st.st_dev, st.st_ino),
                    )
                )
            except OSError as exc:
                errors.append(f"{path}: {exc}")

    if errors:
        preview = "\n  ".join(errors[:20])
        extra = "" if len(errors) <= 20 else f"\n  ...and {len(errors) - 20} more"
        raise SafetyError(f"Duplicate scan could not read all paths:\n  {preview}{extra}")

    marked = [
        FileInfo(
            path=item.path,
            size=item.size,
            mtime_ns=item.mtime_ns,
            attributes=item.attributes,
            file_id=item.file_id,
            in_repository=any(is_within(item.path, repo) for repo in repository_roots),
        )
        for item in files
    ]
    return marked, repository_roots


def md5_file(path: Path) -> tuple[Path, str]:
    try:
        digest = hashlib.md5(usedforsecurity=False)
    except TypeError:
        digest = hashlib.md5()
    with path.open("rb") as handle:
        while block := handle.read(CHUNK_SIZE):
            digest.update(block)
    return path, digest.hexdigest()


def files_equal(left: Path, right: Path) -> bool:
    if left.stat().st_size != right.stat().st_size:
        return False
    with left.open("rb") as first, right.open("rb") as second:
        while True:
            first_block = first.read(CHUNK_SIZE)
            second_block = second.read(CHUNK_SIZE)
            if first_block != second_block:
                return False
            if not first_block:
                return True


def inside_any(path: Path, parents: Iterable[Path]) -> bool:
    return any(is_within(path, parent) for parent in parents)


def can_move_file(
    info: FileInfo,
    source: Path,
    loose_dirs: Sequence[Path],
    known_folder_roots: Sequence[Path],
    include_repositories: bool,
    protected_paths: Sequence[Path],
) -> bool:
    if any(normalized(info.path) == normalized(path) for path in protected_paths):
        return False
    if info.attributes & (HIDDEN_FLAG | SYSTEM_FLAG):
        return False
    if info.path.name.startswith("."):
        return False
    if info.in_repository and not include_repositories:
        return False
    return (
        info.path.parent == source
        or inside_any(info.path, loose_dirs)
        or inside_any(info.path, known_folder_roots)
    )


def canonical_sort_key(
    info: FileInfo, movable: bool, source: Path
) -> tuple[Any, ...]:
    rel = relative_posix(info.path, source)
    top = rel.split("/", 1)[0].casefold()
    already_organized = top in CATEGORY_ROOTS
    noisy = bool(NOISY_COPY_RE.search(info.path.stem))
    depth = len(info.path.relative_to(source).parts)
    return (
        1 if movable else 0,
        0 if already_organized else 1,
        1 if noisy else 0,
        depth,
        info.mtime_ns,
        len(rel),
        rel.casefold(),
    )


def reserve_unique(destination: Path, reserved: set[str], token: str) -> Path:
    candidate = destination
    key = normalized(candidate)
    if key not in reserved and not candidate.exists():
        reserved.add(key)
        return candidate
    safe_token = re.sub(r"[^a-zA-Z0-9]", "", token)[:12] or "copy"
    candidate = destination.with_name(
        f"{destination.stem}__{safe_token}{destination.suffix}"
    )
    counter = 2
    while normalized(candidate) in reserved or candidate.exists():
        candidate = destination.with_name(
            f"{destination.stem}__{safe_token}_{counter}{destination.suffix}"
        )
        counter += 1
    reserved.add(normalized(candidate))
    return candidate


def find_duplicates(
    files: Sequence[FileInfo],
    source: Path,
    loose_dirs: Sequence[Path],
    known_folder_roots: Sequence[Path],
    include_repositories: bool,
    protected_paths: Sequence[Path],
    workers: int,
    reserved: set[str],
) -> tuple[list[dict[str, Any]], list[dict[str, Any]], set[str]]:
    by_size: dict[int, list[FileInfo]] = defaultdict(list)
    for info in files:
        if info.size > 0:
            by_size[info.size].append(info)
    candidates = [
        item for group in by_size.values() if len(group) > 1 for item in group
    ]
    print(f"Hashing {len(candidates):,} same-size duplicate candidates with MD5...")

    hashes: dict[str, str] = {}
    errors: list[str] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, workers)) as pool:
        futures = {
            pool.submit(md5_file, item.path): item.path for item in candidates
        }
        for future in concurrent.futures.as_completed(futures):
            path = futures[future]
            try:
                result_path, value = future.result()
                hashes[normalized(result_path)] = value
            except OSError as exc:
                errors.append(f"{path}: {exc}")
    if errors:
        raise SafetyError(
            "Hashing failed; no plan was accepted:\n  " + "\n  ".join(errors[:20])
        )

    by_signature: dict[tuple[int, str], list[FileInfo]] = defaultdict(list)
    for info in candidates:
        by_signature[(info.size, hashes[normalized(info.path)])].append(info)

    duplicate_groups: list[dict[str, Any]] = []
    duplicate_moves: list[dict[str, Any]] = []
    moved_sources: set[str] = set()

    for (size, md5), md5_group in sorted(
        by_signature.items(), key=lambda pair: pair[0]
    ):
        if len(md5_group) < 2:
            continue
        # MD5 only creates candidate groups. Byte comparison prevents a hash
        # collision from ever causing a false duplicate action.
        exact_clusters: list[list[FileInfo]] = []
        for info in sorted(md5_group, key=lambda item: normalized(item.path)):
            for cluster in exact_clusters:
                if files_equal(info.path, cluster[0].path):
                    cluster.append(info)
                    break
            else:
                exact_clusters.append([info])

        for cluster in exact_clusters:
            if len(cluster) < 2:
                continue
            distinct_file_ids = {item.file_id for item in cluster}
            move_flags = {
                normalized(item.path): can_move_file(
                    item,
                    source,
                    loose_dirs,
                    known_folder_roots,
                    include_repositories,
                    protected_paths,
                )
                for item in cluster
            }
            ordered = sorted(
                cluster,
                key=lambda item: canonical_sort_key(
                    item, move_flags[normalized(item.path)], source
                ),
            )
            canonical = ordered[0]
            group_record: dict[str, Any] = {
                "md5": md5,
                "size": size,
                "canonical": str(canonical.path),
                "copies": [str(item.path) for item in ordered],
                "hardlinked_only": len(distinct_file_ids) == 1,
                "quarantined": [],
            }

            if len(distinct_file_ids) > 1:
                for item in ordered[1:]:
                    if item.file_id == canonical.file_id:
                        continue
                    if not move_flags[normalized(item.path)]:
                        continue
                    destination = (
                        source
                        / "Review"
                        / "ExactDuplicates"
                        / md5[:12]
                        / item.path.name
                    )
                    destination = reserve_unique(destination, reserved, md5[:12])
                    move = {
                        "kind": "duplicate_quarantine",
                        "source": str(item.path),
                        "destination": str(destination),
                        "reason": f"byte-identical to preferred copy {canonical.path}",
                        "md5": md5,
                        "size": size,
                    }
                    duplicate_moves.append(move)
                    group_record["quarantined"].append(str(item.path))
                    moved_sources.add(normalized(item.path))
            duplicate_groups.append(group_record)

    return duplicate_groups, duplicate_moves, moved_sources


def safe_year_month(timestamp: float) -> tuple[str, str]:
    value = dt.datetime.fromtimestamp(timestamp)
    return f"{value.year:04d}", f"{value.year:04d}-{value.month:02d}"


def image_metadata(path: Path) -> dict[str, Any]:
    """Best-effort dimensions/EXIF via Pillow when it is installed."""
    result: dict[str, Any] = {}
    try:
        from PIL import Image  # type: ignore

        with Image.open(path) as image:
            result["width"], result["height"] = image.size
            exif = image.getexif()
            result["camera"] = " ".join(
                str(exif.get(tag, "")).strip() for tag in (271, 272)
            ).strip()
            raw_date = exif.get(36867) or exif.get(306)
            if raw_date:
                try:
                    parsed = dt.datetime.strptime(
                        str(raw_date), "%Y:%m:%d %H:%M:%S"
                    )
                    result["date"] = parsed.isoformat()
                except ValueError:
                    pass
    except Exception:
        pass
    return result


def sanitize_segment(value: str) -> str:
    value = INVALID_SEGMENT_RE.sub("_", value).strip(" .")
    return value[:80] or "Unnamed"


def classify_file(info: FileInfo) -> tuple[tuple[str, ...], str]:
    extension = info.path.suffix.casefold()
    modified_seconds = info.mtime_ns / 1_000_000_000
    year, year_month = safe_year_month(modified_seconds)

    if extension in IMAGE_EXTENSIONS:
        metadata = image_metadata(info.path)
        date_value = metadata.get("date")
        if date_value:
            try:
                taken = dt.datetime.fromisoformat(date_value)
                year = f"{taken.year:04d}"
                year_month = f"{taken.year:04d}-{taken.month:02d}"
            except ValueError:
                pass
        if SCREENSHOT_RE.search(info.path.stem):
            return (
                ("Photos", "Screenshots", year, year_month),
                "screenshot filename and date",
            )
        width = int(metadata.get("width") or 0)
        height = int(metadata.get("height") or 0)
        wide_without_camera = (
            width >= 1920
            and height > 0
            and width / height >= 1.5
            and not metadata.get("camera")
        )
        if WALLPAPER_RE.search(info.path.stem) or wide_without_camera:
            return (
                ("Photos", "Wallpapers"),
                "wallpaper name or wide image without camera metadata",
            )
        return (
            ("Photos", "Personal", year, year_month),
            "image metadata/filesystem date",
        )

    category = EXTENSION_RULES.get(extension)
    if category:
        if category[0] in {"Audio", "Videos"}:
            return (
                category + (year,),
                f"{extension or 'extensionless'} media and modified year",
            )
        return category, f"{extension or 'extensionless'} extension"

    segment = extension[1:].upper() if extension else "NoExtension"
    return ("Other", sanitize_segment(segment)), "unrecognized extension"


def resolve_loose_dirs(source: Path, values: Sequence[str]) -> list[Path]:
    resolved: list[Path] = []
    for value in values:
        path = Path(value)
        if not path.is_absolute():
            path = source / path
        path = path.resolve()
        if not path.is_dir() or not is_within(path, source) or path == source:
            raise SafetyError(
                f"--loose-dir must name an existing folder inside {source.drive}: {path}"
            )
        if path.parts[-1].casefold() in CATEGORY_ROOTS:
            raise SafetyError(
                f"Refusing category destination as a loose input folder: {path}"
            )
        resolved.append(path)
    return sorted(set(resolved), key=normalized)


def find_known_folder_moves(
    source: Path,
    enabled: bool,
    reserved: set[str],
    repository_roots: Sequence[Path],
    include_repositories: bool,
) -> tuple[list[Path], list[dict[str, Any]]]:
    if not enabled:
        return [], []
    roots: list[Path] = []
    moves: list[dict[str, Any]] = []
    for child in sorted(source.iterdir(), key=lambda path: path.name.casefold()):
        if not child.is_dir() or child.is_symlink():
            continue
        try:
            if is_reparse(child.stat(follow_symlinks=False)):
                continue
        except OSError:
            continue
        if (
            not include_repositories
            and any(is_within(child, repo) for repo in repository_roots)
        ):
            continue
        target_parts = KNOWN_FOLDER_TARGETS.get(child.name.casefold())
        if not target_parts:
            continue
        destination = source.joinpath(*target_parts)
        if normalized(child) == normalized(destination):
            continue
        destination = reserve_unique(destination, reserved, timestamp_slug())
        roots.append(child)
        moves.append(
            {
                "kind": "known_folder",
                "source": str(child),
                "destination": str(destination),
                "reason": f"recognized top-level folder name: {child.name}",
            }
        )
    return roots, moves


def plan_organization_moves(
    files: Sequence[FileInfo],
    source: Path,
    loose_dirs: Sequence[Path],
    known_folder_roots: Sequence[Path],
    include_repositories: bool,
    protected_paths: Sequence[Path],
    duplicate_sources: set[str],
    reserved: set[str],
) -> list[dict[str, Any]]:
    moves: list[dict[str, Any]] = []
    for info in sorted(files, key=lambda item: normalized(item.path)):
        key = normalized(info.path)
        if key in duplicate_sources:
            continue
        if inside_any(info.path, known_folder_roots):
            continue
        if not can_move_file(
            info, source, loose_dirs, [], include_repositories, protected_paths
        ):
            continue
        category, reason = classify_file(info)
        destination = source.joinpath(*category, info.path.name)
        if normalized(destination) == key:
            continue
        token = hashlib.sha256(
            relative_posix(info.path, source).encode("utf-8", "surrogatepass")
        ).hexdigest()[:12]
        destination = reserve_unique(destination, reserved, token)
        moves.append(
            {
                "kind": "organize_file",
                "source": str(info.path),
                "destination": str(destination),
                "reason": reason,
                "size": info.size,
            }
        )
    return moves


def create_plan(args: argparse.Namespace) -> Path:
    source = validate_source(Path(args.source))
    backup_dir = validate_backup_directory(source, Path(args.backup_dir))
    seven_zip = find_7z(args.seven_zip, source)
    exclusions = list(args.exclude or [])
    if exclusions:
        print(
            "WARNING: backup exclusions were explicitly requested: "
            + ", ".join(exclusions)
        )

    archive, receipt, source_snapshot = create_and_verify_backup(
        source=source,
        backup_dir=backup_dir,
        seven_zip=seven_zip,
        encrypted=args.encrypt,
        allow_tight_destination=args.allow_tight_destination,
        exclusions=exclusions,
    )

    print(f"Scanning for duplicates and planning moves ({source.drive} remains unchanged)...")
    loose_dirs = resolve_loose_dirs(source, args.loose_dir or [])
    files, repository_roots = scan_files(source)
    reserved = {normalized(info.path) for info in files}
    known_roots, folder_moves = find_known_folder_moves(
        source,
        args.include_known_folders,
        reserved,
        repository_roots,
        args.include_repositories,
    )
    script_path = Path(__file__).resolve()
    protected_paths = [script_path, seven_zip]
    duplicate_groups, duplicate_moves, duplicate_sources = find_duplicates(
        files=files,
        source=source,
        loose_dirs=loose_dirs,
        known_folder_roots=known_roots,
        include_repositories=args.include_repositories,
        protected_paths=protected_paths,
        workers=args.hash_workers,
        reserved=reserved,
    )
    organization_moves = plan_organization_moves(
        files=files,
        source=source,
        loose_dirs=loose_dirs,
        known_folder_roots=known_roots,
        include_repositories=args.include_repositories,
        protected_paths=protected_paths,
        duplicate_sources=duplicate_sources,
        reserved=reserved,
    )

    # Ordering matters: isolate duplicate copies, organize loose files, then
    # move recognized folders while preserving their remaining structure.
    moves = duplicate_moves + organization_moves + folder_moves
    reports = backup_dir / "reports"
    plan_path = reports / f"D_drive_plan_{timestamp_slug()}.json"
    plan = {
        "program_version": PROGRAM_VERSION,
        "created_utc": now_utc(),
        "dry_run": True,
        "source": str(source),
        "source_snapshot": asdict(source_snapshot),
        "backup": {
            "archive": str(archive),
            "receipt": str(receipt),
            "encrypted": args.encrypt,
        },
        "settings": {
            "loose_dirs": [str(path) for path in loose_dirs],
            "include_known_folders": args.include_known_folders,
            "include_repositories": args.include_repositories,
            "backup_exclusions": exclusions,
        },
        "repository_roots_protected": (
            [str(path) for path in repository_roots]
            if not args.include_repositories
            else []
        ),
        "duplicate_groups": duplicate_groups,
        "moves": moves,
        "summary": {
            "files_scanned": len(files),
            "exact_duplicate_groups": len(duplicate_groups),
            "duplicate_copies_to_quarantine": len(duplicate_moves),
            "loose_files_to_organize": len(organization_moves),
            "known_folders_to_move": len(folder_moves),
            "total_moves": len(moves),
        },
    }
    atomic_write_json(plan_path, plan)

    print(f"\nDRY RUN COMPLETE - {source.drive} was not changed.")
    print(json.dumps(plan["summary"], indent=2))
    print(f"Reviewable plan: {plan_path}")
    if moves:
        print("\nFirst proposed moves:")
        for move in moves[:25]:
            print(
                f"  [{move['kind']}] {move['source']} -> {move['destination']}"
            )
        if len(moves) > 25:
            print(f"  ...and {len(moves) - 25} more in the JSON plan")
        print(
            f'\nApply only after review:\n  py "{script_path}" '
            f'--apply --plan "{plan_path}"'
        )
    else:
        print("No safe automatic moves were proposed.")
    return plan_path


def validate_move(move: dict[str, Any], source: Path) -> tuple[Path, Path]:
    src = Path(move["source"]).resolve()
    destination = Path(move["destination"]).resolve()
    if not is_within(src, source) or src == source:
        raise SafetyError(f"Plan source escapes {source.drive}: {src}")
    if not is_within(destination, source) or destination == source:
        raise SafetyError(f"Plan destination escapes {source.drive}: {destination}")
    if normalized(src) == normalized(destination):
        raise SafetyError(f"Plan contains a no-op move: {src}")
    return src, destination


def apply_plan(args: argparse.Namespace) -> Path:
    if not args.plan:
        raise SafetyError("--apply requires --plan PATH from a completed dry run.")
    plan_path = Path(args.plan).resolve()
    plan = json.loads(plan_path.read_text(encoding="utf-8"))
    source = validate_source(Path(plan["source"]))
    archive = Path(plan["backup"]["archive"])
    receipt = Path(plan["backup"]["receipt"])
    report_dir = plan_path.parent
    seven_zip = find_7z(args.seven_zip, source)

    if plan.get("program_version") != PROGRAM_VERSION:
        raise SafetyError(
            f"Plan version {plan.get('program_version')} does not match "
            f"program {PROGRAM_VERSION}."
        )
    if plan.get("settings", {}).get("backup_exclusions"):
        raise SafetyError(
            "This plan used backup exclusions. It cannot authorize automatic "
            "moves; create a new plan without --exclude."
        )
    verify_existing_backup(
        archive=archive,
        receipt=receipt,
        source=source,
        seven_zip=seven_zip,
        expected_snapshot=plan["source_snapshot"],
        report_dir=report_dir,
    )

    print(f"Re-fingerprinting {source.drive} immediately before the first move...")
    current = snapshot_drive(source)
    if asdict(current) != plan["source_snapshot"]:
        raise SafetyError(
            f"{source.drive} no longer matches the reviewed plan and verified backup. No files "
            "were moved. Run a fresh dry run."
        )

    moves: list[dict[str, Any]] = plan.get("moves", [])
    seen_sources: set[str] = set()
    seen_destinations: set[str] = set()
    validated: list[tuple[dict[str, Any], Path, Path]] = []
    for move in moves:
        src, destination = validate_move(move, source)
        src_key, destination_key = normalized(src), normalized(destination)
        if src_key in seen_sources or destination_key in seen_destinations:
            raise SafetyError("Plan repeats a source or destination path.")
        if not src.exists():
            raise SafetyError(f"Planned source is missing: {src}")
        if destination.exists():
            raise SafetyError(f"Planned destination already exists: {destination}")
        seen_sources.add(src_key)
        seen_destinations.add(destination_key)
        validated.append((move, src, destination))

    journal_path = report_dir / f"D_drive_apply_{timestamp_slug()}.json"
    journal: dict[str, Any] = {
        "program_version": PROGRAM_VERSION,
        "started_utc": now_utc(),
        "completed_utc": None,
        "source_plan": str(plan_path),
        "backup_archive": str(archive),
        "status": "in_progress",
        "applied_moves": [],
    }
    atomic_write_json(journal_path, journal)

    print(f"Applying {len(validated):,} reviewed moves...")
    try:
        for index, (move, src, destination) in enumerate(validated, start=1):
            destination.parent.mkdir(parents=True, exist_ok=True)
            journal_entry = {
                "kind": move.get("kind"),
                "source": str(src),
                "destination": str(destination),
                "status": "pending",
                "started_utc": now_utc(),
            }
            journal["applied_moves"].append(journal_entry)
            atomic_write_json(journal_path, journal)
            shutil.move(str(src), str(destination))
            journal_entry["status"] = "applied"
            journal_entry["applied_utc"] = now_utc()
            atomic_write_json(journal_path, journal)
            print(
                f"  {index:,}/{len(validated):,}: {src} -> {destination}"
            )
    except BaseException as exc:
        journal["status"] = "partial_failure"
        journal["error"] = repr(exc)
        atomic_write_json(journal_path, journal)
        raise SafetyError(
            "A move failed. Earlier moves remain journaled and recoverable via "
            f"--rollback. Journal: {journal_path}. Error: {exc}"
        ) from exc

    journal["status"] = "complete"
    journal["completed_utc"] = now_utc()
    atomic_write_json(journal_path, journal)
    print(f"Apply complete. Rollback journal: {journal_path}")
    return journal_path


def rollback(journal_argument: str) -> None:
    journal_path = Path(journal_argument).resolve()
    journal = json.loads(journal_path.read_text(encoding="utf-8"))
    moves = list(journal.get("applied_moves", []))
    if not moves:
        print("Journal contains no applied moves; nothing to roll back.")
        return

    validated: list[tuple[Path, Path]] = []
    for move in reversed(moves):
        original = Path(move["source"]).resolve()
        current = Path(move["destination"]).resolve()
        if current.exists() and not original.exists():
            validated.append((current, original))
        elif original.exists() and not current.exists():
            # A pending journal entry may have been persisted before its move.
            continue
        elif original.exists() and current.exists():
            raise SafetyError(f"Cannot roll back without overwriting: {original}")
        else:
            raise SafetyError(
                f"Cannot roll back; both original and moved item are missing: "
                f"{original} / {current}"
            )

    for current, original in validated:
        original.parent.mkdir(parents=True, exist_ok=True)
        shutil.move(str(current), str(original))
        print(f"Restored: {current} -> {original}")
    journal["status"] = "rolled_back"
    journal["rolled_back_utc"] = now_utc()
    atomic_write_json(journal_path, journal)
    print(f"Rollback complete: {journal_path}")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Back up, verify, deduplicate, and conservatively organize D: or E:.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=(
            "The default is --dry-run. It creates the required safety backup, "
            "but never moves source data. Duplicates are quarantined, never deleted."
        ),
    )
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--dry-run",
        action="store_true",
        help="Create/verify backup and write a move plan (default).",
    )
    mode.add_argument(
        "--apply", action="store_true", help="Apply a previously reviewed --plan."
    )
    mode.add_argument(
        "--rollback", metavar="JOURNAL", help="Reverse moves in an apply journal."
    )
    parser.add_argument(
        "--source",
        default="D:\\",
        help="Source drive root; safety-locked to D:\\ or E:\\ (default: D:\\).",
    )
    parser.add_argument(
        "--backup-dir",
        help="Required in dry-run mode; must be outside the source drive.",
    )
    parser.add_argument(
        "--plan", help="Plan JSON produced by dry-run; required with --apply."
    )
    parser.add_argument("--seven-zip", help="Explicit path to 7z.exe/7zz.exe.")
    parser.add_argument(
        "--loose-dir",
        action="append",
        default=[],
        help="Additional folder inside the source drive whose files may be moved; repeatable.",
    )
    parser.add_argument(
        "--include-known-folders",
        action="store_true",
        help="Also propose conservatively recognized top-level folder moves.",
    )
    parser.add_argument(
        "--include-repositories",
        action="store_true",
        help="Allow moves inside detected Git/Hg/SVN working trees (risky).",
    )
    parser.add_argument(
        "--exclude",
        action="append",
        default=[],
        help="7-Zip recursive exclusion. Such a plan cannot be applied.",
    )
    parser.add_argument(
        "--allow-tight-destination",
        action="store_true",
        help="Skip worst-case free-space requirement on the backup volume.",
    )
    parser.add_argument(
        "--hash-workers",
        type=int,
        default=min(8, max(2, os.cpu_count() or 2)),
        help="Parallel MD5 readers (default: up to 8).",
    )
    encryption = parser.add_mutually_exclusive_group()
    encryption.add_argument(
        "--encrypt",
        dest="encrypt",
        action="store_true",
        help="Encrypt archive data and filenames (default).",
    )
    encryption.add_argument(
        "--no-encrypt",
        dest="encrypt",
        action="store_false",
        help="Create an unencrypted archive.",
    )
    parser.set_defaults(encrypt=True)
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        assert_windows()
        if args.hash_workers < 1:
            raise SafetyError("--hash-workers must be at least 1.")
        if args.rollback:
            rollback(args.rollback)
        elif args.apply:
            apply_plan(args)
        else:
            if not args.backup_dir:
                raise SafetyError(
                    "Dry-run mode requires --backup-dir on a volume other than the source drive."
                )
            create_plan(args)
        return 0
    except (SafetyError, OSError, KeyError, json.JSONDecodeError) as exc:
        print(f"\nSAFETY STOP: {exc}", file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        print(
            "\nCancelled. No unjournaled move is intentionally left behind.",
            file=sys.stderr,
        )
        return 130


if __name__ == "__main__":
    raise SystemExit(main())
