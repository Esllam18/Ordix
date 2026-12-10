"""Run native PDF parsing outside the API process; not a security sandbox."""
import subprocess
import sys
import threading
from pathlib import Path

from .domain import DocumentInvalid, MAX_BYTES

_slots = threading.BoundedSemaphore(2)


def pdf_preview(data: bytes) -> bytes:
    if not 0 < len(data) <= MAX_BYTES:
        raise DocumentInvalid()
    if not _slots.acquire(blocking=False):
        raise OSError("Preview worker busy")
    try:
        result = subprocess.run(
            [sys.executable, "-m", "app.modules.documents.pdf_worker"],
            input=data, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            timeout=15, check=False, cwd=Path(__file__).resolve().parents[3],
        )
        if result.returncode != 0 or not result.stdout.startswith(b"\xff\xd8\xff") or len(result.stdout) > MAX_BYTES:
            raise DocumentInvalid()
        return result.stdout
    except subprocess.TimeoutExpired:
        raise OSError("Preview timed out") from None
    finally:
        _slots.release()
