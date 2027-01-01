#!/usr/bin/env python3
"""Add, update, remove and check ACF-3 community dupe packs (data_static/acf_public_dupes + materials/acf_public_dupes).

Run with python -I. Submissions are read straight from the zip; nothing from it touches disk until it has been validated,
and its pack file is never copied: pack.json is written out again from the parsed values. Submissions may hold pack.json or the
older SQL pack.txt. The issue workflow in .github/workflows/dupe-submission.yml runs this too.
"""
import argparse
import io
import json
import lzma
import math
import re
import sqlite3
import struct
import sys
import zipfile
import zlib
from pathlib import Path, PurePosixPath

DEFAULT_REPO = Path(__file__).resolve().parents[2]
DUPE_DIR = Path("data_static/acf_public_dupes")
IMAGE_DIR = Path("materials/acf_public_dupes")
PACK_COLS = ("packid", "packname", "author", "contact")
PACK_FILES = ("pack.json", "pack.txt")
DUPE_COLS = ("path", "name", "cost", "weight", "type", "mobility", "packid", "description", "preview")
ID_RE = re.compile(r"^[a-z0-9][a-z0-9_\-]*$")
IMAGE_SIZE = 256
# Against zip bombs; the largest published dupe is 79 KB, 0.7 MB unpacked and 65 thousand values
MAX_MEMBERS = 200
MAX_TOTAL = 64 * 1024 * 1024
MAX_MEMBER = 32 * 1024 * 1024
MAX_PACK_FILE = 1024 * 1024
MAX_DUPE = 200 * 1024  # same limit as the wiki's submission page
MAX_DECODED = 32_000_000  # same limit as AdvDupe2.MaxDupeSize
MAX_VALUES = 2_000_000
MAX_CHIPS = 8_000_000  # all of a dupe's chips together, the largest published ones are 41 KB
MAX_PIXELS = 50_000_000
TONNES_SUSPECT = 200  # weights are in kg, anything below this is probably tonnes
JUNK = ("__MACOSX/", ".DS_Store", "Thumbs.db", "desktop.ini")


class Fail(Exception):
	pass


# ---------- pack.json, and the older SQL pack.txt in submissions ----------

def crc(data):
	"""Same string as util.CRC in game."""
	return str(zlib.crc32(data))


def clean_text(value, field, allow_newlines=False):
	if value is None:
		return ""
	if not isinstance(value, str):
		raise Fail(f"{field} {value!r} is not text")
	value = value.replace("\r\n", "\n").replace("\r", "\n").strip()
	for ch in value:
		if ord(ch) < 32 and ch not in ("\n\t" if allow_newlines else "\t"):
			raise Fail(f"{field} contains control character {ord(ch)}")
	return value


def parse_sql(text, schema, label):
	"""Runs pack.txt against the real schema in memory, allowing only literal INSERTs into the two tables."""
	db = sqlite3.connect(":memory:")
	db.executescript(schema)
	denied = []

	def authorize(action, arg1, arg2, _db, _trigger):
		if action == sqlite3.SQLITE_INSERT and arg1 in ("PackData", "DupeData"):
			return sqlite3.SQLITE_OK
		# Multi-row VALUES compiles to a compound SELECT; reads and functions stay denied, so it can only hold literals
		if action in (sqlite3.SQLITE_TRANSACTION, sqlite3.SQLITE_SELECT):
			return sqlite3.SQLITE_OK
		denied.append((action, arg1, arg2))
		return sqlite3.SQLITE_DENY

	db.set_authorizer(authorize)
	try:
		db.executescript(text)
	except sqlite3.Error as err:
		extra = f" (blocked action {denied[0]})" if denied else ""
		raise Fail(f"{label}: pack.txt is not plain INSERTs into PackData/DupeData: {err}{extra}")
	db.set_authorizer(None)
	packs = [dict(zip(PACK_COLS, r)) for r in db.execute("SELECT packid, packname, author, contact FROM PackData")]
	dupes = [dict(zip(DUPE_COLS, r)) for r in db.execute(
		"SELECT path, name, cost, weight, type, mobility, packid, description, preview FROM DupeData ORDER BY dupeid")]
	db.close()
	if len(packs) != 1:
		raise Fail(f"{label}: pack.txt must insert exactly one PackData row, found {len(packs)}")
	for d in dupes:
		d["measured"] = {"cost": d.pop("cost"), "weight": d.pop("weight")}
	return normalize(packs[0], dupes, label)


def parse_json(text, label):
	def constant(name):
		raise Fail(f"{label}: pack.json holds {name}")

	try:
		data = json.loads(text, parse_constant=constant)
	except (ValueError, RecursionError) as err:
		raise Fail(f"{label}: pack.json is not valid JSON: {err}")
	if not isinstance(data, dict) or not isinstance(data.get("dupes"), list) or not all(isinstance(d, dict) for d in data["dupes"]):
		raise Fail(f"{label}: pack.json must be an object with a list of dupes")
	pack = {"packid": data.get("packid"), "packname": data.get("name"), "author": data.get("author"), "contact": data.get("contact"), "github": data.get("github")}
	dupes = [{**{c: d.get(c) for c in ("path", "name", "type", "mobility", "description", "preview", "measured", "nobots")}, "packid": pack["packid"]} for d in data["dupes"]]
	return normalize(pack, dupes, label)


def normalize(pack, dupes, label):
	github = clean_text(pack.get("github"), "github")
	pack = {
		"packid": clean_text(pack["packid"], "packid"),
		"packname": clean_text(pack["packname"], "packname"),
		"author": clean_text(pack["author"], "author"),
		"contact": clean_text(pack["contact"], "contact"),
	}
	if not ID_RE.match(pack["packid"]):
		raise Fail(f"{label}: packid {pack['packid']!r} must be lowercase letters, digits, _ or -")
	if not pack["packname"]:
		raise Fail(f"{label}: packname is empty")
	if github:  # Who may update the pack through a GitHub issue
		pack["github"] = github
	out, seen = [], set()
	for d in dupes:
		path = clean_text(d["path"], "path")
		where = f"{label}: dupe {path!r}"
		if not ID_RE.match(path):
			raise Fail(f"{where}: path must be lowercase letters, digits, _ or -")
		if path in seen:
			raise Fail(f"{where}: listed twice")
		seen.add(path)
		if d["packid"] != pack["packid"]:
			raise Fail(f"{where}: packid {d['packid']!r} does not match the pack's {pack['packid']!r}")
		row = {"path": path, "packid": pack["packid"]}
		if not isinstance(d["measured"], dict):
			raise Fail(f"{where}: measured is missing")
		row["measured"] = dict(d["measured"])
		for col in ("cost", "weight"):
			value = row["measured"].get(col)
			if not isinstance(value, (int, float)) or isinstance(value, bool) or not math.isfinite(value):
				raise Fail(f"{where}: {col} {value!r} is not a number")
			row["measured"][col] = int(value) if value == int(value) else value
		for col in ("name", "type", "mobility"):
			row[col] = clean_text(d[col], col)
			if not row[col]:
				raise Fail(f"{where}: {col} is empty")
		row["description"] = clean_text(d["description"], "description", allow_newlines=True)
		preview = clean_text(d.get("preview"), "preview", allow_newlines=True)
		if preview:  # Shown when hovering over the tile; the description holds the controls
			row["preview"] = preview
		if d.get("nobots") is True:  # Bots in Advance and Secure leave it alone; listed only when true
			row["nobots"] = True
		out.append(row)
	if not out:
		raise Fail(f"{label}: the pack lists no dupes")
	return pack, out


def render_pack(pack, dupes):
	data = {"packid": pack["packid"], "name": pack["packname"], "author": pack["author"], "contact": pack["contact"]}
	if "github" in pack:
		data["github"] = pack["github"]
	data["dupes"] = [{c: d[c] for c in ("path", "name", "type", "mobility", "description", "preview", "nobots", "measured") if c in d} for d in dupes]
	return json.dumps(data, indent="\t", ensure_ascii=False, allow_nan=False) + "\n"


def decode_text(data, label):
	try:
		return data.decode("utf-8-sig")
	except UnicodeDecodeError:
		print(f"  ! {label}: not UTF-8, read as cp1252")
		return data.decode("cp1252")


# ---------- dupes and images ----------

def check_dupe(data, label):
	"""Mirrors AdvDupe2.Decode up to decompression; returns the info block."""
	if len(data) > MAX_DUPE:
		raise Fail(f"{label}: {len(data)} bytes, over the {MAX_DUPE} limit")
	if data[:4] != b"AD2F":
		raise Fail(f"{label}: not an AdvDupe2 file (starts with {data[:4]!r})")
	rev = data[4]
	end = data.find(b"\x02", 6)
	if end < 0:
		raise Fail(f"{label}: malformed info block")
	fields = data[6:end].split(b"\x01")
	info = {fields[i].decode("utf-8", "replace"): fields[i + 1] for i in range(0, len(fields) - 1, 2)}
	check = info.get("check")
	if check != b"\r\n\t\n":
		hint = "newlines homogenized in transfer" if check == b"\n\t\n" else "newline replacements"
		raise Fail(f"{label}: dupe corrupted by {hint}; ask for the original file")
	body = data[end + 2:]
	if rev in (3, 4, 5):
		if rev == 3:
			body = body.replace(b"\r\n", b"\n")
		try:
			out = lzma.LZMADecompressor(format=lzma.FORMAT_ALONE).decompress(body, MAX_DECODED + 1)
		except lzma.LZMAError as err:
			raise Fail(f"{label}: dupe body does not decompress ({err})")
		if not out:
			raise Fail(f"{label}: dupe body is empty")
		if len(out) > MAX_DECODED:
			raise Fail(f"{label}: unpacks to over {MAX_DECODED} bytes, the game would refuse it")
	elif rev > 5:
		raise Fail(f"{label}: AdvDupe2 revision {rev} is newer than the codec (5)")
	else:
		print(f"  ! {label}: legacy AdvDupe2 revision {rev}, body not checked")
		out = None
	return {k: v.decode("utf-8", "replace") for k, v in info.items()}, rev, out


# ---------- Starfall and Expression 2 chips ----------

def library(name):
	"""Any use of a Starfall library: calls, indexing and aliasing, over line breaks and comments. Prose in comments can match too."""
	return re.compile(rf"(?<![\w.:]){name}(?!\w)(?=\s*(?:\.\s*\w|\[|--))|[=(,{{\[]\s*{name}(?!\w)(?!\s*=[^=])")


COMMON_FLAGS = [
	("web address", re.compile(r"https?://", re.I)),
	("very long line, may be encoded", re.compile(r"^[^\n]{1000,}", re.M)),
	("many escaped characters, may be encoded", re.compile(r"(?:\\(?:\d{1,3}|x[0-9a-fA-F]{2})[^\n\\]?){8,}")),
]
FLAGS = {
	"Starfall": [
		("files", library("file")),
		("web requests", library("http")),
		("web requests", re.compile(r"\b(?:loadURL|setTextureURL)\b")),
		("sockets", library("(?:web)?socket")),
		("SQL", library("sql")),
		("console commands", re.compile(r"\bconcmd\b")),
		("clipboard", re.compile(r"\bsetClipboardText\b")),
		("permission request", re.compile(r"\bsetupPermissionRequest\b")),
		("runs code from strings", re.compile(r"\bloadstring\b")),
		("environment access, can hide calls", re.compile(r"\b(?:[gs]etfenv|_G|_ENV)\b")),
	] + COMMON_FLAGS,
	"Expression 2": [
		("files", re.compile(r"\b(?:file(?:Load|Read|Write|Append|List|Can|Name|Status|Clk)\w*|runOnFile|runOnList)\b")),
		("web requests", re.compile(r"\b(?:http[A-Z]\w*|runOnHTTP)\b")),
		("console commands", re.compile(r"\bconcmd\b")),
		("uploads code to other chips", re.compile(r"\bremote(?:Upload|SetCode)\w*\b")),
		("calls functions by name, can hide calls", re.compile(r"\"[^\"\n]*\"\s*\(")),
	] + COMMON_FLAGS,
}


class DupeReader:
	"""Reads an AdvDupe2 revision 3-5 body like sh_codec.lua. Keeps every table, so chips are found wherever they sit."""

	def __init__(self, data, rev):
		self.data, self.pos, self.rev, self.tables, self.values = data, 0, rev, [], 0

	def take(self, count):
		out = self.data[self.pos:self.pos + count]
		if len(out) != count:
			raise EOFError("dupe data ends early")
		self.pos += count
		return out

	def read(self):
		self.values += 1
		if self.values > MAX_VALUES:
			raise ValueError(f"over {MAX_VALUES} values")
		tag = self.take(1)[0]
		if tag >= 254:  # table, array
			out, index = {}, 0
			self.tables.append(out)
			while (item := self.read()) is not None:
				if tag == 255:
					key = id(item) if isinstance(item, dict) else item
					out[key] = self.read()
				else:
					index += 1
					out[index] = item
			return out
		if tag in (252, 253):
			return tag == 253
		if tag == 251:
			return struct.unpack("<d", self.take(8))[0]
		if tag in (249, 250):
			return struct.unpack("<3d", self.take(24))
		if tag == 248:
			if self.rev == 5:
				return self.take(struct.unpack("<I", self.take(4))[0])
			out = self.take(self.data.index(0, self.pos) - self.pos)
			self.pos += 1
			return out
		if tag == 247:
			if self.rev < 5:
				self.tables.append(None)
			ref = struct.unpack("<h", self.take(2))[0]
			return self.tables[ref - 1] if 0 < ref <= len(self.tables) else None
		if tag == (246 if self.rev == 5 else 0):
			return None
		return self.take(tag)


def source_text(data):
	return data.decode("utf-8", "replace").replace("\r\n", "\n").replace("\r", "\n")


def starfall_files(starfall):
	"""{file name: source} of an SFDupeInfo.starfall table; mirrors SF.DecompressFiles and the legacy branch in PostEntityPaste."""
	if isinstance(starfall.get(b"source"), dict):
		return {source_text(k): source_text(v.replace(b"\5", b"\n").replace(b"\4", b'"')) for k, v in starfall[b"source"].items()}
	if starfall.get(b"files") == b"":
		return {}
	data = lzma.LZMADecompressor(format=lzma.FORMAT_ALONE).decompress(starfall[b"files"], MAX_CHIPS + 1)
	if len(data) > MAX_CHIPS:
		raise ValueError(f"a chip unpacks to over {MAX_CHIPS} bytes")
	pos, headers, files = 8, [], {}
	for _ in range(struct.unpack_from("<I", data, 4)[0]):
		length = struct.unpack_from("<I", data, pos)[0]
		name = data[pos + 4:pos + 4 + length]
		headers.append((name, struct.unpack_from("<I", data, pos + 4 + length)[0]))
		pos += 8 + length
	for name, size in headers:
		if pos + size > len(data):
			raise EOFError("chip data ends early")
		files[source_text(name)] = source_text(data[pos:pos + size])
		pos += size
	return files


def expression_files(ent):
	files = {source_text(ent.get(b"_name") or b"generic"): source_text(ent[b"_original"].replace(b"\xa3", b'"').replace(b"\x80", b"\n"))}
	includes = ent.get(b"inc_files")
	for name, code in includes.items() if isinstance(includes, dict) else ():
		files[f"include {source_text(name)}"] = source_text(code)
	return files


def find_chips(body, rev):
	"""[(language, name, {file name: source})] for every chip in a decompressed dupe body."""
	reader = DupeReader(body, rev)
	reader.read()
	chips, size = [], 0

	def add(language, name, files):
		nonlocal size
		size += sum(map(len, files.values())) + 1000
		if size > MAX_CHIPS:  # Many entities can point at one large chip
			raise ValueError(f"chips hold over {MAX_CHIPS} bytes together")
		chips.append((language, source_text(name), files))

	for table in reader.tables:
		if not table:
			continue
		if isinstance(table.get(b"starfall"), dict):
			add("Starfall", table[b"starfall"].get(b"mainfile") or b"?", starfall_files(table[b"starfall"]))
		if isinstance(table.get(b"_original"), bytes):
			add("Expression 2", table.get(b"_name") or b"generic", expression_files(table))
	return chips


def scan_chips(path, rev, body, dump):
	"""Prints each chip's line count and the calls worth reading; returns warnings. Flags point at code to read, no flags is not proof."""
	if body is None:
		return [f"{path}: chips not scanned, AdvDupe2 revision {rev} is too old to decode"]
	try:
		chips = find_chips(body, rev)
	except (ValueError, TypeError, AttributeError, KeyError, EOFError, RecursionError, struct.error, lzma.LZMAError) as err:
		return [f"{path}: chips could NOT be scanned ({type(err).__name__}: {err}); inspect the dupe by hand"]
	if not chips:
		print("    no Starfall or Expression 2 chips")
	warnings = []
	for number, (language, name, files) in enumerate(chips, 1):
		total = sum(len(code.splitlines()) for code in files.values())
		print(f"    chip {number}: {language} {name!r}, {total} lines in {len(files)} file(s)")
		found = {}
		for index, (file, code) in enumerate(files.items(), 1):
			lines = code.split("\n")
			print(f"      {file!r}: {len(code.splitlines())} lines")
			hits = set()
			for label, pattern in FLAGS[language]:
				for match in pattern.finditer(code):
					start = match.start() + len(match.group()) - len(match.group().lstrip())
					hits.add((code.count("\n", 0, start) + 1, label))
			for line, label in sorted(hits):
				found[label] = found.get(label, 0) + 1
				print(f"        ! line {line}, {label}: {lines[line - 1].strip()[:120]!r}")
			if dump:  # Names come from us, never from the chip
				write_bytes(Path(dump) / f"{path}_chip{number}_{index}.txt", f"{language} {file!r}\n\n{code}".encode("utf-8"), False)
		if found:
			warnings.append(f"{path}: chip {number} ({language} {name!r}) has {', '.join(f'{label} x{n}' for label, n in found.items())}")
	return warnings


def prepare_image(data, label):
	"""Returns (jpeg bytes, note); converts anything that is not a 256x256 baseline RGB JPEG."""
	try:
		from PIL import Image
	except ImportError:
		if data[:3] != b"\xff\xd8\xff":
			raise Fail(f"{label}: not a JPEG and Pillow is not installed to convert it")
		return data, "unchecked, Pillow missing"
	try:
		img = Image.open(io.BytesIO(data))
		if img.width * img.height > MAX_PIXELS:
			raise ValueError(f"{img.width}x{img.height} is too large")
		img.load()
	except Exception as err:
		raise Fail(f"{label}: unreadable image ({err})")
	progressive = img.info.get("progressive") or img.info.get("progression")
	if img.format == "JPEG" and img.size == (IMAGE_SIZE, IMAGE_SIZE) and img.mode == "RGB" and not progressive:
		return data, None
	note = f"converted from {img.format} {img.size[0]}x{img.size[1]} {img.mode}" + (" progressive" if progressive else "")
	img = img.convert("RGB")
	w, h = img.size
	side = min(w, h)
	img = img.crop(((w - side) // 2, (h - side) // 2, (w + side) // 2, (h + side) // 2))
	img = img.resize((IMAGE_SIZE, IMAGE_SIZE), Image.LANCZOS)
	buf = io.BytesIO()
	img.save(buf, "JPEG", quality=90)
	return buf.getvalue(), note


# ---------- zip ----------

def read_submission(zip_path):
	"""Returns (pack file name, its text, {path: dupe bytes}, {path: image bytes}, [ignored names])."""
	def read(zi, limit):
		if zi.file_size > limit:
			raise Fail(f"zip member {zi.filename!r} is {zi.file_size} bytes, over the {limit} limit")
		if zi.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
			raise Fail(f"zip member {zi.filename!r} uses an unusual compression method")
		with z.open(zi) as f:
			return f.read(zi.file_size)  # Without a size it unpacks everything, even past what the zip claims

	with zipfile.ZipFile(zip_path) as z:
		if len(z.infolist()) > MAX_MEMBERS:
			raise Fail(f"the zip has {len(z.infolist())} members, over the {MAX_MEMBERS} limit")
		total = sum(zi.file_size for zi in z.infolist())
		if total > MAX_TOTAL:
			raise Fail(f"the zip unpacks to {total} bytes, over the {MAX_TOTAL} limit")
		members = []
		for zi in z.infolist():
			name = zi.filename.replace("\\", "/")
			if zi.is_dir() or any(j in name for j in JUNK):
				continue
			parts = PurePosixPath(name).parts
			if name.startswith("/") or ".." in parts or ":" in name:
				raise Fail(f"zip member {name!r} has an unsafe path")
			members.append((name, zi))
		packs = [n for n, _ in members if PurePosixPath(n).name.lower() in PACK_FILES]
		if len(packs) != 1:
			raise Fail(f"expected one pack.json or pack.txt in the zip, found {packs or 'none'}")
		kind = PurePosixPath(packs[0]).name.lower()
		root = packs[0][: -len(kind)]
		dupes, images, ignored = {}, {}, []
		for name, zi in members:
			rel = name[len(root):] if name.startswith(root) else None
			p = PurePosixPath(rel) if rel else None
			if p and len(p.parts) == 2 and p.parts[0].lower() == "dupes" and p.suffix.lower() == ".txt":
				dupes[p.stem.lower()] = read(zi, MAX_DUPE)
			elif p and len(p.parts) == 2 and p.parts[0].lower() == "images" and p.suffix.lower() in (".jpg", ".jpeg", ".png"):
				if p.stem.lower() in images:
					raise Fail(f"two images for {p.stem!r}")
				images[p.stem.lower()] = read(zi, MAX_MEMBER)
			elif name != packs[0]:
				ignored.append(name)
		return kind, decode_text(read(z.getinfo(packs[0]), MAX_PACK_FILE), kind), dupes, images, ignored


# ---------- repo ----------

class Repo:
	def __init__(self, root):
		self.root = Path(root)
		if not (self.root / DUPE_DIR / "schema.txt").is_file():
			raise Fail(f"{self.root} has no {DUPE_DIR}/schema.txt; pass --repo")
		self.schema = (self.root / DUPE_DIR / "schema.txt").read_text(encoding="utf-8")

	def dupe_file(self, packid, path):
		return self.root / DUPE_DIR / packid / f"{path}.txt"

	def image_file(self, packid, path):
		return self.root / IMAGE_DIR / packid / f"{path}.jpg"

	def pack_file(self, packid):
		return self.root / DUPE_DIR / packid / "pack.json"

	def pack_ids(self):
		return sorted(p.name for p in (self.root / DUPE_DIR).iterdir() if p.is_dir())

	def load(self, packid):
		f = self.pack_file(packid)
		if not f.is_file():
			return None
		return parse_json(f.read_text(encoding="utf-8-sig"), f"repo {packid}")

	def load_all(self):
		out = {}
		for pid in self.pack_ids():
			try:
				loaded = self.load(pid)
			except Fail as err:
				print(f"  ! {err}")
				continue
			if loaded:
				out[pid] = loaded
		return out


def write_bytes(path, data, dry):
	if not dry:
		path.parent.mkdir(parents=True, exist_ok=True)
		path.write_bytes(data)


def remove_file(path, dry):
	if path.exists() and not dry:
		path.unlink()


def prune_dirs(repo, packid, dry):
	for base in (DUPE_DIR, IMAGE_DIR):
		d = repo.root / base / packid
		if d.is_dir() and not any(d.iterdir()) and not dry:
			d.rmdir()


def same_rows(a, b):
	return a is not None and a[0] == b[0] and a[1] == b[1]


def describe(d):
	return f"{d['name']} ({d['type']}, {d['mobility']}, cost {d['measured']['cost']}, weight {d['measured']['weight']})"


# ---------- commands ----------

def cmd_add(args):
	repo = Repo(args.repo)
	dry = args.dry_run
	kind, text, zip_dupes, zip_images, ignored = read_submission(args.zip)
	pack, dupes = parse_json(text, "submission") if kind == "pack.json" else parse_sql(text, repo.schema, "submission")
	removed = json.loads(text).get("removed", []) if kind == "pack.json" else []  # Published dupes the author took out on the wiki's page
	if not isinstance(removed, list):
		raise Fail("submission: removed must be a list")
	pid = pack["packid"]
	all_packs = repo.load_all()
	existing = all_packs.get(pid)
	if existing is None and (repo.root / DUPE_DIR / pid).exists():
		raise Fail(f"{DUPE_DIR / pid} exists but has no readable pack.json; fix it by hand first")

	print(f"Pack {pid!r}: {pack['packname']} by {pack['author']!r} (contact {pack['contact']!r})")
	print("  updating existing pack" if existing else "  new pack")
	warnings, changes = [], []

	pack.pop("github", None)  # Never taken from the submission
	owner = existing[0].get("github", "") if existing else ""
	verified = bool(args.github and owner)
	if args.github:
		if owner and owner.lower() != args.github.lower():
			raise Fail(f"this pack belongs to the GitHub user {owner}, so {args.github} can't update it")
		if existing and not owner:
			warnings.append(f"this pack has no GitHub user yet; make sure {args.github} is its author {existing[0]['author']!r}, as merging lets them update it from now on")
			changes.append(f"Save the GitHub user of {existing[0]['packname']}")
		owner = owner or args.github
	if owner:
		pack["github"] = owner

	if existing:
		old = existing[0]
		if (old["author"], old["contact"]) != (pack["author"], pack["contact"]):
			msg = f"author/contact changes from {old['author']!r}/{old['contact']!r} to {pack['author']!r}/{pack['contact']!r}"
			if not (args.allow_author_change or verified):
				raise Fail(f"{msg}; confirm it is the same person, then pass --allow-author-change")
			warnings.append(msg)
		if old["packname"] != pack["packname"]:
			changes.append(f"Rename pack {old['packname']} to {pack['packname']}")
	for opid, (opack, _) in all_packs.items():
		if opid != pid and ((pack["author"] and opack["author"] == pack["author"]) or (pack["contact"] and opack["contact"] == pack["contact"])):
			warnings.append(f"same author or contact as existing pack {opid!r} ({opack['packname']}); if this replaces it, run: remove {opid}")

	known_types = {d["type"] for p, (_, ds) in all_packs.items() if p != pid for d in ds}
	known_mob = {d["mobility"] for p, (_, ds) in all_packs.items() if p != pid for d in ds}

	# Validate everything before writing anything
	plan_writes = []  # (path, bytes)
	merged = {d["path"]: d for d in existing[1]} if existing else {}
	order = [d["path"] for d in existing[1]] if existing else []
	for d in dupes:
		path = d["path"]
		dfile, ifile = repo.dupe_file(pid, path), repo.image_file(pid, path)
		state = "update" if path in merged else "add"
		if path in zip_dupes:
			info, rev, body = check_dupe(zip_dupes[path], f"dupes/{path}.txt")
			if not (dfile.is_file() and dfile.read_bytes() == zip_dupes[path]):
				plan_writes.append((dfile, zip_dupes[path]))
				print(f"  dupe  {path}.txt  {len(zip_dupes[path])} bytes, saved {info.get('date', '?')} {info.get('time', '?')} by {info.get('name', '?')!r}")
			else:
				print(f"  dupe  {path}.txt  unchanged")
			warnings += scan_chips(path, rev, body, args.dump_chips)
		elif dfile.is_file():
			print(f"  dupe  {path}.txt  not in zip, keeping the repo copy")
		else:
			raise Fail(f"dupe {path!r} is listed in {kind} but dupes/{path}.txt is missing from the zip")
		if path in zip_images:
			img, note = prepare_image(zip_images[path], f"images/{path}")
			if note:
				warnings.append(f"image {path}: {note}")
			if not (ifile.is_file() and ifile.read_bytes() == img):
				plan_writes.append((ifile, img))
				print(f"  image {path}.jpg{'  (' + note + ')' if note else ''}")
			else:
				print(f"  image {path}.jpg  unchanged")
		elif ifile.is_file():
			print(f"  image {path}.jpg  not in zip, keeping the repo copy")
		else:
			raise Fail(f"dupe {path!r} has no image: images/{path}.jpg is missing from the zip")
		# The repo's measurements stand for as long as the dupe file is unchanged
		stated = {c: d["measured"][c] for c in ("cost", "weight")}
		kept = merged[path]["measured"] if path in merged else {}
		if path in merged and "nobots" in merged[path]:
			d["nobots"] = True
		if path in merged and "preview" in merged[path]:
			d.setdefault("preview", merged[path]["preview"])
		if kept and (path not in zip_dupes or (dfile.is_file() and dfile.read_bytes() == zip_dupes[path])):
			d["measured"] = kept
			if any(kept[c] != stated[c] for c in stated):
				warnings.append(f"{path}: keeping the measured cost {kept['cost']} and weight {kept['weight']}, the submission says {stated['cost']} and {stated['weight']}")
		else:
			d["measured"] = stated
			warnings.append(f"{path}: cost and weight are the author's, not measured")
		if d["measured"]["weight"] < TONNES_SUSPECT:
			warnings.append(f"{path}: weight {d['measured']['weight']} looks like tonnes, packs use kg")
		if d["type"] not in known_types:
			warnings.append(f"{path}: type {d['type']!r} is new (in use: {', '.join(sorted(known_types))})")
		if d["mobility"] not in known_mob:
			warnings.append(f"{path}: mobility {d['mobility']!r} is new (in use: {', '.join(sorted(known_mob))})")
		touched = any(p in (dfile, ifile) for p, _ in plan_writes) or merged.get(path) != d
		if state == "add":
			changes.append(f"Add {d['name']}")
			order.append(path)
		elif touched:
			changes.append(f"Update {d['name']}")
		merged[path] = d

	for name in ignored:
		warnings.append(f"ignored zip member {name!r}")
	listed = {d["path"] for d in dupes}
	for name in set(zip_dupes) | set(zip_images):
		if name not in listed:
			warnings.append(f"zip has files for {name!r} but {kind} does not list it; not added")

	plan_removes = []
	if existing:
		unlisted = [p for p in order if p not in listed]
		dropped = [p for p in unlisted if args.replace or p in removed]
		for p in dropped:
			changes.append(f"Remove {merged[p]['name']}")
			plan_removes += [repo.dupe_file(pid, p), repo.image_file(pid, p)]
		order = [p for p in order if p not in dropped]
		kept = [p for p in unlisted if p not in dropped]
		if dropped:
			print(f"  removed: {', '.join(dropped)}")
		if kept:
			print(f"  kept, not in submission: {', '.join(kept)} (pass --replace to drop them)")

	new_state = (pack, [merged[p] for p in order])
	if not same_rows(existing, new_state):
		plan_writes.append((repo.pack_file(pid), render_pack(*new_state).encode("utf-8")))
		print("  pack.json written from parsed values")
	else:
		print("  pack.json unchanged")

	for p, data in plan_writes:
		write_bytes(p, data, dry)
	for p in plan_removes:
		remove_file(p, dry)
	prune_dirs(repo, pid, dry)

	report(warnings, changes, pack, dry, bool(plan_writes or plan_removes))


def cmd_remove(args):
	repo = Repo(args.repo)
	dry = args.dry_run
	loaded = repo.load(args.packid)
	if not loaded:
		raise Fail(f"no pack {args.packid!r} in {DUPE_DIR}")
	pack, dupes = loaded
	changes = []
	if not args.dupes:
		for base in (DUPE_DIR, IMAGE_DIR):
			d = repo.root / base / args.packid
			if d.is_dir():
				for f in sorted(d.iterdir()):
					print(f"  - {f.relative_to(repo.root)}")
					remove_file(f, dry)
		prune_dirs(repo, args.packid, dry)
		changes.append(f"Remove pack {pack['packname']}")
	else:
		paths = {d["path"]: d for d in dupes}
		missing = [p for p in args.dupes if p not in paths]
		if missing:
			raise Fail(f"{args.packid} has no dupes {missing}; it has {sorted(paths)}")
		keep = [d for d in dupes if d["path"] not in args.dupes]
		if not keep:
			raise Fail("that would empty the pack; remove the whole pack instead")
		for p in args.dupes:
			for f in (repo.dupe_file(args.packid, p), repo.image_file(args.packid, p)):
				print(f"  - {f.relative_to(repo.root)}")
				remove_file(f, dry)
			changes.append(f"Remove {paths[p]['name']}")
		write_bytes(repo.pack_file(args.packid), render_pack(pack, keep).encode("utf-8"), dry)
	report([], changes, pack, dry, True)


def cmd_measured(args):
	"""Copies what the dupe measuring script found into the packs, for dupes that are still the file it measured."""
	repo = Repo(args.repo)
	results = json.loads(Path(args.file).read_text(encoding="utf-8"))
	for pid, (pack, dupes) in repo.load_all().items():
		changed = False
		for d in dupes:
			new = results.get(f"{pid}/{d['path']}")
			if not new:
				print(f"  - {pid}/{d['path']}: no result")
			elif new.get("crc") != crc(repo.dupe_file(pid, d["path"]).read_bytes()):
				print(f"  ! {pid}/{d['path']}: the dupe changed since it was measured, skipped")
			else:
				new = {c: new[c] for c in ("cost", "weight", "travel", "maxslope") if c in new}
				if "travel" in new:
					new["travel"] = dict(new["travel"])  # GMod writes an empty table as []
				if new != d["measured"]:
					print(f"  {pid}/{d['path']}: {d['measured']} -> {new}")
					d["measured"], changed = new, True
		if changed:
			write_bytes(repo.pack_file(pid), render_pack(*normalize(pack, dupes, pid)).encode("utf-8"), args.dry_run)
	print("Dry run, nothing written." if args.dry_run else "Done.")


def cmd_check(args):
	repo = Repo(args.repo)
	problems = 0
	for pid in repo.pack_ids():
		try:
			loaded = repo.load(pid)
			if not loaded:
				raise Fail(f"{pid}: no pack.json")
			pack, dupes = loaded
			if pack["packid"] != pid:
				raise Fail(f"{pid}: pack.json says packid {pack['packid']!r}, folder is {pid!r}")
		except Fail as err:
			print(f"x {err}")
			problems += 1
			continue
		print(f"{pid}: {pack['packname']} by {pack['author']}, {len(dupes)} dupes")
		listed = set()
		for d in dupes:
			listed.add(d["path"])
			issues = []
			dfile, ifile = repo.dupe_file(pid, d["path"]), repo.image_file(pid, d["path"])
			if dfile.is_file():
				try:
					check_dupe(dfile.read_bytes(), dfile.name)
				except Fail as err:
					issues.append(str(err))
			else:
				issues.append("dupe file missing")
			if ifile.is_file():
				try:
					_, note = prepare_image(ifile.read_bytes(), ifile.name)
					if note:
						issues.append(f"image needs conversion ({note})")
				except Fail as err:
					issues.append(str(err))
			else:
				issues.append("image missing")
			if d["measured"]["weight"] < TONNES_SUSPECT:
				issues.append(f"weight {d['measured']['weight']} looks like tonnes")
			print(f"  {'x' if issues else 'ok'} {d['path']}: {describe(d)}" + "".join(f"\n      {i}" for i in issues))
			problems += bool(issues)
		for base, ext in ((DUPE_DIR, ".txt"), (IMAGE_DIR, ".jpg")):
			d = repo.root / base / pid
			for f in sorted(d.glob("*")) if d.is_dir() else []:
				if f.name != "pack.json" and (f.suffix != ext or f.stem not in listed):
					print(f"  x orphan file {f.relative_to(repo.root)}")
					problems += 1
	orphan_images = set(p.name for p in (repo.root / IMAGE_DIR).iterdir() if p.is_dir()) - set(repo.pack_ids())
	for pid in sorted(orphan_images):
		print(f"x {IMAGE_DIR / pid} has no matching pack")
		problems += 1
	print(f"\n{problems} problem(s)")
	return 1 if problems else 0


def report(warnings, changes, pack, dry, wrote):
	if warnings:
		print("\nWarnings:")
		for w in warnings:
			print(f"  ! {w}")
	print("\n" + ("Dry run, nothing written." if dry else ("Done." if wrote else "Nothing to change.")))
	if changes:
		print(f"\nCommit bullets ({pack['packname']}):")
		for c in changes:
			print(f"- {c}")


def main():
	sys.stdout.reconfigure(encoding="utf-8")  # Player and file names go beyond the Windows console code page
	sys.stderr.reconfigure(encoding="utf-8")
	ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
	ap.add_argument("--repo", default=str(DEFAULT_REPO), help="ACF-3 checkout (default: %(default)s)")
	sub = ap.add_subparsers(dest="cmd", required=True)
	a = sub.add_parser("add", help="add a submission zip, or update the pack it belongs to")
	a.add_argument("zip")
	a.add_argument("--dry-run", action="store_true", help="validate and show the plan without writing")
	a.add_argument("--dump-chips", metavar="DIR", help="also write every chip's source to DIR as text, for reading in full")
	a.add_argument("--replace", action="store_true", help="drop repo dupes of this pack that the submission does not list")
	a.add_argument("--allow-author-change", action="store_true", help="accept an update whose author/contact differs from the repo")
	a.add_argument("--github", metavar="USER", help="who submitted it on GitHub: only they may update the pack from now on")
	r = sub.add_parser("remove", help="remove a whole pack, or some of its dupes")
	r.add_argument("packid")
	r.add_argument("dupes", nargs="*", help="dupe paths to remove; none removes the pack")
	r.add_argument("--dry-run", action="store_true")
	m = sub.add_parser("measured", help="take over results of the dupe measuring script (data/aas/dupemeasure.json)")
	m.add_argument("file")
	m.add_argument("--dry-run", action="store_true")
	sub.add_parser("check", help="validate every pack in the repo")
	args = ap.parse_args()
	try:
		return {"add": cmd_add, "remove": cmd_remove, "measured": cmd_measured, "check": cmd_check}[args.cmd](args) or 0
	except (Fail, zipfile.BadZipFile, OSError) as err:
		sys.stdout.flush()
		print(f"\nERROR: {err}", file=sys.stderr)
		return 2


if __name__ == "__main__":
	sys.exit(main())
