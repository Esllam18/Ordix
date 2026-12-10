"""Bounded structural checks for Office Open XML packages; not a malware scanner."""
from io import BytesIO
import zlib
from pathlib import PurePosixPath
from zipfile import BadZipFile, ZipFile
from defusedxml.ElementTree import fromstring
from defusedxml.common import DefusedXmlException
from xml.etree.ElementTree import ParseError

DOCX = "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
MAIN = {
    DOCX: ("word/document.xml", "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"),
    XLSX: ("xl/workbook.xml", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"),
}


def valid_office(data: bytes, media: str) -> bool:
    try:
        with ZipFile(BytesIO(data)) as package:
            entries = package.infolist()
            names = set()
            total = 0
            entry_limit = (224 if media == XLSX else 25) * 1024 * 1024
            total_limit = (256 if media == XLSX else 64) * 1024 * 1024
            if len(entries) > 2000:
                return False
            for entry in entries:
                name = entry.filename
                path = PurePosixPath(name)
                if (name in names or path.is_absolute() or ".." in path.parts
                    or "\\" in name or ":" in name or entry.flag_bits & 1
                    or entry.file_size > entry_limit):
                    return False
                names.add(name)
                total += entry.file_size
                lower = name.lower()
                if any(part in lower for part in ("vbaproject", "/activex/", "/embeddings/")):
                    return False
            if total > total_limit:
                return False
            main, content_type = MAIN[media]
            if not {main, "[Content_Types].xml", "_rels/.rels"} <= names:
                return False
            if package.getinfo("[Content_Types].xml").file_size > 1024 * 1024:
                return False
            root = fromstring(package.read("[Content_Types].xml"))
            ns = "{http://schemas.openxmlformats.org/package/2006/content-types}"
            return root.tag == ns + "Types" and any(
                e.get("PartName") == "/" + main and e.get("ContentType") == content_type
                for e in root.findall(ns + "Override")
            )
    except (BadZipFile, OSError, ValueError, KeyError, RuntimeError, ParseError, DefusedXmlException, NotImplementedError, zlib.error):
        return False
